{
  config,
  lib,
  ...
}: let
  infra = config.cnix.server.infra;
in {
  options = {
    cnix.server.infra.podman.enable = lib.mkEnableOption "Enables Podman";

    virtualisation.oci-containers.containers = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        config.extraOptions = lib.mkIf infra.podman.enable ["--cgroups=split"];
      });
    };
  };

  config = lib.mkIf infra.podman.enable {
    networking.firewall.trustedInterfaces = ["podman0"];
    virtualisation = {
      podman = {
        enable = true;
        autoPrune.enable = true;
      };
      containers = {
        enable = true;
        containersConf.settings = {
          network = {
            dns_bind_port = 5533;
          };
          engine.healthcheck_events = false;
        };
      };
    };

    systemd.services = lib.mapAttrs' (name: _:
      lib.nameValuePair "podman-${name}" {
        serviceConfig.SuccessExitStatus = "143";
      })
    config.virtualisation.oci-containers.containers;
  };
}
