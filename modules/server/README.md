# cnixlab

- [`modules.nix`](modules.nix): what runs where, and the place to change it.
- [`options.nix`](options.nix): the options all services share.
- [`services/`](services): one module per service.
- [`infra/`](infra): what the services rely on.

## How a service works

Each service has an entry in `modules.nix` with its host, subdomain, port and
who can reach it. Its DNS records, Traefik route, Cloudflare tunnel,
Authelia gate and dashboard tile are all generated from that.

`exposure` decides who can reach it:

- `local`: the LAN, and the tailnet too if it's behind Authelia.
- `tailscale`: the LAN and the tailnet.
- `tunnel`, `dedicated-tunnel`: the internet, through Cloudflare.
- `public`: the internet, directly.

To add one, write its module, import it in `services/default.nix` and give it an
entry in `modules.nix`.

## Services

- **Login**: Authelia and LLDAP. Admins need two factors.
- **Monitoring**: Grafana, Prometheus, Uptime Kuma, Speedtest Tracker, and
  Glance as the dashboard.
- **Dev**: Forgejo, Hydra, Harmonia as the binary cache, and a docs site.
- **Media**: Jellyfin, Navidrome, Music Assistant, Aurral, Seerr, Dispatcharr,
  Tdarr and the usual arr suite.
- **Downloads**: qBittorrent, SABnzbd and slskd.
- **Cloud**: Immich, Memos and Vaultwarden.
- **The rest**: Headscale, Home Assistant, Miniflux and ntfy.

Most of the media and all of the downloads run in Podman containers, the rest is
mostly native NixOS services.

## Infra

- **traefik**: reverse proxy, with wildcard certificates from Let's Encrypt.
- **technitium**: DNS with ad blocking, kept in sync between the servers.
- **gluetun**: VPN containers that the arr suite and downloads run inside.
- **anubis**, **crowdsec**, **fail2ban**: keep scrapers and worse out.
- **backup**: nightly encrypted restic backups to the other server.
- **glance-agent**: puts the other server on the Glance dashboard.
- **www**: my website and the Cloudflare tunnels.
