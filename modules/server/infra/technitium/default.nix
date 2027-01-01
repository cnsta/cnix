{
  config,
  lib,
  clib,
  hosts,
  pkgs,
  self,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;

  unit = "technitium";
  cfg = config.cnix.server.infra.${unit};
  srv = config.cnix.server;
  site = config.cnix.settings.site;
  host = config.networking.hostName;
  json = pkgs.formats.json {};

  tlsPort = 53443;

  node = name: {
    inherit name;
    inherit (hosts.${name}) ip;
  };
  peers = map (h: hosts.${h}.ip) (lib.filter (h: h != host) cfg.members);

  trustedSubnets =
    ["127.0.0.0/8" "::1" "fe80::/10" "fc00::/7"]
    ++ (with site.subnets; [podman lan tailnet4])
    ++ map (h: hosts.${h}.ip) cfg.members;

  configOf = name:
    if name == host
    then config
    else self.nixosConfigurations.${name}.config;

  namesOn = c: let
    inherit (c.cnix.server) infra;
    routable = clib.server.routable c;
  in
    lib.mapAttrsToList (_: clib.server.mkFullDomain c) routable
    ++ lib.concatLists (lib.mapAttrsToList (
        _: s: map (sub: "${sub}.${clib.server.mkDomain c s}") (lib.attrNames s.ingress)
      )
      routable)
    ++ clib.server.localAliases c
    ++ lib.optionals infra.www.enable [infra.www.url site.domains.local];

  traefikHosts =
    lib.filter (name: hosts.${name}.class == "server" && (configOf name).cnix.server.infra.traefik.enable)
    (lib.attrNames hosts);

  owners =
    lib.foldl' (
      acc: name:
        lib.foldl' (a: fqdn: a // {${fqdn} = lib.unique ((a.${fqdn} or []) ++ [name]);}) acc (namesOn (configOf name))
    ) {}
    traefikHosts;
  contested = lib.filterAttrs (fqdn: names: lib.length names > 1 && !(cfg.extraRecords ? ${fqdn})) owners;

  records = lib.mapAttrs (_: names: hosts.${lib.head names}.ip) owners // cfg.extraRecords;

  zones =
    lib.mapAttrs (name: ip: {
      type =
        if lib.elem name (lib.attrValues site.domains)
        then "Forwarder"
        else "Primary";
      records = [
        {
          inherit name ip;
          type =
            if lib.hasInfix ":" ip
            then "AAAA"
            else "A";
        }
      ];
    })
    records;

  spec = json.generate "technitium.json" {
    api = "http://127.0.0.1:${toString cfg.webPort}/api";
    self = node host;
    primary = node cfg.primary;
    inherit tlsPort zones;
    inherit (cfg) clusterDomain nodeSettings allowedDomains blockedDomains;
    clusterSettings = cfg.settings;
  };

  provision = pkgs.writeShellApplication {
    name = "technitium-provision";
    runtimeInputs = [pkgs.coreutils pkgs.curl pkgs.jq];
    text = builtins.readFile ./provision.sh;
  };

  credential = "admin-password:${cfg.adminPasswordFile}";
in {
  options.cnix.server.infra.${unit} = {
    enable = mkEnableOption ''
      Technitium DNS: recursive, ad-blocking resolver for the LAN and tailnet, one
      cluster node per host. Service names come from this flake, the rest from the
      web console
    '';

    members = mkOption {
      type = types.listOf (types.enum (lib.attrNames (lib.filterAttrs (_: h: h ? ip) hosts)));
      example = ["jimmy" "sobotka"];
      description = "Hosts (hosts/registry.nix names, each with an `ip`) forming the cluster.";
    };

    primary = mkOption {
      type = types.enum (lib.attrNames (lib.filterAttrs (_: h: h ? ip) hosts));
      example = "jimmy";
      description = ''
        Member that creates the cluster, the others join it. Every member holds an
        admin token for the primary, so pick the least exposed host.

        Only used while a host isn't in a cluster yet. If another member gets
        promoted in the console, change this to match and empty
        /var/lib/technitium-dns-server on the old primary before it comes back.
      '';
    };

    clusterDomain = mkOption {
      type = types.str;
      default = "ns.${site.domains.local}";
      defaultText = lib.literalExpression ''"ns.''${config.cnix.settings.site.domains.local}"'';
      description = "Parent of the node names (<host>.<clusterDomain>). Can't change without rebuilding the cluster.";
    };

    adminPasswordFile = mkOption {
      type = types.str;
      default = config.age.secrets.technitiumAdmin.path;
      defaultText = lib.literalExpression "config.age.secrets.technitiumAdmin.path";
      description = "Password of the console's `admin` user, the same on every member.";
    };

    webPort = mkOption {
      type = types.port;
      default = 5380;
      description = "Port of the HTTP console and API. Closed in the firewall, use Traefik.";
    };

    blockLists = mkOption {
      type = types.listOf types.str;
      default = ["https://raw.githubusercontent.com/hagezi/dns-blocklists/main/wildcard/pro-onlydomains.txt"];
      description = "Block list URLs, refreshed daily.";
    };

    allowedDomains = mkOption {
      type = types.listOf types.str;
      default = [];
      example = ["s.youtube.com"];
      description = "Domains exempt from the block lists. Removing one here doesn't remove it from the console.";
    };

    blockedDomains = mkOption {
      type = types.listOf types.str;
      default = [];
      example = ["ads.example.com"];
      description = "Domains to block on top of the block lists, subdomains included. Removing one here doesn't remove it from the console.";
    };

    extraAllowedSubnets = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "Client subnets allowed besides loopback, LAN, podman, the tailnet and the members. Rate limited, unlike those.";
    };

    extraRecords = mkOption {
      type = types.attrsOf types.str;
      default = {};
      example = {"nas.example.com" = "192.168.88.20";};
      description = "Extra names and their address. Overrides a generated name. Names below one of these stop resolving publicly.";
    };

    settings = mkOption {
      inherit (json) type;
      default = {};
      example = {blockingType = "AnyAddress";};
      description = ''
        Cluster-wide settings, named as in the API's /api/settings/get. Re-applied on
        every deploy. Anything not set here belongs to the console.
      '';
    };

    nodeSettings = mkOption {
      inherit (json) type;
      default = {};
      example = {cacheMinimumRecordTtl = 60;};
      description = "Like `settings`, for those the API docs don't mark as a cluster parameter.";
    };

    healthCheck = mkOption {
      type = types.str;
      readOnly = true;
      default = "${pkgs.ldns}/bin/drill -Q @127.0.0.1 ${host}.${cfg.clusterDomain} A";
      defaultText = lib.literalMD "a query for this node's own name on :53";
      description = "Check for infra.keepalived.healthCheck. Needs no upstream, so an internet outage doesn't move the VIP.";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = !srv.services.pihole.enable && !srv.infra.unbound.enable;
        message = "cnix.server.infra.technitium replaces Pi-hole and unbound, disable both on ${host}.";
      }
      {
        assertion = lib.elem host cfg.members && lib.elem cfg.primary cfg.members;
        message = "cnix.server.infra.technitium.members must list ${host} and the primary (${cfg.primary}).";
      }
      {
        assertion = contested == {};
        message = ''
          cnix.server.infra.technitium: names served by more than one host. Give one another
          subdomain or settle it in `extraRecords`: ${lib.concatStringsSep "; " (lib.mapAttrsToList (n: h: "${n} (${lib.concatStringsSep ", " h})") contested)}
        '';
      }
      {
        assertion = !lib.any (n: n == cfg.clusterDomain || lib.hasSuffix ".${cfg.clusterDomain}" n) (lib.attrNames records);
        message = "cnix.server.infra.technitium: ${cfg.clusterDomain} belongs to the cluster, no service or extra record can use it.";
      }
    ];

    age.secrets.technitiumAdmin.file = "${self}/secrets/technitiumAdmin.age";

    cnix.server.infra.${unit} = {
      settings = lib.mapAttrs (_: lib.mkDefault) {
        recursion = "UseSpecifiedNetworkACL";
        recursionNetworkACL = trustedSubnets ++ cfg.extraAllowedSubnets;
        qpmLimitBypassList = trustedSubnets;
        dnssecValidation = true;
        qnameMinimization = true;
        enableBlocking = true;
        blockListUrls = cfg.blockLists;
        dnsServerEnableCheckForUpdate = false;
      };
      nodeSettings = lib.mapAttrs (_: lib.mkDefault) {
        webServiceReverseProxyAddresses = ["127.0.0.0/8" "::1"];
        useLocalTime = true;
        maxLogFileDays = 30;
        maxStatFileDays = 90;
      };
    };

    services.technitium-dns-server.enable = true;

    networking = {
      nameservers = ["127.0.0.1"] ++ peers;
      resolvconf = {
        extraConfig = "resolv_conf_local_only=NO";
        extraOptions = ["timeout:2"];
      };

      firewall = {
        allowedTCPPorts = [53];
        allowedUDPPorts = [53];
        extraInputRules = lib.optionalString (peers != []) ''
          ip saddr { ${lib.concatStringsSep ", " peers} } tcp dport ${toString tlsPort} accept comment "technitium cluster"
        '';
      };
    };

    systemd.services = {
      technitium-dns-server = {
        environment = {
          DNS_SERVER_DOMAIN = "${host}.${cfg.clusterDomain}";
          DNS_SERVER_ADMIN_PASSWORD_FILE = "%d/admin-password";
          DNS_SERVER_RECURSION = "UseSpecifiedNetworkACL";
          DNS_SERVER_RECURSION_NETWORK_ACL = lib.concatStringsSep "," (trustedSubnets ++ cfg.extraAllowedSubnets);
          DNS_SERVER_WEB_SERVICE_HTTP_PORT = toString cfg.webPort;
          DNS_SERVER_WEB_SERVICE_HTTPS_PORT = toString tlsPort;
          DNS_SERVER_WEB_SERVICE_ENABLE_HTTPS = "true";
          DNS_SERVER_WEB_SERVICE_USE_SELF_SIGNED_CERT = "true";
        };

        serviceConfig = {
          LoadCredential = credential;
          InaccessiblePaths = ["-/mnt" "-/var/www" "-/var/backup"];
          ProtectProc = "invisible";
          SystemCallArchitectures = "native";
          SystemCallFilter = ["@system-service"];
        };
      };

      technitium-provision = {
        description = "Apply the Nix-managed Technitium DNS config";
        wantedBy = ["multi-user.target"];
        requires = ["technitium-dns-server.service"];
        after = ["technitium-dns-server.service"];
        partOf = ["technitium-dns-server.service"];
        startLimitIntervalSec = 3600;
        startLimitBurst = 20;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${lib.getExe provision} ${spec}";
          LoadCredential = credential;
          Restart = "on-failure";
          RestartSec = 60;
          TimeoutStartSec = "5min";

          DynamicUser = true;
          IPAddressAllow = "localhost";
          IPAddressDeny = "any";
          CapabilityBoundingSet = "";
          PrivateDevices = true;
          ProtectHome = true;
          ProtectProc = "invisible";
          RestrictAddressFamilies = ["AF_INET" "AF_INET6"];
          SystemCallFilter = ["@system-service"];
        };
      };
    };
  };
}
