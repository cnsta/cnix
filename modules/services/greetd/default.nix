{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit
    (lib)
    mkEnableOption
    mkIf
    mkOption
    types
    getExe
    escapeShellArg
    filterAttrs
    attrNames
    optionalAttrs
    concatStringsSep
    length
    head
    ;

  cfg = config.cnix.services.greetd;
  rivercfg = config.cnix.programs.river;
  username = config.cnix.settings.accounts.username;

  compositors = {
    river = {
      enable = rivercfg.enable;
      command = "${config.programs.river-delta.sessionScript}";
    };
  };

  enabled = filterAttrs (_: c: c.enable) compositors;
  names = attrNames enabled;
  selected =
    if names == []
    then null
    else enabled.${head names};

  gameSession = import ./game-session.nix {
    inherit pkgs;
    desktop = selected.command;
  };

  selectedCommand =
    if selected == null
    then "true"
    else if cfg.gameSession.enable
    then getExe gameSession.loop
    else selected.command;

  sessionDirs = "${config.services.displayManager.sessionData.desktops}/share/wayland-sessions";

  tuigreetArgs =
    ["--time" "--remember"]
    ++ (
      if cfg.sessionMenu
      then [
        "--sessions"
        sessionDirs
        "--remember-session"
      ]
      else ["--cmd" (escapeShellArg selectedCommand)]
    );

  greeter = "${getExe pkgs.tuigreet} ${concatStringsSep " " tuigreetArgs}";

  autoLogin = cfg.autoLogin && !cfg.sessionMenu && selected != null;
in {
  options.cnix.services.greetd = {
    enable = mkEnableOption "greetd display manager";

    sessionMenu = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Offer every registered Wayland session in tuigreet instead of launching
        a single hardcoded compositor. Lifts the one-compositor-per-host
        restriction, at the cost of a session picker on every login.
      '';
    };

    autoLogin = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Log the configured user straight into the selected compositor with no
        greeter, via greetd's initial_session.

        Ignored when sessionMenu is set: a picker and an autologin are mutually
        exclusive by definition.
      '';
    };

    gameSession.enable = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Add the `game-session` command, to be bound to a key in River: it
        closes Steam, leaves River and starts Steam's gamescope session in the
        same login. Quitting Steam there starts River again.

        Every window in River closes. The command names them and wants a second
        press within 5 seconds.
      '';
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = config.services.greetd.enable;
        message = "cnix.services.greetd is enabled but services.greetd.enable was not set.";
      }
      {
        assertion = cfg.sessionMenu || length names <= 1;
        message = ''
          cnix.services.greetd: ${toString (length names)} compositors are
          enabled (${concatStringsSep ", " names}) and each would define
          services.greetd.settings.default_session.command, which is a plain
          string option that cannot merge.

          Either enable one compositor, or set
          cnix.services.greetd.sessionMenu = true to pick between them at
          the greeter.
        '';
      }
      {
        assertion = cfg.sessionMenu || selected != null;
        message = ''
          cnix.services.greetd: greetd is enabled but no compositor is, so
          there is nothing to launch. Enable one of
          ${concatStringsSep ", " (attrNames compositors)}, or set sessionMenu.
        '';
      }
      {
        assertion = cfg.gameSession.enable -> !cfg.sessionMenu && rivercfg.enable;
        message = ''
          cnix.services.greetd.gameSession needs River as the one compositor
          and sessionMenu off: the picker starts sessions directly, without the
          loop that switches between them.
        '';
      }
      {
        assertion = cfg.gameSession.enable -> config.programs.steam.gamescopeSession.enable;
        message = "cnix.services.greetd.gameSession needs cnix.programs.steam.";
      }
    ];

    environment.systemPackages = mkIf cfg.gameSession.enable [gameSession.switch];

    services.greetd = {
      enable = true;
      restart = !autoLogin;
      settings =
        {
          terminal.vt = 1;
          default_session = {
            command = greeter;
            user = "greeter";
          };
        }
        // optionalAttrs autoLogin {
          initial_session = {
            command = selectedCommand;
            user = username;
          };
        };
    };

    systemd.tmpfiles.rules = [
      "d /var/cache/tuigreet 0755 greeter greeter - -"
    ];
  };
}
