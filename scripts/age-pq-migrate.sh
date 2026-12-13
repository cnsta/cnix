#!/usr/bin/env bash
# One-off: re-encrypt secrets/*.age from the old SSH recipients to the
# post-quantum recipients in secrets/agenix-rules.nix (admin + host age1pq keys).
#
# Run on kima from the repo root, after secrets/admin.pub and every
# hosts/<h>/age_host.pub exist:
#   scripts/age-pq-migrate.sh            # every file in the rules
#   scripts/age-pq-migrate.sh smtp.age   # just these
#
# Decrypts with ~/.ssh/id_ed25519 locally, else over ssh on the first host in
# MIGRATE_HOSTS that can (the old user keys are per host). Plaintext lives only
# in a 0700 dir under $XDG_RUNTIME_DIR (tmpfs), removed on exit. Files that are
# already post-quantum are skipped, so it is safe to re-run.
#
# ADMIN_KEY = the PQ identity for the round-trip check; it must be a recipient.
# toothpc (own key, on toothpc):
#   ADMIN_KEY=~/.config/age/key.txt MIGRATE_HOSTS= bash scripts/age-pq-migrate.sh toothpcSmbCredentials.age
set -euo pipefail
umask 077

ADMIN_KEY=${ADMIN_KEY:-$HOME/.config/age/admin.key}
read -r -a HOSTS <<<"${MIGRATE_HOSTS-sobotka ziggy}" # set empty: local decrypt only

die() {
  printf 'error: %s\n' "$*" >&2; exit 1
}

[[ -f secrets/agenix-rules.nix ]] || die "run from the nix-config root"
[[ -r $ADMIN_KEY ]] || die "identity $ADMIN_KEY not readable (set ADMIN_KEY)"
for b in age age-inspect jq nix ssh; do
  command -v "$b" >/dev/null || die "$b not in PATH"
done

cd secrets
rules=$(nix eval --json --file agenix-rules.nix) || die "agenix-rules.nix failed to evaluate"

if (($#)); then
  files=("$@")
else
  mapfile -t files < <(jq -r 'keys[]' <<<"$rules")
  # .age files the rules don't mention are left alone; say so
  for f in *.age; do
    jq -e --arg f "$f" 'has($f)' <<<"$rules" >/dev/null ||
      printf 'note: %s not in the rules (host without age_host.pub yet?), skipped\n' "$f" >&2
  done
fi

work=$(mktemp -d -p "${XDG_RUNTIME_DIR:?}" age-pq.XXXXXX)
trap 'rm -rf -- "$work"' EXIT

is_pq() { age-inspect "$1" 2>/dev/null | grep -q '^This file uses post-quantum encryption'; }

# decrypt FILE into $work/plain; print the source that worked
decrypt_old() {
  local f=$1 h
  if [[ -r $HOME/.ssh/id_ed25519 ]] &&
    AGE_PQC_WARNINGS=SILENCE_I_KNOW_ITS_NOT_SAFE \
      age -d -i "$HOME/.ssh/id_ed25519" -o "$work/plain" "$f" 2>/dev/null; then
    echo local
    return
  fi
  for h in "${HOSTS[@]}"; do
    if ssh -o BatchMode=yes -o ConnectTimeout=5 "$h" \
      'env AGE_PQC_WARNINGS=SILENCE_I_KNOW_ITS_NOT_SAFE age -d -i ~/.ssh/id_ed25519' \
      <"$f" >"$work/plain" 2>/dev/null; then
      echo "$h"
      return
    fi
  done
  return 1
}

done_n=0 skip_n=0 fail=()
for f in "${files[@]}"; do
  [[ -f $f ]] || {
    fail+=("$f (missing)"); continue
  }
  jq -e --arg f "$f" 'has($f)' <<<"$rules" >/dev/null || {
    fail+=("$f (not in rules)"); continue
  }
  if is_pq "$f"; then
    skip_n=$((skip_n + 1))
    continue
  fi

  mapfile -t recips < <(jq -r --arg f "$f" '.[$f].publicKeys[]' <<<"$rules")
  args=()
  for r in "${recips[@]}"; do
    [[ $r == age1pq1* ]] || {
      fail+=("$f (non-PQ recipient in rules: ${r:0:20}…)"); continue 2
    }
    args+=(-r "$r")
  done
  [[ $(jq -r --arg f "$f" '.[$f].armor // false' <<<"$rules") == true ]] && args+=(--armor)

  rm -f -- "$work/plain" "$work/new"
  src=$(decrypt_old "$f") || {
    fail+=("$f (no host could decrypt)"); continue
  }
  age -e "${args[@]}" -o "$work/new" "$work/plain"

  # must be PQ and round-trip with the admin key before it replaces the original
  if ! is_pq "$work/new"; then
    fail+=("$f (result not PQ)"); continue
  fi
  if ! age -d -i "$ADMIN_KEY" "$work/new" | cmp -s - "$work/plain"; then
    fail+=("$f (admin round-trip mismatch)")
    continue
  fi
  cat -- "$work/new" >"$f"
  rm -f -- "$work/plain" "$work/new"
  printf 'ok   %-40s (decrypted on %s, %d recipients)\n' "$f" "$src" "${#recips[@]}"
  done_n=$((done_n + 1))
done

printf '\n%d re-encrypted, %d already PQ, %d failed\n' "$done_n" "$skip_n" "${#fail[@]}"
((${#fail[@]} == 0)) || {
  printf 'FAILED: %s\n' "${fail[@]}" >&2; exit 1
}
