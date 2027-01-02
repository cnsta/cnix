{
  config,
  lib,
  clib,
  pkgs,
  self,
  ...
}: let
  unit = "authelia";
  cfg = config.cnix.server.services.${unit};
  srv = config.cnix.server;
  domain = clib.server.mkDomain config cfg;
  localDomain = config.cnix.settings.site.domains.local;

  www = srv.infra.www;
  bgOrigin = "https://${www.url}";
  themed =
    (pkgs.authelia.override {
      authelia-web = pkgs.authelia.web.overrideAttrs (old: {
        postPatch =
          (old.postPatch or "")
          + ''
            cp -r ${./theme} src/cnix-theme
            chmod -R u+w src/cnix-theme
            cat src/cnix-theme/theme.css >> src/index.css
          ''
          + lib.optionalString www.enable ''
            printf '\n:root { --cnix-bg: url("%s/assets/bg.webp"); }\n' ${bgOrigin} >> src/index.css
          '';
      });
    }).overrideAttrs (old:
      lib.optionalAttrs www.enable {
        postPatch =
          (old.postPatch or "")
          + ''
            substituteInPlace internal/server/gen.go --replace-quiet \
              "\"default-src 'self'; base-uri 'self';" \
              "\"default-src 'self'; img-src 'self' ${bgOrigin}; base-uri 'self';"
          '';
      });

  authHost = clib.server.hostOf config unit;

  forwardAuth = url: {
    address = "${url}/api/authz/forward-auth";
    trustForwardHeader = true;
    maxResponseBodySize = 8192;
    authResponseHeaders = [
      "Remote-User"
      "Remote-Groups"
      "Remote-Email"
      "Remote-Name"
    ];
  };

  subjectsFor = groups: map (g: "group:${g}") groups;

  serviceRules = lib.concatLists (lib.mapAttrsToList (_: server:
      lib.mapAttrsToList (_: s: {
        domain = clib.server.mkFullDomain server s;
        subject = subjectsFor s.groups;
        policy = "one_factor";
      }) (lib.filterAttrs (_: s: s.auth) (clib.server.routable server)))
    srv.servers);
in {
  imports = [
    ./clients.nix
  ];

  config = lib.mkMerge [
    (lib.mkIf (!cfg.enable) {
      services.authelia.instances.main.secrets.manual = true;
    })

    (lib.mkIf (!cfg.enable && authHost != null && srv.infra.traefik.enable) {
      services.traefik.dynamicConfigOptions.http.middlewares.${unit}.forwardAuth =
        forwardAuth "https://${srv.servers.${authHost}.cnix.server.services.${unit}.subdomain}.${localDomain}";
    })

    (lib.mkIf cfg.enable {
      age.secrets = {
        autheliaSession = {
          owner = unit;
          group = "users";
          file = "${self}/secrets/autheliaSession.age";
        };
        autheliaStorage = {
          owner = unit;
          group = "users";
          file = "${self}/secrets/autheliaStorage.age";
        };
        autheliaJwt = {
          owner = unit;
          group = "users";
          file = "${self}/secrets/autheliaJwt.age";
        };
        # autheliaSmtp = {
        #   owner = unit;
        #   group = "users";
        #   file = "${self}/secrets/cnixpost.age";
        # };
        autheliaPostgres = {
          owner = unit;
          group = "users";
          file = "${self}/secrets/autheliaPostgres.age";
        };
        autheliaOidcHmac = {
          owner = unit;
          group = "users";
          file = "${self}/secrets/autheliaOidcHmac.age";
        };
        autheliaOidcIssuerKey = {
          owner = unit;
          group = "users";
          file = "${self}/secrets/autheliaOidcIssuerPem.age";
        };
        lldapAdminPasswordAuthelia = {
          owner = unit;
          group = "users";
          file = "${self}/secrets/lldapAdminPassword.age";
        };
      };

      cnix.server.infra = {
        fail2ban.jails.${unit} = {
          serviceName = "${unit}-main";
          failRegex = ''"msg":"Unsuccessful \S+ authentication attempt.*"remote_ip":"<ADDR>"'';
        };
        postgresql.databases = [
          {
            database = unit;
          }
        ];
      };

      services = {
        traefik.dynamicConfigOptions.http.middlewares.${unit}.forwardAuth = forwardAuth "http://localhost:${toString cfg.port}";

        authelia.instances.main = {
          enable = true;
          user = unit;
          group = unit;
          package = themed;
          secrets = {
            jwtSecretFile = config.age.secrets.autheliaJwt.path;
            oidcHmacSecretFile = config.age.secrets.autheliaOidcHmac.path;
            oidcIssuerPrivateKeyFile = config.age.secrets.autheliaOidcIssuerKey.path;
            sessionSecretFile = config.age.secrets.autheliaSession.path;
            storageEncryptionKeyFile = config.age.secrets.autheliaStorage.path;
          };
          settings = {
            theme = "dark";
            server = {
              address = "tcp://127.0.0.1:${toString cfg.port}";
              # logo.png (shown above the form) + favicon.ico
              asset_path = "${./assets}";
            };
            session = {
              cookies = [
                {
                  domain = domain;
                  authelia_url = "https://${cfg.subdomain}.${domain}";
                  default_redirection_url = "https://${domain}";
                }
                {
                  domain = localDomain;
                  authelia_url = "https://${cfg.subdomain}.${localDomain}";
                  default_redirection_url = "https://${localDomain}";
                }
              ];
              redis.host = "/run/redis-authelia-main/redis.sock";
            };
            access_control = {
              default_policy = "deny";
              rules = lib.mkAfter ([
                  {
                    domain = ["*.${domain}" "*.${localDomain}"];
                    subject = subjectsFor ["admins"];
                    policy = "two_factor";
                  }
                ]
                ++ serviceRules);
            };
            password_policy.standard = {
              enabled = true;
              min_length = 12;
            };
            webauthn = {
              enable_passkey_login = true;
              experimental_enable_passkey_uv_two_factors = true;
              experimental_enable_passkey_upgrade = true;
              selection_criteria = {
                attachment = "platform";
                discoverability = "required";
                user_verification = "preferred";
              };
              attestation_conveyance_preference = "direct";
              filtering.prohibit_backup_eligibility = false;
              metadata = {
                enabled = false;
                validate_trust_anchor = true;
                validate_entry = false;
                validate_status = true;
                validate_entry_permit_zero_aaguid = false;
              };
            };
            authentication_backend.ldap = {
              implementation = "lldap";
              address = "ldap://localhost:${toString config.services.lldap.settings.ldap_port}";
              base_dn = config.services.lldap.settings.ldap_base_dn;
              users_filter = "(&({username_attribute}={input})(objectClass=person))";
              groups_filter = "(member={dn})";
              user = "uid=${config.services.lldap.settings.ldap_user_dn},ou=people,${config.services.lldap.settings.ldap_base_dn}";
            };
            storage.postgres = {
              address = "unix:///run/postgresql";
              database = unit;
              username = unit;
            };
            notifier.filesystem = {
              filename = "/var/lib/authelia-main/notifications.txt";
            };
            # notifier.smtp = {
            #   address = "${config.site.email.server}:${toString config.site.email.port}";
            #   username = config.site.email.username;
            #   sender = "${config.site.domain} — Authentication <services.authentication@${config.site.domain}>";
            #   subject = "{title}";
            # };
            log.level = "info";
            identity_providers.oidc = {
              cors = {
                endpoints = [
                  "authorization"
                  "token"
                  "revocation"
                  "introspection"
                  "userinfo"
                ];
                allowed_origins_from_client_redirect_uris = true;
              };
              authorization_policies.default = {
                default_policy = "one_factor";
                rules = [
                  {
                    policy = "deny";
                    subject = "group:lldap_strict_readonly";
                  }
                ];
              };
            };
          };
          environmentVariables = {
            AUTHELIA_STORAGE_POSTGRES_PASSWORD_FILE = config.age.secrets.autheliaPostgres.path;
            AUTHELIA_AUTHENTICATION_BACKEND_LDAP_PASSWORD_FILE =
              config.age.secrets.lldapAdminPasswordAuthelia.path;
            # AUTHELIA_NOTIFIER_SMTP_PASSWORD_FILE = config.age.secrets.autheliaSmtp.path;
          };
        };

        redis.servers.authelia-main = {
          enable = true;
          user = unit;
          port = 0;
          unixSocket = "/run/redis-authelia-main/redis.sock";
          unixSocketPerm = 600;
        };
      };

      systemd.services."authelia-main" = let
        dependencies = [
          "postgresql.service"
          "lldap.service"
        ];
      in {
        after = dependencies;
        requires = dependencies;
      };

      users = {
        users.${unit} = {
          group = unit;
          isSystemUser = true;
        };
        groups.${unit} = {};
      };
    })
  ];
}
