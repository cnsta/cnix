let
  keys = import ./keys.nix;
  read = p: builtins.replaceStrings ["\n"] [""] (builtins.readFile p);

  admin = read ./admin.pub;
  forHost = h:
    if keys ? ${h} && keys.${h} ? ageHost
    then [keys.${h}.ageHost]
    else throw "agenix-rules: missing hosts/${h}/age_host.pub";

  kima = forHost "kima";
  bunk = forHost "bunk";
  sobotka = forHost "sobotka";
  ziggy = forHost "ziggy";
  toothpc = forHost "toothpc";

  all = kima ++ bunk ++ sobotka ++ ziggy ++ toothpc;
in
  # every secret: admin + the consuming hosts
  builtins.mapAttrs (_: r: r // {publicKeys = [admin] ++ r.publicKeys;}) {
    # sobotka-specific
    "vaultwardenEnvironment.age".publicKeys = sobotka;
    "cloudflareFirewallApiKey.age".publicKeys = sobotka;
    "vaultwardenCloudflared.age".publicKeys = sobotka;
    "gluetunQbtEnvironment.age".publicKeys = sobotka;
    "gluetunSlskdEnvironment.age".publicKeys = sobotka;
    "gluetunDispatcharrEnvironment.age".publicKeys = sobotka;
    "gluetunArrEnvironment.age".publicKeys = sobotka;
    "sobotkaPihole.age".publicKeys = sobotka;
    "slskd.age".publicKeys = sobotka;
    "wwwCloudflared.age".publicKeys = sobotka;
    "lldapAdminPassword.age".publicKeys = sobotka;
    "lldapJwt.age".publicKeys = sobotka;
    "lldapKeySeed.age".publicKeys = sobotka;
    "autheliaSession.age".publicKeys = sobotka;
    "autheliaStorage.age".publicKeys = sobotka;
    "autheliaJwt.age".publicKeys = sobotka;
    "autheliaPostgres.age".publicKeys = sobotka;
    "autheliaOidcHmac.age".publicKeys = sobotka;
    "autheliaOidcIssuerPem.age".publicKeys = sobotka;
    "mailRspamdCtrlPw.age".publicKeys = sobotka;
    "immichOidcSecret.age".publicKeys = sobotka;
    "forgejoCloudflared.age".publicKeys = sobotka;
    "autheliaCloudflared.age".publicKeys = sobotka;
    "grafanaSecretKey.age".publicKeys = sobotka;
    "grafanaOidcSecret.age".publicKeys = sobotka;
    "smtp.age".publicKeys = sobotka;
    "flaresolverrEnvironment.age".publicKeys = sobotka;
    "prowlarrEnvironment.age".publicKeys = sobotka;
    "sonarrEnvironment.age".publicKeys = sobotka;
    "radarrEnvironment.age".publicKeys = sobotka;
    "bazarrEnvironment.age".publicKeys = sobotka;
    "sabnzbdEnvironment.age".publicKeys = sobotka;
    "qbtEnvironment.age".publicKeys = sobotka;
    "minifluxEnvironment.age".publicKeys = sobotka;
    "minifluxPgPwd.age".publicKeys = sobotka;
    "ntfyEnvironment.age".publicKeys = sobotka;
    "harmoniaSignKey.age".publicKeys = sobotka;
    "headscaleOidc.age".publicKeys = sobotka;
    "headplaneEnv.age".publicKeys = sobotka;
    "jellyfinEnvironment.age".publicKeys = sobotka;
    "jellyfinCloudflared.age".publicKeys = sobotka;
    "fluxerEnvironment.age".publicKeys = sobotka;
    "glanceEnvironment.age".publicKeys = sobotka;
    "speedtestEnvironment.age".publicKeys = sobotka;
    "dispatcharrEnvironment.age".publicKeys = sobotka;
    "aurralEnvironment.age".publicKeys = sobotka;

    # kima-specific
    "ntfyClientToken.age".publicKeys = kima;

    # ziggy-specific
    "ziggyPihole.age".publicKeys = ziggy;
    "hsPreauth.age".publicKeys = sobotka;

    # sobotka + ziggy
    "keepalived.age".publicKeys = sobotka ++ ziggy;
    "traefikEnv.age".publicKeys = sobotka ++ ziggy;

    # toothpc-specific
    "toothpcSmbCredentials.age".publicKeys = toothpc;
  }
