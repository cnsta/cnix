# cnixlab

This is my homelab/server setup. It's a young project and big changes are
common. Started as a "fork" of @notthebee's config but has since diverged quite
a bit.

## Features

I do like my Traefik/DNS "automation" solution: as I add and test new services
in [`modules.nix`](modules.nix), their domains and DNS entries are generated
automatically. This idea stems from @jtojnar's postgres module, which is quite
neat.

Other than that, it's a pretty stock standard NixOS homelab. You'll find native
services, Podman containers, monitoring, nightly backups, Home Assistant, your
usual arr suite and more.
