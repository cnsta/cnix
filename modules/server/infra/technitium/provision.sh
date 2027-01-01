# Applies the Nix side of the Technitium config through its loopback API.
# Safe to re-run: it reads first and only writes what differs.
#
#   $1                      JSON written by default.nix (no secrets)
#   $CREDENTIALS_DIRECTORY  holds admin-password

spec=$1
umask 077
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Like Technitium, first line only: curl would send the trailing newline too.
pass=$tmp/pass
head -n1 "$CREDENTIALS_DIRECTORY/admin-password" | tr -d '\r\n' >"$pass"

log() { echo "$*" >&2; }
die() {
  log "error: $*"
  exit 1
}
get() { jq -r "$1" "$spec"; }

api=$(get .api)
cluster=$(get .clusterDomain)
catalog=cluster-catalog.$cluster
registry=nix-managed.$cluster

# call <path> [curl args]: prints .response, fails on any status but "ok".
# The token stays in a file so it never shows up in argv.
: >"$tmp/auth"
call() {
  local path=$1 body
  shift
  body=$(curl -sS --max-time 120 --retry 5 --retry-connrefused -K "$tmp/auth" "$@" "$api/$path") || return 1
  if [ "$(jq -r .status <<<"$body")" != ok ]; then
    log "$path: $(jq -r '.errorMessage // .status' <<<"$body")"
    return 1
  fi
  jq -c '.response // {}' <<<"$body"
}

login() {
  local token
  : >"$tmp/auth"
  token=$(curl -sS --max-time 30 --data-urlencode user=admin --data-urlencode "pass@$pass" "$api/user/login" | jq -r '.token // empty')
  [ -n "$token" ] || die "admin login failed: does technitiumAdmin.age match the admin password set in the console?"
  printf 'header = "Authorization: Bearer %s"\n' "$token" >"$tmp/auth"
}

# apply_settings <jq path in spec>: posts the settings that differ.
apply_settings() {
  local have want
  have=$(call settings/get)
  want=$(jq -c --argjson have "$have" "$1 | with_entries(select(.value != \$have[.key]))" "$spec")
  [ "$want" = "{}" ] && return
  log "settings: $(jq -r 'keys | join(", ")' <<<"$want")"
  call settings/set --json "$want" >/dev/null
}

self_type() {
  jq -r '.clusterNodes[]? | select(.state == "Self") | .type' <<<"$1"
}

for ((i = 0; ; i++)); do
  curl -sf --max-time 2 "$api/status" >/dev/null && break
  [ "$i" -lt 60 ] || die "$api doesn't answer"
  sleep 1
done
login

# cluster membership. Only a node outside any cluster is touched, so a manual
# promotion or removal in the console sticks.
state=$(call admin/cluster/state)
if [ "$(jq -r .clusterInitialized <<<"$state")" != true ]; then
  if [ "$(get .self.name)" = "$(get .primary.name)" ]; then
    log "initializing cluster $cluster"
    call admin/cluster/init \
      --data-urlencode "clusterDomain=$cluster" \
      --data-urlencode "primaryNodeIpAddresses=$(get .self.ip)" >/dev/null
  else
    log "joining cluster $cluster through $(get .primary.name)"
    # First contact trusts the primary's self-signed certificate, reached by
    # IP. After that the cluster pins certificates (DANE-EE).
    call admin/cluster/initJoin \
      --data-urlencode "secondaryNodeIpAddresses=$(get .self.ip)" \
      --data-urlencode "primaryNodeUrl=https://$(get .primary.name).$cluster:$(get .tlsPort)/" \
      --data-urlencode "primaryNodeIpAddress=$(get .primary.ip)" \
      --data-urlencode ignoreCertificateErrors=true \
      --data-urlencode primaryNodeUsername=admin \
      --data-urlencode "primaryNodePassword@$pass" >/dev/null
  fi
  login # joining replaces the user database
  state=$(call admin/cluster/state)
fi

apply_settings .nodeSettings

if [ "$(self_type "$state")" != Primary ]; then
  log "secondary node: zones and cluster settings come from the primary"
  exit 0
fi

apply_settings .clusterSettings

while read -r domain; do
  call allowed/add --data-urlencode "domain=$domain" >/dev/null
done < <(get '.allowedDomains[]')
while read -r domain; do
  call blocked/add --data-urlencode "domain=$domain" >/dev/null
done < <(get '.blockedDomains[]')

# zones. $registry is a zone listing what Nix created, so removed names can be
# cleaned up without touching hand-made zones. It syncs like any other zone and
# survives a promotion.
call zones/list | jq '[.zones[].name]' >"$tmp/zones"
exists() { jq -e --arg z "$1" 'index($z)' "$tmp/zones" >/dev/null; }

if ! exists "$registry"; then
  call zones/create -d type=Primary --data-urlencode "zone=$registry" --data-urlencode "catalog=$catalog" >/dev/null
fi
call zones/records/get -d listZone=true --data-urlencode "domain=$registry" --data-urlencode "zone=$registry" |
  jq '[.records[] | select(.type == "TXT") | .rData.text]' >"$tmp/managed"
managed() { jq -e --arg z "$1" 'index($z)' "$tmp/managed" >/dev/null; }
mark() { call "zones/records/$1" -d type=TXT --data-urlencode "zone=$registry" --data-urlencode "domain=$registry" --data-urlencode "text=$2" >/dev/null; }

rc=0
while read -r zone; do
  if ! managed "$zone"; then
    if exists "$zone"; then
      log "zone $zone already exists and Nix didn't create it, leaving it alone"
      rc=1
      continue
    fi
    mark add "$zone" # before creating it, so an interrupted run can resume
  fi
  if ! exists "$zone"; then
    log "creating $zone"
    if [ "$(jq -r --arg z "$zone" '.zones[$z].type' "$spec")" = Forwarder ]; then
      # Everything without a record here still resolves normally.
      call zones/create -d type=Forwarder -d forwarder=this-server -d dnssecValidation=true \
        --data-urlencode "zone=$zone" --data-urlencode "catalog=$catalog" >/dev/null
    else
      call zones/create -d type=Primary --data-urlencode "zone=$zone" --data-urlencode "catalog=$catalog" >/dev/null
    fi
  fi

  call zones/records/get -d listZone=true --data-urlencode "domain=$zone" --data-urlencode "zone=$zone" |
    jq -c '[.records[] | select(.type == "A" or .type == "AAAA") | {name, type, ip: .rData.ipAddress}]' >"$tmp/have"
  jq -c --arg z "$zone" '.zones[$z].records' "$spec" >"$tmp/want"

  for change in "delete have want" "add want have"; do
    read -r verb from other <<<"$change"
    while read -r name type ip; do
      log "$zone: $verb $name $type $ip"
      call "zones/records/$verb" -d ttl=300 -d "type=$type" -d "ipAddress=$ip" \
        --data-urlencode "zone=$zone" --data-urlencode "domain=$name" >/dev/null
    done < <(jq -r --slurpfile o "$tmp/$other" '(. - $o[0])[] | "\(.name) \(.type) \(.ip)"' "$tmp/$from")
  done
done < <(get '.zones | keys[]')

while read -r zone; do
  log "removing $zone"
  if exists "$zone"; then call zones/delete --data-urlencode "zone=$zone" >/dev/null; fi
  mark delete "$zone"
done < <(jq -r --slurpfile s "$spec" '(. - ($s[0].zones | keys))[]' "$tmp/managed")

exit $rc
