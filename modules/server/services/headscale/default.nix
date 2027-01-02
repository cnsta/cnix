{
  config,
  lib,
  clib,
  self,
  pkgs,
  ...
}: let
  unit = "headscale";
  cfg = config.cnix.server.services.${unit};
  srv = config.cnix.server;
  domain = clib.server.mkDomain config cfg;
  fqdn = "${cfg.subdomain}.${domain}";

  autheliaUrl = clib.server.autheliaUrl config cfg;

  headplanePort = 3005;
  stunPort = 3478;

  derpMap =
    pkgs.runCommand "headscale-derpmap.yaml" {
      nativeBuildInputs = [(pkgs.python3.withPackages (p: [p.pyyaml]))];
    } ''
      python3 - ${./derpmap.json} > $out <<'EOF'
      import json, sys, yaml

      def lower(v):
          if isinstance(v, dict):
              return {(int(k) if k.isdigit() else k.lower()): lower(x) for k, x in v.items()}
          if isinstance(v, list):
              return [lower(x) for x in v]
          return v

      data = lower(json.load(open(sys.argv[1])))
      assert len(data["regions"]) >= 10, "derpmap.json has too few regions"
      yaml.safe_dump(data, sys.stdout, sort_keys=True)
      EOF
    '';

  tailnet = srv.tailnet;

  autheliaUp = clib.server.hostOf config "authelia" != null;
  site = config.cnix.settings.site;

  tailnetServers = lib.filterAttrs (_: c: c.cnix.server.infra.tailscale.enable) srv.servers;
  tailnetIps = lib.mapAttrs (_: c: c.cnix.server.tailnet.ip) tailnetServers;
  dnsServers = lib.filter (h: tailnetServers.${h}.cnix.server.infra.technitium.enable) (lib.attrNames tailnetServers);

  namesOn = c: let
    inherit (c.cnix.server.infra) www;
    services =
      lib.filterAttrs (
        _: s: !(s.exposure == "local" && !(s.auth && autheliaUp))
      )
      (clib.server.routable c);
  in
    lib.mapAttrsToList (_: clib.server.mkFullDomain c) services
    ++ lib.concatLists (lib.mapAttrsToList (
        _: s: map (sub: "${sub}.${clib.server.mkDomain c s}") (lib.attrNames s.ingress)
      )
      services)
    ++ clib.server.localAliases c
    ++ lib.optional www.enable www.url;

  policy = pkgs.writeText "headscale-policy.json" (builtins.toJSON {
    groups = lib.mapAttrs' (g: users: lib.nameValuePair "group:${g}" users) tailnet.groups;
    hosts = lib.mapAttrs (_: ip: "${ip}/32") tailnetIps;
    acls =
      lib.optional (tailnet.groups ? admins) {
        action = "accept";
        src = ["group:admins"];
        dst = ["*:*" "autogroup:internet:*"];
      }
      ++ lib.mapAttrsToList (g: _: {
        action = "accept";
        src = ["group:${g}"];
        dst = map (h: "${h}:53,443") (lib.attrNames tailnetIps) ++ ["autogroup:internet:*"];
      }) (removeAttrs tailnet.groups ["admins"]);
  });

  headplaneConfig = (pkgs.formats.yaml {}).generate "headplane-config.yaml" {
    server = {
      host = "127.0.0.1";
      port = headplanePort;
      base_url = "https://${fqdn}";
      cookie_secure = true;
      cookie_max_age = 86400;
      data_path = "/var/lib/headplane";
    };
    headscale = {
      url = "http://127.0.0.1:${toString cfg.port}";
      public_url = "https://${fqdn}";
      config_path = "/etc/headscale/config.yaml";
      config_strict = true;
    };
    integration = {
      agent = {
        enabled = false;
        pre_authkey = "unused";
        host_name = "headplane-agent";
      };
      docker.enabled = false;
      kubernetes = {
        enabled = false;
        validate_manifest = true;
        pod_name = "headscale";
      };
      proc.enabled = false;
    };
    oidc = {
      issuer = autheliaUrl;
      client_id = unit;
      use_pkce = true;
      token_endpoint_auth_method = "client_secret_basic";
      disable_api_key_login = true;
    };
  };
in {
  config = lib.mkIf (cfg.enable && srv.infra.podman.enable) {
    assertions = [
      {
        assertion = srv.publicIp != null;
        message = "cnix.server.publicIp must be set: tailnet clients resolve ${fqdn} to it (the tailnet IP deadlocks them after a server restart).";
      }
    ];

    age.secrets = {
      headscaleOidc = {
        owner = unit;
        group = "users";
        file = "${self}/secrets/headscaleOidc.age";
      };
      headplaneEnv.file = "${self}/secrets/headplaneEnv.age";
    };

    services.${unit} = {
      enable = true;
      address = "127.0.0.1";
      port = cfg.port;
      settings = {
        server_url = "https://${fqdn}";
        metrics_listen_addr = "127.0.0.1:9091";

        database = {
          type = "sqlite";
          sqlite = {
            path = "/var/lib/headscale/db.sqlite";
            write_ahead_log = true;
          };
        };

        prefixes = {
          v4 = site.subnets.tailnet4;
          v6 = site.subnets.tailnet6;
          allocation = "sequential";
        };

        derp = {
          urls = [];
          paths = [derpMap];
          auto_update_enabled = false;
          server = {
            enabled = true;
            region_id = 999;
            region_code = "cnst";
            region_name = "sobotka";
            verify_clients = true;
            stun_listen_addr = "0.0.0.0:${toString stunPort}";
            private_key_path = "/var/lib/headscale/derp_server_private.key";
            automatically_add_embedded_derp_region = true;
            ipv4 = srv.publicIp;
          };
        };

        dns = {
          magic_dns = true;
          base_domain = "cnst.internal";
          nameservers.global = map (h: tailnetIps.${h}) dnsServers;
          search_domains = [];
          extra_records = lib.concatLists (lib.mapAttrsToList (h: c:
              map (name: {
                type = "A";
                inherit name;
                value =
                  if name == fqdn
                  then srv.publicIp
                  else tailnetIps.${h};
              }) (namesOn c))
            tailnetServers);
        };

        policy = {
          mode = "file";
          path = policy;
        };

        oidc = {
          issuer = autheliaUrl;
          client_id = unit;
          client_secret_path = config.age.secrets.headscaleOidc.path;
          scope = [
            "openid"
            "profile"
            "email"
            "groups"
          ];
          pkce = {
            enabled = true;
            method = "S256";
          };
        };

        log.level = "warn";
      };
    };

    virtualisation.oci-containers.containers.headplane = {
      autoStart = true;
      image = "ghcr.io/tale/headplane:latest";
      volumes = [
        "${headplaneConfig}:/etc/headplane/config.yaml:ro"
        "/var/lib/headplane:/var/lib/headplane"
        "${config.services.headscale.configFile}:/etc/headscale/config.yaml:ro"
      ];
      environment = {
        TZ = config.cnix.server.timeZone;
      };
      environmentFiles = [config.age.secrets.headplaneEnv.path];
      extraOptions = ["--network=host"];
    };

    networking.firewall.allowedUDPPorts = [stunPort];

    cnix.server.infra.dnsWait.units.${unit} = "${autheliaUrl}/.well-known/openid-configuration";

    systemd = {
      tmpfiles.rules = ["d /var/lib/headplane 0750 root root -"];
      services = {
        "headscale" = {
          after = [
            "traefik.service"
            "authelia-main.service"
          ];
          wants = [
            "traefik.service"
            "authelia-main.service"
          ];
        };

        "podman-headplane" = {
          after = ["headscale.service"];
          requires = ["headscale.service"];
        };
      };
    };

    services.traefik.dynamicConfigOptions.http = {
      routers = {
        headplane = {
          entryPoints = ["websecure"];
          rule = "Host(`${fqdn}`) && PathPrefix(`/admin`)";
          service = "headplane";
          middlewares = ["security-headers" "private"];
          tls.certResolver = "letsencrypt";
        };

        headscale-root = {
          entryPoints = ["websecure"];
          rule = "Host(`${fqdn}`) && Path(`/`)";
          service = unit;
          middlewares = ["security-headers" "private" "headscale-rewrite"];
          tls.certResolver = "letsencrypt";
        };
      };

      services.headplane.loadBalancer.servers = [
        {url = "http://127.0.0.1:${toString headplanePort}";}
      ];

      middlewares = {
        headscale-rewrite.addPrefix.prefix = "/admin";
        headscale-cors.headers = {
          accessControlAllowHeaders = ["*"];
          accessControlAllowMethods = [
            "GET"
            "POST"
            "PUT"
          ];
          accessControlAllowOriginList = ["https://${fqdn}"];
          accessControlMaxAge = 100;
          addVaryHeader = true;
        };
      };
    };
  };
}
