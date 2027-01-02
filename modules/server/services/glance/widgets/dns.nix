{
  lib,
  srv,
  ...
}:
lib.optional srv.services.pihole.enable {
  type = "dns-stats";
  service = "pihole-v6";
  url = "http://127.0.0.1:${toString srv.services.pihole.port}";
  password = "\${PIHOLE_PASSWORD}";
  "hour-format" = "24h";
}
++ lib.optional srv.infra.technitium.enable {
  type = "dns-stats";
  service = "technitium";
  url = "http://127.0.0.1:${toString srv.infra.technitium.webPort}";
  # Glance appends this to the URL as is. node=cluster adds up all DNS servers.
  token = "\${TECHNITIUM_TOKEN}&node=cluster";
  "hour-format" = "24h";
}
