{
  config,
  lib,
  clib,
  srv,
  unit,
  helpers,
  ...
}: let
  inherit (helpers) mkIcon publicUrl;

  host = config.networking.hostName;

  services =
    lib.concatMapAttrs (
      h: c: lib.mapAttrs (_: s: s // {host = h;}) (lib.filterAttrs (_: s: s.enable) c.cnix.server.services)
    )
    srv.servers;

  # Display order; categories not listed here are appended alphabetically,
  # so a new category in modules.nix can never silently disappear.
  order = [
    "Infra"
    "Media"
    "Downloads"
    "Cloud"
    "Dev"
    "Communication"
    "Automation"
  ];

  used = lib.unique (lib.filter (c: c != "") (lib.mapAttrsToList (_: s: s.dashboard.category) services));
  categories = lib.filter (c: lib.elem c used) order ++ lib.sort lib.lessThan (lib.subtractLists order used);

  servicesIn = category:
    lib.filterAttrs (
      name: s:
        name != unit && s.dashboard.category == category
    )
    services;

  checkUrlFor = s:
    if s.dashboard.checkUrl != ""
    then s.dashboard.checkUrl
    else if s.host == host
    then "http://localhost:${toString s.port}${s.dashboard.checkPath}"
    else "${clib.server.mkUrl config s}${s.dashboard.checkPath}";

  mkSite = _name: s:
    lib.filterAttrs (_: v: v != null) ({
        title = s.dashboard.name;
        url = publicUrl s;
        icon = mkIcon s.dashboard.icon;
        inherit (s.dashboard) timeout;
      }
      // lib.optionalAttrs (s.dashboard.check == "local") {
        "check-url" = checkUrlFor s;
      }
      // lib.optionalAttrs (s.dashboard.altStatusCodes != []) {
        "alt-status-codes" = s.dashboard.altStatusCodes;
      });

  sitesFor = cat: lib.mapAttrsToList mkSite (servicesIn cat);

  # customSites = {
  #   Infra = [
  #     {
  #       title = "MikroTik";
  #       url = "https://192.168.88.1";
  #       icon = mkIcon "sh-mikrotik";
  #       "alt-status-codes" = [401 403];
  #     }
  #   ];
  # };

  monitors =
    map (cat: {
      type = "monitor";
      title = cat;
      cache = "5m";
      sites = sitesFor cat;
    })
    (lib.filter (c: sitesFor c != []) categories);
in
  lib.optional (monitors != []) {
    type = "split-column";
    "max-columns" = 3;
    widgets = monitors;
  }
