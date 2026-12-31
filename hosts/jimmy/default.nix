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

  systemd.services.flush-initrd-network = {
    description = "Flush initrd network config on eno2";
    wantedBy = ["NetworkManager.service"];
    before = ["NetworkManager.service"];
    restartIfChanged = false;
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = [
        "${pkgs.iproute2}/bin/ip route flush dev eno2"
        "${pkgs.iproute2}/bin/ip address flush dev eno2"
      ];
    };
  };

  boot.initrd.luks.devices."cryptroot" = {
    allowDiscards = true;
    bypassWorkqueues = true;
  };

  services.fstrim.enable = true;

  swapDevices = [
    {
      device = "/var/lib/swapfile";
      size = 8 * 1024;
    }
  ];

  system.stateVersion = lib.mkDefault "26.11";
}
