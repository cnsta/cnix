{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkEnableOption mkIf;
  cfg = config.cnix.programs.dolphin;
  inherit (pkgs) kdePackages;
in {
  options.cnix.programs.dolphin.enable = mkEnableOption "Dolphin as the file manager, with Ark for archives";

  config = mkIf cfg.enable {
    cnix.services.xdg = {
      fileManager = "org.kde.dolphin.desktop";
      archiveApp = "org.kde.ark.desktop";
    };

    environment = {
      systemPackages = with kdePackages; [
        dolphin
        dolphin-plugins
        ark
        kservice
        # sftp, smb, mtp
        kio-extras
        kio-fuse
        # thumbnails
        ffmpegthumbs
        kdegraphics-thumbnailers
        kimageformats
        qtimageformats
      ];

      pathsToLink = [
        "/share/kio_filenamesearch"
        "/share/remoteview"
        "/share/solid"
      ];

      etc = {
        "xdg/menus/applications.menu".text = ''
          <!DOCTYPE Menu PUBLIC "-//freedesktop//DTD Menu 1.0//EN"
            "http://www.freedesktop.org/standards/menu-spec/1.0/menu.dtd">
          <Menu>
            <Name>Applications</Name>
            <DefaultAppDirs/>
            <DefaultDirectoryDirs/>
            <Include>
              <All/>
            </Include>
          </Menu>
        '';

        "xdg/dolphinrc".text = lib.generators.toINI {} {
          VersionControl.enabledPlugins = "Git";
        };
      };
    };
  };
}
