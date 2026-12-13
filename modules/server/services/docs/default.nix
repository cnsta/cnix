{
  config,
  clib,
  inputs,
  lib,
  pkgs,
  ...
}: let
  unit = "docs";
  cfg = config.cnix.server.services.${unit};
  system = pkgs.stdenv.hostPlatform.system;

  apps = [
    {
      name = "delta";
      description = "A window manager for river.";
      site = inputs.river-delta.packages.${system}.docs;
    }
  ];

  landing = pkgs.writeText "docs-index.html" ''
    <!DOCTYPE html>
    <html lang="en">
      <head>
        <meta charset="UTF-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1.0" />
        <meta name="color-scheme" content="dark light" />
        <title>docs.cnst.dev</title>
        <style>
          body { font: 1rem/1.6 system-ui, sans-serif; max-width: 40rem; margin: 4rem auto; padding: 0 1.5rem; }
          h1 { font-size: 1.6rem; margin-bottom: 2rem; }
          a { color: #4c7a5d; font-weight: 600; text-decoration: none; }
          @media (prefers-color-scheme: dark) { a { color: #83b598; } }
          a:hover { text-decoration: underline; }
          ul { list-style: none; padding: 0; }
          li { margin: 0 0 1rem; }
          footer { margin-top: 3rem; font-size: 0.9rem; opacity: 0.7; }
        </style>
      </head>
      <body>
        <h1>docs.cnst.dev</h1>
        <ul>
    ${lib.concatMapStrings (app: ''
        <li><a href="/${app.name}/">${app.name}</a> &mdash; ${app.description}</li>
      '')
      apps}
        </ul>
        <footer><a href="https://cnst.dev">cnst.dev</a> &middot; <a href="https://git.cnst.dev">git.cnst.dev</a></footer>
      </body>
    </html>
  '';

  root = pkgs.linkFarm "docs-site" (
    [
      {
        name = "index.html";
        path = landing;
      }
    ]
    ++ map (app: {
      inherit (app) name;
      path = app.site;
    })
    apps
  );
in {
  config = lib.mkIf cfg.enable {
    services.nginx = {
      enable = true;
      virtualHosts.${unit} = {
        serverName = clib.server.mkFullDomain config cfg;
        listen = [
          {
            addr = "127.0.0.1";
            inherit (cfg) port;
          }
        ];
        forceSSL = false;
        inherit root;
        extraConfig = "absolute_redirect off;";
        locations = {
          "/".tryFiles = "$uri $uri/ =404";
          "~ ^/(?<app>[^/]+)/".extraConfig = ''
            try_files $uri $uri/ =404;
            error_page 404 /$app/404.html;
          '';
        };
      };
    };
  };
}
