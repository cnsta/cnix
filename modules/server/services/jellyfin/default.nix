{
  config,
  clib,
  lib,
  self,
  pkgs,
  ...
}: let
  unit = "jellyfin";
  srv = config.cnix.server;
  cfg = config.cnix.server.services.${unit};
in {
  config = lib.mkIf (srv.infra.podman.enable && cfg.enable) {
    age.secrets = {
      jellyfinEnvironment.file = self + "/secrets/jellyfinEnvironment.age";
    };

    cnix.server.infra = {
      fail2ban.jails.${unit} = {
        serviceName = "podman-${unit}";
        failRegex = ''Authentication request for .* has been denied \(IP: "?<ADDR>"?\)'';
      };
    };

    # This is needed for LAN access
    networking.firewall = {
      allowedTCPPorts = [cfg.port];
      allowedUDPPorts = [1900 7359];
    };

    virtualisation.oci-containers.containers = {
      ${unit} = {
        image = "ghcr.io/hotio/jellyfin:latest";
        autoStart = true;
        ports = ["${toString cfg.port}:8096"];
        volumes = [
          "${cfg.configDir}:/config"
          "/var/cache/jellyfin:/cache"
          "/mnt/data/media/series:/series:ro"
          "/mnt/data/media/films:/films:ro"
        ];
        extraOptions = [
          "--device=/dev/dri/renderD129"
          "--network=host"
          "--mount=type=tmpfs,destination=/transcode,tmpfs-size=12g,tmpfs-mode=1777"
        ];
        environmentFiles = [config.age.secrets.jellyfinEnvironment.path];
        environment = {
          inherit (clib.server.containerEnv config) PUID PGID;
        };
      };
    };

    environment.systemPackages = with pkgs; [
      jellyfin-ffmpeg
    ];
  };
}
