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

    # Post-quantum host identity (secrets/agenix-rules.nix). Create once per
    # host: sudo age-keygen -o /var/lib/agenix/host.key
    # TRANSITION: the SSH host key still decrypts not-yet-rekeyed files; drop it
    # once every secrets/*.age is post-quantum (age-inspect).
    age.identityPaths = [
      "/var/lib/agenix/host.key"
      "/etc/ssh/ssh_host_ed25519_key"
    ];

    environment.systemPackages = [
      inputs.agenix.packages.${pkgs.stdenv.hostPlatform.system}.default
      pkgs.age
    ];
  };
}
