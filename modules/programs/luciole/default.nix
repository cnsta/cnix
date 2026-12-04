{
  config,
  lib,
  inputs,
  ...
}: let
  inherit (lib) mkIf mkEnableOption;
  cfg = config.cnix.programs.luciole;
in {
  options = {
    cnix.programs.luciole.enable = mkEnableOption "Enables luciole";
  };
  config = mkIf cfg.enable {
    hjem = {
      extraModules = [inputs.luciole.hjemModules.default];
      users.cnst.programs.luciole = {
        enable = true;
        settings.browser.view_mode = "grid";
      };
    };
    services.gvfs.enable = true;
  };
}
