{
  cnix.settings = {
    boot = {
      kernel = {
        variant = "stable";
        extraKernelParams = [""];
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
      cpuQuota = "2400%";
      memoryHigh = "32G";
      memoryMax = "40G";
      maxJobs = 4;
      cores = 6;
      buildDevice = "/dev/nvme0n1";
      ioWriteBandwidthMax = "200M";
      ioWriteIOPSMax = "20000";
    };

    peripherals = {
      pcscd.enable = true;
      utils.enable = true;
    };
  };
}
