{
  config,
  clib,
  lib,
  self,
  ...
}: let
  unit = "speedtest-tracker";
  srv = config.cnix.server;
  cfg = srv.services.${unit};
in {
  config = lib.mkIf cfg.enable {
    age.secrets = {
      speedtestEnvironment.file = "${self}/secrets/speedtestEnvironment.age";
    };

    systemd.tmpfiles.rules = [
      "d ${cfg.configDir} 0750 ${srv.user} ${srv.group} -"
    ];

    virtualisation.oci-containers.containers = {
      ${unit} = {
        image = "ghcr.io/linuxserver/speedtest-tracker:latest";
        autoStart = true;
        ports = ["127.0.0.1:${toString cfg.port}:80"];
        volumes = [
          "${cfg.configDir}:/config:rw"
        ];
        environment = {
          inherit (clib.server.containerEnv config) PUID PGID;
          DB_CONNECTION = "sqlite";
          SPEEDTEST_SCHEDULE = "17 */4 * * *";
          PRUNE_RESULTS_OLDER_THAN = "365";
          DISPLAY_TIMEZONE = srv.timeZone;
          DATETIME_FORMAT = "j M Y, H:i";
          CHART_DATETIME_FORMAT = "j/n H:i";
          LOG_LEVEL = "info";
        };
        environmentFiles = [config.age.secrets.speedtestEnvironment.path];
        extraOptions = ["--sysctl=net.ipv4.ping_group_range=0 2147483647"];
      };
    };
  };
}
