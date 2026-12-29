{
  config,
  hosts,
  lib,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;

  net = config.cnix.settings.network;
  cfg = net.directLink;

  lanPorts = kind: lib.unique (lib.concatMap (i: i.${kind}) (lib.attrValues net.interfaces));
in {
  options.cnix.settings.network.directLink = {
    enable = mkEnableOption ''
      a cable straight to another host. It carries everything the two send to each
      other's LAN address, so services need no extra names or settings. Without a
      signal, traffic goes back over the LAN. Enable on both ends
    '';

    interface = mkOption {
      type = types.str;
      example = "enp12s0f0np0";
      description = "Network port the cable is in.";
    };

    peer = mkOption {
      type = types.enum (lib.attrNames (lib.filterAttrs (_: h: h ? ip) hosts));
      example = "bodie";
      description = "Host at the other end (hosts/registry.nix name, with an `ip`).";
    };

    mtu = mkOption {
      type = types.ints.between 1280 9978;
      default = 9000;
      description = "Largest packet, the same on both ends.";
    };
  };

  config = mkIf (net.enable && cfg.enable) {
    networking.networkmanager = {
      settings.main.no-auto-default = "interface-name:${cfg.interface}";

      ensureProfiles.profiles.direct-link = {
        connection = {
          id = "direct-link";
          type = "ethernet";
          interface-name = cfg.interface;
        };
        ethernet.mtu = cfg.mtu;
        ipv4 = {
          method = "manual";
          address1 = "${net.localIp}/32";
          route1 = "${hosts.${cfg.peer}.ip}/32";
          never-default = true;
        };
        ipv6.method = "disabled";
      };
    };

    networking.firewall.interfaces.${cfg.interface} = {
      allowedTCPPorts = lanPorts "allowedTCPPorts";
      allowedUDPPorts = lanPorts "allowedUDPPorts";
    };

    boot.kernel.sysctl."net.ipv4.conf.${cfg.interface}.ignore_routes_with_linkdown" = true;
  };
}
