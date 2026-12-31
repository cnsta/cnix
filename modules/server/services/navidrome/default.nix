{
  config,
  clib,
  lib,
  ...
}: let
  unit = "navidrome";
  srv = config.cnix.server;
  cfg = config.cnix.server.services.${unit};
  inherit (clib.server.containerEnv config) TZ PUID PGID;
in {
  config = lib.mkIf (srv.infra.podman.enable && cfg.enable) {
    systemd.tmpfiles.rules = ["d ${cfg.configDir} 0755 ${srv.user} ${srv.group} - -"];

    networking.firewall = {
      allowedTCPPorts = [cfg.port];
    };

    virtualisation.oci-containers.containers = {
      ${unit} = {
        image = "docker.io/deluan/navidrome:latest";
        autoStart = true;
        user = "${PUID}:${PGID}";
        environment = {
          inherit TZ;
          ND_BACKUP_PATH = "/backup";
          ND_BACKUP_SCHEDULE = "0 4 * * *";
          ND_BACKUP_COUNT = "7";
        };
        volumes = [
          "${cfg.configDir}:/data"
          "/mnt/data/backup/navidrome:/backup"
          "/mnt/data/media/music:/music:ro"
        ];
        extraOptions = [
          "--network=host"
        ];
      };
    };
  };
}
