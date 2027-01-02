{
  lib,
  srv,
  ...
}:
lib.optional srv.infra.technitium.enable {
  type = "dns-stats";
  service = "technitium";
  url = "http://127.0.0.1:${toString srv.infra.technitium.webPort}";
  # Glance appends this to the URL as is. node=cluster adds up all DNS servers.
  token = "\${TECHNITIUM_TOKEN}&node=cluster";
  "hour-format" = "24h";
}
