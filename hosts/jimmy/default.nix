{
  config,
  lib,
  pkgs,
  ...
}: {
  imports = [
    ./hardware-configuration.nix
    ./settings.nix
  ];

  boot.initrd = {
    availableKernelModules = ["igb"];
    network = {
      enable = true;
      ssh = {
        enable = true;
        port = 2222;
        hostKeys = ["/etc/secrets/initrd/ssh_host_ed25519_key"];
        authorizedKeys = with config.cnix.settings.accounts.sshKeys; [
          kima
          bunk
        ];
      };
    };
    systemd = {
      users.root.shell = "/bin/systemd-tty-ask-password-agent";
      network.networks."10-lan" = {
        matchConfig.Name = "eno2";
        address = ["${config.cnix.settings.network.localIp}/24"];
        gateway = [config.cnix.settings.site.router];
        linkConfig.RequiredForOnline = "routable";
      };
    };
  };

  boot.initrd.luks.devices."cryptroot" = {
    allowDiscards = true;
    bypassWorkqueues = true;
  };

  services.fstrim.enable = true;

  zramSwap = {
    enable = true;
    memoryPercent = 25;
  };

  swapDevices = [
    {
      device = "/var/lib/swapfile";
      size = 8 * 1024;
    }
  ];

  hardware.enableRedistributableFirmware = true;

  system.stateVersion = lib.mkDefault "26.11";
}
