{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf mkOption types;
  cfg = config.cnix.services.qt;
  acct = config.cnix.settings.accounts;
  inherit (pkgs) kdePackages;

  iconTheme = "breeze-dark";
  font = "Inter,11,-1,5,300,0,0,0,0,0,0,0,0,0,0,1";
  smallFont = "Inter,9,-1,5,300,0,0,0,0,0,0,0,0,0,0,1";
  fixedFont = "Input Mono Compressed,12,-1,2,300,0,0,0,0,0,0,0,0,0,0,1";

  # gruvbox dark, with delta's accent
  c = {
    bg = "#282828";
    bgSoft = "#32302f";
    bg1 = "#3c3836";
    bg2 = "#504945";
    fg = "#ebdbb2";
    fgBright = "#fbf1c7";
    gray = "#928374";
    red = "#fb4934";
    green = "#b8bb26";
    yellow = "#fabd2f";
    blue = "#83a598";
    purple = "#d3869b";
    aqua = "#8ec07c";
    accent = "#4c7a5d";
  };

  colorSet = normal: alternate: {
    BackgroundNormal = normal;
    BackgroundAlternate = alternate;
    DecorationFocus = c.accent;
    DecorationHover = c.accent;
    ForegroundNormal = c.fg;
    ForegroundInactive = c.gray;
    ForegroundActive = c.aqua;
    ForegroundLink = c.blue;
    ForegroundVisited = c.purple;
    ForegroundNegative = c.red;
    ForegroundNeutral = c.yellow;
    ForegroundPositive = c.green;
  };

  kdeglobals = {
    General =
      {
        ColorScheme = "cnix";
        inherit font fixedFont;
        menuFont = font;
        toolBarFont = font;
        smallestReadableFont = smallFont;
      }
      // lib.optionalAttrs (acct.terminal != null) {
        TerminalApplication = lib.getExe acct.terminal;
      };
    KDE = {
      widgetStyle =
        {
          union = "Union";
          breeze = "Breeze";
        }
        .${
          cfg.style
        };
      unionStyle = "cnix";
      SingleClick = false;
    };
    Icons.Theme = iconTheme;

    "Colors:View" = colorSet c.bg c.bgSoft;
    "Colors:Window" = colorSet c.bgSoft c.bg1;
    "Colors:Header" = colorSet c.bgSoft c.bg1;
    "Colors:Button" = colorSet c.bg1 c.bg2;
    "Colors:Tooltip" = colorSet c.bgSoft c.bg1;
    "Colors:Complementary" = colorSet c.bg c.bgSoft;
    "Colors:Selection" =
      colorSet c.accent c.accent
      // {
        ForegroundNormal = c.fgBright;
        ForegroundActive = c.fgBright;
        ForegroundInactive = c.fg;
        ForegroundLink = c.fgBright;
      };
  };

  unionTheme = pkgs.runCommand "union-style-cnix" {} ''
    theme=$out/share/union/styles/cnix
    mkdir -p "$(dirname "$theme")"
    cp -r --no-preserve=mode ${kdePackages.union}/share/union/styles/breeze "$theme"
    substituteInPlace "$theme/contents/css/variables.css" \
      --replace-fail "--corner-radius: 5px;" "--corner-radius: 0px;"
    cp ${pkgs.writeText "metadata.json" (builtins.toJSON {
      input-type = "css";
      input-version = 1;
      name = "cnix";
      description = "Breeze with square corners";
    })} "$theme/metadata.json"
  '';
in {
  options.cnix.services.qt = {
    enable = mkEnableOption "Qt and KDE theming";
    style = mkOption {
      type = types.enum ["union" "breeze"];
      default = "union";
      description = ''
        Widget style of Qt apps. `union` is KDE's CSS-based style engine, still
        in beta, with square corners. `breeze` keeps the colors, fonts and icons.
      '';
    };
  };

  config = mkIf cfg.enable {
    qt.enable = true;

    environment = {
      systemPackages = [
        kdePackages.plasma-integration
        kdePackages.breeze
        kdePackages.breeze-icons
        kdePackages.qtsvg
        kdePackages.union
        unionTheme
      ];
      pathsToLink = ["/share/union"];

      sessionVariables = {
        QT_QPA_PLATFORMTHEME = "kde";
        UNION_FORCE_PLATFORM = "plasma";
      };

      etc."xdg/kdeglobals".text = lib.generators.toINI {} kdeglobals;
    };

    system.userActivationScripts.kdeCaches = ''
      rm -rf "''${XDG_CACHE_HOME:-$HOME/.cache}/union"
      rm -f "''${XDG_CACHE_HOME:-$HOME/.cache}/ksycoca6"*
    '';
  };
}
