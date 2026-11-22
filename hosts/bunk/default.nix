{
  lib,
  pkgs,
  ...
}: let
  modprobe = "${pkgs.kmod}/bin/modprobe";
in {
  imports = [
    ./hardware-configuration.nix
    ./settings.nix
  ];

  # The MT7922 (mt7921e) fails pci_pm_resume with -110 on every S3 wake and comes
  # back half-dead (associated but no traffic). Unload it before sleep, load it fresh on resume.
  powerManagement.powerDownCommands = ''
    ${modprobe} -r mt7921e || true
  '';

  powerManagement.resumeCommands = ''
    ${modprobe} mt7921e || true

    # Fix for weird touchpad quirk. Sometimes on wake the touchpad applies a "ghost finger", this unbind/bind command solves this.
    d=/sys/bus/i2c/drivers/i2c_hid_acpi
    if [ -e $d/i2c-GXTP5140:00 ]; then
      echo -n i2c-GXTP5140:00 > $d/unbind
      sleep 0.5
      echo -n i2c-GXTP5140:00 > $d/bind
    fi
  '';

  # TEMPORARY diagnostic: find out what turns Caps Lock on across lid-close suspend.
  # Logs ONLY Caps Lock key events and Caps LED changes from the built-in keyboard
  # (no other keys, so nothing typed ends up in the journal). Remove once diagnosed.
  # Read with: journalctl -u caps-watch
  systemd.services.caps-watch = {
    description = "Log Caps Lock key/LED events on the built-in keyboard";
    wantedBy = ["multi-user.target"];
    path = [pkgs.evtest pkgs.coreutils pkgs.gnugrep];
    script = ''
      stdbuf -oL evtest /dev/input/by-path/platform-i8042-serio-0-event-kbd \
        | grep --line-buffered -E 'KEY_CAPSLOCK|LED_CAPSL'
    '';
    serviceConfig.Restart = "always";
  };

  system.stateVersion = lib.mkDefault "26.05";
}
