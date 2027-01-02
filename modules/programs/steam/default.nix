{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkIf mkEnableOption optionals;
  cfg = config.cnix.programs.steam;

  # gamescope drives a single monitor: the first one listed for the host.
  monitors = builtins.filter (m: m.enable) config.cnix.settings.monitors;
  main = builtins.head monitors;
  refresh = builtins.floor (builtins.fromJSON main.refreshRate + 0.5);
in {
  options.cnix.programs.steam.enable = mkEnableOption "Enables steam";

  config = mkIf cfg.enable {
    programs = {
      steam = {
        enable = true;
        gamescopeSession = {
          enable = true;
          args = optionals (monitors != []) [
            "--prefer-output ${main.name}"
            "--output-width ${toString main.width}"
            "--output-height ${toString main.height}"
            "--nested-refresh ${toString refresh}"
          ];
        };
      };
      gamescope = {
        enable = true;
        capSysNice = true;
        args = [
          "--rt"
          "--expose-wayland"
        ];
      };
    };
    environment.systemPackages = with pkgs; [
      protonup-rs
      wine
      winetricks
      wine-wayland
    ];
  };
}
