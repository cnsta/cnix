{
  config,
  clib,
  lib,
  self,
  ...
}: let
  unit = "vaultwarden";
  cfg = config.cnix.server.services.${unit};
  domain = clib.server.mkFullDomain config cfg;

  publicRule = "Host(`${domain}`) && !PathPrefix(`/admin`)";
  tunnel = "${unit}-tunnel";
in {
  config = lib.mkIf cfg.enable {
    age.secrets = {
      vaultwardenEnvironment.file = "${self}/secrets/vaultwardenEnvironment.age";
    };

    cnix.server.infra.fail2ban.jails.${unit} = {
      serviceName = "${unit}";
      failRegex = ''^.*?Username or password is incorrect\. Try again\. IP: <ADDR>\. Username:.*$'';
    };

    assertions = [
      {
        assertion = cfg.localAlias && cfg.tunnelPort != null && cfg.anubis.port == null;
        message = "cnix.server.services.vaultwarden needs `localAlias` and `tunnelPort`, without `anubis.port`: otherwise its admin page is unreachable or public.";
      }
    ];

    services = {
      traefik = {
        staticConfigOptions.entryPoints.${tunnel} = {
          address = "127.0.0.1:${toString cfg.tunnelPort}";
          forwardedHeaders.trustedIPs = ["127.0.0.1/32"];
          transport.respondingTimeouts.readTimeout = "0s";
          observability.accessLogs = false;
        };

        dynamicConfigOptions.http = {
          middlewares."${unit}-admin".redirectRegex = {
            regex = "^(https://[^/]+)/?$";
            replacement = "\${1}/admin";
          };
          routers = {
            ${unit}.rule = lib.mkForce publicRule;
            ${tunnel} = {
              entryPoints = [tunnel];
              rule = publicRule;
              service = unit;
            };
            "${unit}-local".middlewares = lib.mkAfter (
              lib.optional (clib.server.hostOf config "authelia" != null) "authelia" ++ ["${unit}-admin"]
            );
          };
        };
      };

      vaultwarden = {
        enable = true;
        environmentFile = config.age.secrets.vaultwardenEnvironment.path;

        backupDir = "/var/backup/vaultwarden";

        config = {
          DOMAIN = "https://${domain}";
          SIGNUPS_ALLOWED = false;
          ROCKET_ADDRESS = "127.0.0.1";
          ROCKET_PORT = cfg.port;
          IP_HEADER = "CF-Connecting-IP";

          logLevel = "warn";
          extendedLogging = true;
          useSyslog = true;
          invitationsAllowed = true;
          showPasswordHint = false;
        };
      };
    };
    systemd.services.backup-vaultwarden.serviceConfig = {
      User = "root";
      Group = "root";
    };
  };
}
