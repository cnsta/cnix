{
  config,
  clib,
  lib,
  self,
  ...
}: let
  unit = "slskd";
  srv = config.cnix.server;
  cfg = config.cnix.server.services.${unit};
  inherit (clib.server.containerEnv config) TZ PUID PGID;

  downloads = "/data/downloads/slskd";
in {
  config = lib.mkIf (srv.infra.podman.enable && cfg.enable) {
    age.secrets = {
      slskd.file = self + "/secrets/slskd.age";
    };

    systemd.tmpfiles.rules = ["d ${cfg.configDir} 0755 ${srv.user} ${srv.group} - -"];

    virtualisation.oci-containers.containers = {
      ${unit} = {
        image = "docker.io/slskd/slskd:latest";
        pull = "newer";
        autoStart = true;
        user = "${PUID}:${PGID}";
        dependsOn = ["gluetun-slskd"];
        extraOptions = [
          "--network=container:gluetun-slskd"
          "--label=io.containers.autoupdate=registry"
        ];
        environment = {
          inherit TZ;
          SLSKD_DOWNLOADS_DIR = "${downloads}/complete";
          SLSKD_INCOMPLETE_DIR = "${downloads}/incomplete";
          SLSKD_NO_HTTPS = "true";
        };
        volumes = [
          "${cfg.configDir}:/app"
          "/mnt/data/downloads/slskd:${downloads}"
          "/mnt/data/media/music:/music:ro"
        ];
        environmentFiles = [
          config.age.secrets.slskd.path
        ];
      };
    };
  };
}
