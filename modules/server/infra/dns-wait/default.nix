{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.cnix.server.infra.dnsWait;

  waitFor = unit: host:
    pkgs.writeShellScript "${unit}-wait-for-dns" ''
      for ((i = 0; i < ${toString cfg.timeout}; i++)); do
        ${pkgs.getent}/bin/getent hosts ${lib.escapeShellArg host} >/dev/null && exit 0
        ${pkgs.coreutils}/bin/sleep 1
      done
      echo "${host} still doesn't resolve after ${toString cfg.timeout} s, starting anyway" >&2
    '';
in {
  options.cnix.server.infra.dnsWait = {
    units = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = {};
      example = {headscale = "login.example.com";};
      description = ''
        Units that need DNS as they start (OIDC discovery, tunnel edges), each
        with a name it resolves. The unit waits until that name resolves, because
        the host's resolver is a container that comes up a few seconds later in
        boot. Resolver-agnostic: it only asks getent.
      '';
    };
    timeout = lib.mkOption {
      type = lib.types.ints.positive;
      default = 30;
      description = "Seconds to wait before starting the unit anyway.";
    };
  };

  config = lib.mkIf (cfg.units != {}) {
    systemd.services =
      lib.mapAttrs (unit: host: {
        serviceConfig.ExecStartPre = lib.mkBefore ["${waitFor unit host}"];
      })
      cfg.units;
  };
}
