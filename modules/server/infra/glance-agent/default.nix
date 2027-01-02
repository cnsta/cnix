{
  config,
  hosts,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;

  unit = "glance-agent";
  cfg = config.cnix.server.infra.${unit};
  glanceIp = hosts.${cfg.from}.ip;

  configFile = (pkgs.formats.yaml {}).generate "glance-agent.yml" {
    server.port = cfg.port;
    system = {
      hide-mountpoints-by-default = true;
      mountpoints =
        lib.mapAttrs (_: name: {
          inherit name;
          hide = false;
        })
        cfg.mountpoints;
    };
  };
in {
  options.cnix.server.infra.${unit} = {
    enable = mkEnableOption "the agent that reports this host's load, memory and disk use to Glance on another one";

    from = mkOption {
      type = types.enum (lib.attrNames (lib.filterAttrs (_: h: h ? ip) hosts));
      example = "sobotka";
      description = "Host running Glance, the only one allowed to connect. It lists this host by itself.";
    };

    port = mkOption {
      type = types.port;
      default = 27973;
      description = "Port to listen on.";
    };

    mountpoints = mkOption {
      type = types.attrsOf types.str;
      default = {"/" = "Root";};
      example = {
        "/" = "Root";
        "/mnt/data" = "Media";
      };
      description = "Mountpoints to show, and what to call them.";
    };
  };

  config = mkIf cfg.enable {
    networking.firewall.extraInputRules = ''
      ip saddr ${glanceIp} tcp dport ${toString cfg.port} accept comment "glance agent"
    '';

    systemd.services.${unit} = {
      description = "Glance agent";
      wantedBy = ["multi-user.target"];
      after = ["network.target"];
      serviceConfig = {
        ExecStart = "${lib.getExe pkgs.glance-agent} --config ${configFile}";
        Restart = "on-failure";
        RestartSec = 5;

        DynamicUser = true;
        IPAddressAllow = glanceIp;
        IPAddressDeny = "any";
        CapabilityBoundingSet = "";
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        PrivateDevices = true;
        PrivateUsers = true;
        ProtectClock = true;
        ProtectControlGroups = true;
        ProtectHome = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectProc = "invisible";
        RestrictAddressFamilies = ["AF_INET" "AF_INET6"];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        SystemCallArchitectures = "native";
        SystemCallFilter = ["@system-service"];
        UMask = "0077";
      };
    };
  };
}
