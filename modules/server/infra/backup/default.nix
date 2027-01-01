{
  config,
  hosts,
  lib,
  pkgs,
  self,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkMerge mkOption types;

  cfg = config.cnix.server.infra.backup;
  host = config.networking.hostName;
  withIp = lib.attrNames (lib.filterAttrs (_: h: h ? ip) hosts);

  secret = name: "${name}Backup";
  sends = cfg.to != null;
  receives = cfg.store.from != [];

  needsMount = lib.optionalAttrs (cfg.store.mount != null) {
    AssertPathIsMountPoint = cfg.store.mount;
  };

  dumps =
    lib.optional config.services.postgresql.enable "postgresqlBackup.service"
    ++ lib.optional (config.services.vaultwarden.enable && config.services.vaultwarden.backupDir != null) "backup-vaultwarden.service";
in {
  options.cnix.server.infra.backup = {
    enable = mkEnableOption ''
      nightly encrypted restic backups to another server. The sender can add backups
      but not delete them, the receiver removes old ones
    '';

    to = mkOption {
      type = types.nullOr (types.enum withIp);
      default = null;
      example = "jimmy";
      description = "Host that stores this one's backups. It has to list this host in `store.from`.";
    };

    paths = mkOption {
      type = types.listOf types.str;
      default = ["/var/lib" "/var/backup"];
      description = "What to back up. Mounts below a path are skipped, list them separately.";
    };

    exclude = mkOption {
      type = types.listOf types.str;
      default = [
        "/var/lib/agenix" # the receiver could read all of this host's secrets with it
        "/var/lib/containers"
        "/var/lib/postgresql" # dumped to /var/backup instead
        "/var/lib/prometheus2"
        "/var/lib/systemd/coredump"
        "/var/lib/tdarr/transcode_cache"
      ];
      description = "Paths or patterns to leave out.";
    };

    startAt = mkOption {
      type = types.str;
      default = "03:30";
      description = "When to run, as a systemd calendar expression.";
    };

    store = {
      from = mkOption {
        type = types.listOf (types.enum withIp);
        default = [];
        example = ["sobotka"];
        description = "Hosts allowed to store backups here.";
      };

      path = mkOption {
        type = types.str;
        default = "/var/lib/restic";
        example = "/mnt/data/backup";
        description = "Where they go, one folder per host. Never part of this host's own backup.";
      };

      mount = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "/mnt/data";
        description = "Take no backups unless this is mounted, so they can't fill the system disk. If it was missing at boot, start `restic-rest-server.socket` once it's back.";
      };

      port = mkOption {
        type = types.port;
        default = 8000;
        description = "Port of the restic REST server, open to the hosts in `from` only.";
      };

      keep = mkOption {
        type = types.listOf types.str;
        default = ["--keep-within-daily=14d" "--keep-within-weekly=2m" "--keep-within-monthly=1y"];
        description = ''
          What `restic forget` keeps. Use only --keep-within options: with the others, a
          compromised sender can push good backups out by adding fake ones.
        '';
      };
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      age.secrets = lib.genAttrs (map secret (lib.optional sends host ++ cfg.store.from)) (name: {
        file = "${self}/secrets/${name}.age";
      });
    }

    (mkIf sends {
      assertions = [
        {
          assertion = cfg.to != host;
          message = "cnix.server.infra.backup.to: ${host} can't be its own backup.";
        }
      ];

      services = {
        postgresqlBackup = mkIf config.services.postgresql.enable {
          enable = true;
          location = "/var/backup/postgresql";
          compression = "none";
          startAt = [];
        };

        restic.backups.${cfg.to} = {
          initialize = true;
          repository = "rest:http://${hosts.${cfg.to}.ip}:${toString cfg.store.port}/${host}";
          passwordFile = config.age.secrets.${secret host}.path;
          inherit (cfg) paths;
          exclude = cfg.exclude ++ [cfg.store.path];
          extraBackupArgs = ["--one-file-system" "--exclude-caches" "--retry-lock=1h"];
          timerConfig = {
            OnCalendar = cfg.startAt;
            Persistent = true;
          };
        };
      };

      systemd.services."restic-backups-${cfg.to}" = {
        wants = dumps;
        after = dumps;
        serviceConfig = {
          CPUWeight = 20;
          IOWeight = 20;
        };
      };
    })

    (mkIf receives {
      services.restic.server = {
        enable = true;
        appendOnly = true;
        listenAddress = toString cfg.store.port;
        dataDir = cfg.store.path;
        extraFlags = ["--no-auth"];
      };

      users.users.restic.createHome = lib.mkForce false;

      networking.firewall.extraInputRules = ''
        ip saddr { ${lib.concatMapStringsSep ", " (h: hosts.${h}.ip) cfg.store.from} } tcp dport ${toString cfg.store.port} accept comment "backups"
      '';

      systemd = {
        sockets.restic-rest-server = {
          after = ["zfs-mount.service"];
          unitConfig = needsMount;
        };

        services =
          {
            backup-store = {
              description = "Create the backup folder";
              after = ["zfs-mount.service"];
              unitConfig = needsMount // {RequiresMountsFor = [cfg.store.path];};
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
                ExecStart = "${pkgs.coreutils}/bin/install -d -m 0750 -o restic -g restic ${cfg.store.path}";
              };
            };

            restic-rest-server = {
              requires = ["backup-store.service"];
              after = ["backup-store.service"];
            };
          }
          // lib.listToAttrs (map (from:
              lib.nameValuePair "backup-prune-${from}" {
                description = "Remove old backups of ${from} and check the rest";
                requires = ["backup-store.service"];
                after = ["backup-store.service"];
                environment = {
                  RESTIC_REPOSITORY = "${cfg.store.path}/${from}";
                  RESTIC_PASSWORD_FILE = "%d/password";
                  RESTIC_CACHE_DIR = "%C/backup-prune-${from}";
                };
                path = [pkgs.restic];
                script = ''
                  restic forget --retry-lock=2h --group-by=host --prune ${lib.escapeShellArgs cfg.store.keep}
                  restic check --retry-lock=2h --read-data-subset=5%
                '';
                serviceConfig = {
                  Type = "oneshot";
                  User = "restic";
                  Group = "restic";
                  LoadCredential = "password:${config.age.secrets.${secret from}.path}";
                  CacheDirectory = "backup-prune-${from}";
                  CPUWeight = 20;
                  IOWeight = 20;
                  PrivateNetwork = true;
                  PrivateTmp = true;
                  ProtectSystem = "strict";
                  ProtectHome = true;
                  ReadWritePaths = [cfg.store.path];
                };
              })
            cfg.store.from);

        timers = lib.listToAttrs (map (from:
            lib.nameValuePair "backup-prune-${from}" {
              wantedBy = ["timers.target"];
              timerConfig = {
                OnCalendar = "Sun 12:00";
                Persistent = true;
              };
            })
          cfg.store.from);
      };
    })
  ]);
}
