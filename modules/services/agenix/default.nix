{
  config,
  lib,
  inputs,
  pkgs,
  self,
  ...
}: let
  inherit (lib) mkIf mkEnableOption;
  cfg = config.cnix.services.agenix;
  host = config.networking.hostName;

  perHost = {
    kima = {
    };
    bunk = {
    };
    sobotka = {
      cloudflareFirewallApiKey.file = self + "/secrets/cloudflareFirewallApiKey.age";
    };
    jimmy = {
    };
    ziggy = {
    };
    toothpc = {
    };
  };
in {
  imports = [inputs.agenix.nixosModules.default];

  options.cnix.services.agenix.enable = mkEnableOption "agenix system environment";

  config = mkIf cfg.enable {
    age.secrets = perHost.${host} or (throw "agenix: no secrets bundle defined for host '${host}'");

    age.identityPaths = [
      "/var/lib/agenix/host.key"
    ];

    environment.systemPackages = [
      inputs.agenix.packages.${pkgs.stdenv.hostPlatform.system}.default
      pkgs.age
    ];
  };
}
