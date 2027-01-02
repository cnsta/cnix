{
  lib,
  config,
  hosts,
  self,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.cnix.server;
  ifTheyExist = groups: builtins.filter (group: builtins.hasAttr group config.users.groups) groups;
in {
  options.cnix.server = {
    servers = mkOption {
      type = types.lazyAttrsOf types.raw;
      readOnly = true;
      internal = true;
      default =
        lib.mapAttrs (
          name: _:
            if name == config.networking.hostName
            then config
            else self.nixosConfigurations.${name}.config
        )
        (lib.filterAttrs (_: h: h.class == "server") hosts);
      description = "Config of every server, by host name, for modules that serve or reach services on other hosts.";
    };
    enable = lib.mkEnableOption "The server services and configuration variables";
    user = lib.mkOption {
      default = "share";
      type = lib.types.str;
      description = ''
        User to run the server services as
      '';
    };
    group = lib.mkOption {
      default = "share";
      type = lib.types.str;
      description = ''
        Group to run the server services as
      '';
    };
    uid = lib.mkOption {
      default = 1000;
      type = lib.types.int;
      description = ''
        UID to run the server services as
      '';
    };
    gid = lib.mkOption {
      default = 1000;
      type = lib.types.int;
      description = ''
        GID to run the server services as
      '';
    };
    timeZone = lib.mkOption {
      default = config.time.timeZone;
      defaultText = lib.literalExpression "config.time.timeZone";
      type = lib.types.str;
      description = ''
        Time zone to be used for the server services
      '';
    };
    smtp = mkOption {
      default = null;
      description = ''
        Outgoing mail relay shared by server services (Grafana alerts, Forgejo
        notifications). Null disables mail: alert rules still evaluate but
        nothing is sent.
      '';
      type = types.nullOr (types.submodule {
        options = {
          host = mkOption {
            type = types.str;
            example = "smtp.example.com:587";
            description = "Relay as host:port (STARTTLS).";
          };
          user = mkOption {
            type = types.str;
            description = "SMTP login.";
          };
          from = mkOption {
            type = types.str;
            example = "noreply@cnst.dev";
            description = "Sender address: the one the token is bound to. Services may add a display name.";
          };
          passwordFile = mkOption {
            type = types.path;
            description = "File holding the SMTP password, readable by the consuming service.";
          };
        };
      });
    };
    mediaDir = mkOption {
      type = types.str;
      default = "/mnt/data";
      description = "Media/downloads root, mounted as /data in the media containers.";
    };
    publicIp = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "203.0.113.7";
      description = ''
        WAN IPv4 the public A records point at. Tailnet clients reach headscale
        through it, never through the tunnel headscale itself provides.
      '';
    };
    tailnet = {
      ip = mkOption {
        type = types.str;
        description = "This server's tailnet IPv4 address (inside site.subnets.tailnet4). Tailnet service names resolve to it.";
      };
      groups = mkOption {
        type = types.attrsOf (types.listOf types.str);
        default = {};
        example = {
          admins = ["adam@cnst.dev"];
          users = ["someone@example.com"];
        };
        description = ''
          Headscale ACL groups as group name -> headscale users (email for OIDC users,
          see `headscale users list`). `admins` reach everything, every other group
          reaches only the servers' DNS and HTTPS.
        '';
      };
    };
    services = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          {name, ...} @ svcArgs: let
            svc = svcArgs.config;
            displayName = titleCase name;
            iconName = "${name}.svg";
            titleCase = s:
              lib.concatMapStringsSep " "
              (w:
                if w == ""
                then w
                else lib.toUpper (lib.substring 0 1 w) + lib.substring 1 (-1) w)
              (lib.splitString "-" s);
          in {
            options = {
              enable = lib.mkEnableOption "the service";
              routed = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = "Whether this service is included in automated reverse proxy routing and DNS records.";
              };
              subdomain = lib.mkOption {
                type = lib.types.str;
                default = name;
                defaultText = lib.literalExpression "the attribute name";
                description = ''
                  Subdomain for the service. Defaults to the attribute name;
                  override only when the public name differs (forgejo -> git).
                '';
              };
              exposure = lib.mkOption {
                type = lib.types.enum [
                  "local"
                  "public"
                  "tunnel"
                  "dedicated-tunnel"
                  "tailscale"
                ];
                default = "local";
                description = "Controls where the service is exposed";
              };
              localAlias = mkOption {
                type = types.bool;
                default = false;
                description = ''
                  Also answer on <subdomain>.<local domain> (Traefik router, DNS
                  record, tailnet name), for services whose public name LAN clients
                  shouldn't need (Authelia).
                '';
              };
              vpn = mkOption {
                type = types.nullOr types.str;
                default = null;
                example = "arr";
                description = ''
                  Run inside this cnix.server.infra.gluetun instance's network
                  namespace; the instance publishes `port` on 127.0.0.1.
                '';
              };
              ingress = lib.mkOption {
                type = lib.types.attrsOf lib.types.str;
                default = {};
                description = "Extra cloudflared ingress entries as subdomain -> service URL mappings.";
                example = {
                  "matrix" = "http://127.0.0.1:11338";
                };
              };
              tunnelPort = mkOption {
                type = types.nullOr types.port;
                default = null;
                description = ''
                  Loopback port the Cloudflare tunnel connects to instead of `port`, for
                  a proxy that filters public requests. `anubis.port` overrides it.
                '';
              };
              anubis = {
                port = mkOption {
                  type = types.nullOr types.port;
                  default = null;
                  description = ''
                    Loopback port for an Anubis proof-of-work gate on this service's
                    Cloudflare tunnel (exposure "tunnel" or "dedicated-tunnel"): the
                    tunnel targets Anubis, which proxies to `port`. LAN and tailnet
                    traffic through Traefik skips it. Null disables it.
                  '';
                };
                extraBots = mkOption {
                  type = types.listOf types.attrs;
                  default = [];
                  description = "Extra Anubis policy rules, after its defaults.";
                };
              };
              auth = mkOption {
                type = types.bool;
                default = svc.exposure == "local";
                description = ''
                  Put Authelia forwardAuth in front of this service's Traefik router.
                  Disable for services with their own auth, or whose native clients
                  can't complete a browser redirect (mobile apps, API consumers).
                '';
              };
              groups = mkOption {
                type = types.listOf types.str;
                default = ["admins"];
                description = ''
                  lldap groups allowed to use this service, enforced by Authelia (forwardAuth
                  when `auth` is set, and the OIDC client's authorization policy). Services
                  with neither are gated only by the network.
                '';
              };
              middlewares = mkOption {
                type = types.listOf types.str;
                default = [];
                description = "Extra Traefik middlewares, applied after the access gate.";
              };
              securityHeaders = mkOption {
                type = types.bool;
                default = true;
                description = ''
                  Apply Traefik's shared security-headers middleware. Disable for services
                  that send their own (it overrides theirs, e.g. vaultwarden's).
                '';
              };
              port = lib.mkOption {
                type = lib.types.int;
                default = 80;
                description = "The port to host service on.";
              };
              configDir = lib.mkOption {
                type = lib.types.path;
                default = "/var/lib/${name}";
                description = "Configuration directory for ${name}.";
              };
              dashboard = lib.mkOption {
                default = {};
                type = lib.types.submodule {
                  options = {
                    name = lib.mkOption {
                      type = lib.types.str;
                      default = displayName;
                      defaultText = lib.literalExpression "the attribute name, title-cased";
                      description = "Display name on the dashboard.";
                    };
                    icon = lib.mkOption {
                      type = lib.types.str;
                      default = iconName;
                      defaultText = lib.literalExpression "\"\${name}.svg\"";
                      description = "Icon filename for the homepage tile.";
                    };
                    category = lib.mkOption {
                      type = lib.types.str;
                      default = "";
                      description = ''
                        Dashboard grouping. Each non-empty category becomes one Glance
                        `monitor` widget. Empty means the service is not shown.
                      '';
                    };
                    path = lib.mkOption {
                      type = lib.types.str;
                      default = "";
                      example = "/admin";
                      description = "Optional path suffix for the dashboard link (e.g. /admin).";
                    };
                    check = lib.mkOption {
                      type = lib.types.enum ["local" "public"];
                      default = "local";
                      description = ''
                        "local" hits http://127.0.0.1:<port> directly, bypassing Traefik
                        and Authelia.

                        "public" checks the same URL the tile links to.
                      '';
                    };
                    checkPath = lib.mkOption {
                      type = lib.types.str;
                      default = "";
                      example = "/health";
                      description = ''
                        Path appended to the loopback health check URL. Useful when a
                        service answers non-200 on / but exposes a health endpoint.
                      '';
                    };
                    altStatusCodes = lib.mkOption {
                      type = lib.types.listOf lib.types.int;
                      default = [];
                      example = [401 403];
                      description = "Extra HTTP status codes that should count as up.";
                    };
                    checkUrl = lib.mkOption {
                      type = lib.types.str;
                      default = "";
                      example = "http://localhost:2283/api/server/ping";
                      description = ''
                        Explicit health check URL, bypassing the derived
                        http://127.0.0.1:<port><checkPath>. Note that "localhost" and
                        "127.0.0.1" are not interchangeable here: Node-based services that bind
                        to "localhost" often end up on ::1 only.
                      '';
                    };

                    timeout = lib.mkOption {
                      type = lib.types.str;
                      default = "5s";
                      description = "How long Glance waits for the health check to answer.";
                    };

                    container = lib.mkOption {
                      default = {};
                      description = ''
                        Marks this service as backed by an OCI/podman container, which adds it
                        to Glance's docker-containers widget alongside its monitor entry.
                      '';
                      type = lib.types.submodule {
                        options = {
                          name = lib.mkOption {
                            type = lib.types.str;
                            default = "";
                            example = "immich_server";
                            description = ''
                              The container's name as podman reports it (`podman ps --format
                              '{{.Names}}'`). With virtualisation.oci-containers this is the
                              attribute name from oci-containers.containers, which is not
                              necessarily the same as this service's attribute name. Empty
                              means the service isn't containerised.
                            '';
                          };
                          children = lib.mkOption {
                            type = lib.types.attrsOf lib.types.str;
                            default = {};
                            example = {
                              immich_postgres = "DB";
                              immich_redis = "Redis";
                            };
                            description = ''
                              Sidecar containers to nest under this one, as container name ->
                              display label. They collapse into the parent's tile and a failure
                              in any of them propagates up to it.
                            '';
                          };
                        };
                      };
                    };
                  };
                };
                description = "Dashboard metadata for this service.";
              };
            };
          }
        )
      );
    };
  };

  config = lib.mkIf cfg.enable {
    users = {
      groups.${cfg.group} = {
        gid = cfg.gid;
      };
      users.${cfg.user} = {
        uid = cfg.uid;
        isSystemUser = true;
        group = cfg.group;
        extraGroups = ifTheyExist [
          "audio"
          "video"
          "fail2ban"
          "vaultwarden"
          "share"
          "render"
          "input"
          "traefik"
        ];
      };
    };
  };
}
