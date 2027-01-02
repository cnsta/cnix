{
  config,
  hosts,
  lib,
  self,
  srv,
  ...
}: let
  host = config.networking.hostName;
  agentOn = name: self.nixosConfigurations.${name}.config.cnix.server.infra.glance-agent;

  # Servers whose agent reports to this host.
  remotes =
    lib.filterAttrs (
      name: h:
        h.class == "server" && name != host && (agentOn name).enable && (agentOn name).from == host
    )
    hosts;
in [
  {
    type = "server-stats";
    servers =
      [
        {
          type = "local";
          name = host;
          "hide-mountpoints-by-default" = true;
          mountpoints = {
            "/" = {
              hide = false;
              name = "Root";
            };
            ${srv.mediaDir} = {
              hide = false;
              name = "Media";
            };
          };
        }
      ]
      ++ lib.mapAttrsToList (name: h: {
        type = "remote";
        inherit name;
        url = "http://${h.ip}:${toString (agentOn name).port}";
      })
      remotes;
  }
]
