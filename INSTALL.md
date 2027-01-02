# cnix fresh-install guide

Template for wiping any host and reinstalling straight from the flake, no
intermediate "throwaway" NixOS install, and the very first build pulls from
cache.cnst.dev.

Throughout this guide, `$HOST` is the host being installed and `$USER` is your
username. Examples use `bunk` (laptop, LUKS + XFS). Commands prefixed `desktop$`
run on another machine (e.g. kima); `iso$` runs in the live environment over
SSH.

## 0. Before you wipe (do this on the old install!)

The single most important step. The host's secrets are encrypted to
`hosts/$HOST/age_host.pub`, and the key that opens them is
`/var/lib/agenix/host.key`. If you save it now, the new install decrypts
everything immediately and **no rekeying is needed**. The SSH host key comes
along so other machines still recognize the host.

```bash
# On the machine being wiped. Both keys are root-only, hence sudo:
sudo tar -C / -cf - var/lib/agenix/host.key etc/ssh/ssh_host_ed25519_key{,.pub} \
  | ssh $USER@kima "umask 077; cat > keys-$HOST.tar"
```

Also grab anything else stateful you care about: `~/.ssh/`, browser profiles,
`~/Documents`, etc. Wiping kima? Save `~/.config/age/admin.key` first, nothing
can be rekeyed without it. If you forget the host key, see **Appendix A:
Rekeying**.

## 1. Boot the ISO and get SSH access

1. Boot the standard NixOS minimal ISO (graphical works too, minimal is enough).

2. On the live console, set a password so you can SSH in:

   ```bash
   passwd            # sets password for the 'nixos' user; sshd is already running
   ip a              # note the IP
   ```

3. From your desktop:

   ```bash
   desktop$ ssh nixos@<ip>
   iso$ sudo -i
   ```

Everything below happens over this SSH session, comfy keyboard, copy-paste, no
typing on the target machine.

## 2. Partition, encrypt, format

Reference layout: EFI boot partition, encrypted swap, and a LUKS container
holding an XFS root. Adjust sizes per host (swap ≈ RAM size if you want
hibernation, smaller otherwise).

```bash
export HOST=bunk
export USER=cnst
export DISK=/dev/nvme0n1 # verify with lsblk! SATA disks are /dev/sdX
                         # and partitions are ${DISK}1 not ${DISK}p1

# GPT: 1 = ESP 1G, 2 = swap (e.g. 16G), 3 = rest for root
parted "$DISK" -- mklabel gpt
parted "$DISK" -- mkpart ESP fat32 1MiB 1GiB
parted "$DISK" -- set 1 esp on
parted "$DISK" -- mkpart swap linux-swap 1GiB 17GiB
parted "$DISK" -- mkpart root 17GiB 100%

# LUKS on root and swap
cryptsetup luksFormat "${DISK}p3"
cryptsetup open "${DISK}p3" cryptroot
cryptsetup luksFormat "${DISK}p2"
cryptsetup open "${DISK}p2" cryptswap

# Filesystems
mkfs.fat -F32 -n BOOT "${DISK}p1"
mkswap /dev/mapper/cryptswap
mkfs.xfs -L nixos /dev/mapper/cryptroot

# Mount for install
mount /dev/mapper/cryptroot /mnt
mkdir -p /mnt/boot
mount -o fmask=0077,dmask=0077 "${DISK}p1" /mnt/boot
swapon /dev/mapper/cryptswap
```

For an unencrypted host, skip the `cryptsetup` steps and run `mkfs.xfs` /
`mkswap` directly on the partitions.

## 3. Clone the repo onto the target

The repo is public, so cloning needs no key, read-only HTTPS is fine for the
install; switch the remote to SSH afterwards.

```bash
mkdir -p /mnt/home/$USER
cd /mnt/home/$USER
git clone https://github.com/cnsta/cnix.git .nix-config
cd .nix-config
```

## 4. Regenerate hardware config and update the host

UUIDs (LUKS, filesystems, swap) are all new after a wipe, so the committed
`hardware-configuration.nix` is stale. Regenerate and overwrite:

```bash
nixos-generate-config --root /mnt --show-hardware-config \
  > hosts/$HOST/hardware-configuration.nix
```

## 5. Restore the host keys

```bash
desktop$ ssh nixos@<ip> sudo tar -C /mnt -xpf - < ~/keys-$HOST.tar
```

agenix decryption works from the very first activation, and sshd keeps its key
instead of generating a new one.

If you didn't save the keys → **Appendix A**.

Servers also unlock their disk over SSH (port 2222), and the bootloader needs
the key for that:

```bash
mkdir -p /mnt/etc/secrets/initrd
ssh-keygen -t ed25519 -N "" -f /mnt/etc/secrets/initrd/ssh_host_ed25519_key
```

## 6. Install, with your Hydra cache

The ISO doesn't know about cache.cnst.dev, so pass it explicitly. This makes the
_install itself_ pull your Hydra-built closure instead of building or hitting
only cache.nixos.org:

```bash
nixos-install --flake /mnt/home/$USER/.nix-config#$HOST \
  --option extra-substituters "https://cache.cnst.dev" \
  --option extra-trusted-public-keys "cache.cnst.dev-1:3yhqzi3xAXkgMsnsxyZVuB23ynVtoZm/J9fI9omutqU="
```

Notes:

- The cache only answers on the LAN and the tailnet. Anywhere else, leave out both
  `--option` lines.
- Flake support is handled by `nixos-install` itself, no need to enable
  experimental features first. If your ISO is old and complains, prefix with
  `NIX_CONFIG="experimental-features = nix-command flakes"`.

## 6.5 Set user password

The config doesn't declare a password for `$USER` (`system/users.nix` has no
`hashedPassword`), and `users.mutableUsers` defaults to true, so passwords are
state in `/etc/shadow` and were lost in the wipe. Set them now, inside the
installed system, before rebooting:

```bash
nixos-enter --root /mnt -c "passwd $USER"
# optional but wise as a fallback:
nixos-enter --root /mnt -c "passwd root"
```

Skipping this leaves $USER with a locked password: SSH keys work, but console
login won't.

> Declarative alternative: add
> `users.users.$USER.hashedPasswordFile = config.age.secrets.userPwd.path;`
> (hash generated with `mkpasswd -m sha-512`, stored as an agenix secret). Then
> this step disappears and `--no-root-passwd` is fully hands-off.

## 7. First boot and cleanup

```bash
iso$ reboot
```

After booting into the full system:

```bash
# Fix ownership of the repo (it was cloned as root from the ISO)
sudo chown -R $USER:users ~/.nix-config

# Switch remote to SSH now that your user key/agent is available
cd ~/.nix-config
git remote set-url origin ssh://forgejo@git.cnst.dev/cnst/cnix.git

# Commit the refreshed hardware config
git add hosts/$HOST/
git commit -m "$HOST: refresh hardware config after reinstall"
git push
```

Verify:

```bash
systemctl status          # degraded units?
ls -l /run/agenix/        # secrets decrypted?
nh os switch              # should be a no-op / trivial
```

Done. One install, first boot is the real system, first build came from Hydra.

---

## Appendix A: Rekeying agenix (lost/rotated host key)

If the old key is gone, the new install can't decrypt its secrets. Make a new
one on the host and show its public half:

```bash
sudo mkdir -p /var/lib/agenix
sudo age-keygen -o /var/lib/agenix/host.key
sudo age-keygen -y /var/lib/agenix/host.key
```

Put that line in `hosts/$HOST/age_host.pub`, and the host's new
`/etc/ssh/ssh_host_ed25519_key.pub` next to it. Then rekey on kima, which has
the admin key:

```bash
cd ~/.nix-config/secrets
env AGENIX_RULES=$PWD/agenix-rules.nix agenix -i ~/.config/age/admin.key --rekey
git commit -am "$HOST: new host key after reinstall" && git push
```

Then on the host: pull and `nh os switch`. Until this is done, anything
depending on agenix secrets (wifi passwords, tokens…) will fail on that host,
which is why step 0 exists.

## Appendix B: Adding a host

- `hosts/registry.nix`: name, system, class and an unused letter. Servers also
  need an `ip`.
- `hosts/$HOST/`: copy a similar host, then follow step 4 for its hardware
  config and Appendix A for its keys. `git add` it all, flakes ignore untracked
  files.
- `modules/services/agenix/default.nix`: an entry in `perHost`, empty is fine.
- Servers: a static DHCP lease for that `ip`, and `flush-initrd-network` from
  `hosts/jimmy/default.nix` with the right interface. Without it the host keeps
  its boot-time address and never gets any DNS.
