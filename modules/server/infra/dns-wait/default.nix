{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.cnix.server.infra.dnsWait;

  ready = target:
    if lib.hasPrefix "https://" target
    then "${pkgs.curl}/bin/curl -sf -m 5 -o /dev/null ${lib.escapeShellArg target}"
    else "${pkgs.getent}/bin/getent hosts ${lib.escapeShellArg target} >/dev/null";

  waitFor = unit: target:
    pkgs.writeShellScript "${unit}-wait" ''
      while ((SECONDS < ${toString cfg.timeout})); do
        ${ready target} && exit 0
        ${pkgs.coreutils}/bin/sleep 1
      done
      echo "${target} still isn't ready after ${toString cfg.timeout} s, starting anyway" >&2
    '';
in {
  options.cnix.server.infra.dnsWait = {
    units = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = {};
      example = {
        cloudflared = "region1.v2.argotunnel.com";
        headscale = "https://login.example.com/.well-known/openid-configuration";
      };
      description = ''
        Units that need another service as they start, each with a name that has to
        resolve or an https URL that has to answer. At boot and after a deploy,
        the DNS server or Authelia can be up a few seconds later.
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
      lib.mapAttrs (unit: target: {
        serviceConfig.ExecStartPre = lib.mkBefore ["${waitFor unit target}"];
      })
      cfg.units;
  };
}
