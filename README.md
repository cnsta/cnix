# cnix

My NixOS daily driver. Desktop running on
[River](https://codeberg.org/river/river) and my own window manager,
[delta](https://github.com/cnsta/delta), currently in alpha state. The
configuration leans on small per-tool modules with a tiny custom helper (`clib`)
for host-scoped enables.

Some tools and apps I use:

- **[nh](https://github.com/nix-community/nh)**: A pretty cool "nix helper".
- **[agenix](https://github.com/ryantm/agenix)**: Age-based encryption.
- **[hjem](https://github.com/feel-co/hjem)**: Nix home management.
- **[helix](https://github.com/helix-editor/helix)**: Neat vim-like editor.
- **[kanata](https://github.com/jtroo/kanata)**: Keyboard mapping, good stuff.
- **[ashell](https://github.com/MalpenZibo/ashell)**: Status bar without
  needless bloat.
- **[fuzzel](https://codeberg.org/dnkl/fuzzel)**: App launcher, does what it
  says.
- **[microfetch](https://github.com/NotAShelf/microfetch)**: It's neofetch but
  better.
- **[yazi](https://github.com/sxyazi/yazi)**: Terminal file manager, fast af.
- **[nvf](https://github.com/NotAShelf/nvf)**: Neovim, configured in Nix.
- **[levee](https://github.com/cnsta/levee)**: My screen locker, goes with
  delta.
- **[silt](https://github.com/cnsta/silt)**: Tells me how the last boot ended,
  and why.
- **[byt](https://github.com/cnsta/byt)**: A little VPN switcher I wrote.
- **[litecrazy](https://github.com/cnsta/litecrazy)**: VERY niche mouse
  software.

## Hosts

- **bunk**: Thinkpad, L13 or thereabouts.
- **jimmy**: Homelab server. EPYC 7402P. Runs Hydra and the Nix cache.
- **kima**: Main desktop. 9950X, 6950 XT.
- **sobotka**: Homelab server. 3950X, Intel B580.
- **toothpc**: Brother's desktop. Intel CPU, Nvidia GPU.

## Structure

Quick map of the repository. Might not be 100% up to date.

```text
hosts/        # Per-host configs (hardware, settings, hjem)
lib/          # Custom helpers etc
modules/
├ programs/   # Various program modules
├ services/   # Various service modules
├ server/     # Homelab modules, sobotka and jimmy exclusive
└ settings/   # Cross-cutting option declarations
pkgs/         # Custom packages
scripts/      # Shell scripts
secrets/      # Agenix-encrypted secrets
system/       # Flake-level wiring (users, variables, substituters)
```

The shared `modules.nix` file in `modules/settings/` is a frequent edit point.
Every supported module appears once, host-scoped via single-letter shorthands
(`k` = kima, `s` = sobotka, etc.). The servers have their own in
[`modules/server/`](modules/server/README.md).

Reinstalling a host, or adding one? See [INSTALL.md](INSTALL.md).

## Inspiration

Much credit goes to the folks below, great resources! You'll find I've yanked
plenty from them.

- **[fufexan](https://github.com/fufexan/dotfiles.git)**
- **[Misterio77](https://github.com/Misterio77/nix-config.git)**
- **[NotAShelf](https://github.com/NotAShelf)**
- **[hlissner](https://github.com/hlissner/dotfiles)**
