{
  cnix.settings = {
    boot = {
      kernel = {
        variant = "stable";
      };
      loader = {
        default = {
          enable = true;
        };
      };
    };

    fonts = {
      enable = false;
    };

    graphics = {
      vendors = [
        "amd"
      ];
    };

    network = {
      enable = true;
      bluetooth.enable = true;
      interfaces = {
        "eno2" = {
          allowedTCPPorts = [
            22
            80
            443
          ];
        };
      };
    };

    nix = {
      enable = true;
      cpuWeight = 30;
      cpuQuota = "4000%";
      memoryHigh = "64G";
      memoryMax = "80G";
      maxJobs = 6;
      cores = 8;
      buildDevice = "/dev/nvme0n1";
      ioWriteBandwidthMax = "1G";
      ioWriteIOPSMax = "100000";
    };

    peripherals = {
      pcscd.enable = true;
      utils.enable = true;
    };
  };
}
