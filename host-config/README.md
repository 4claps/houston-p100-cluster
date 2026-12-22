# Host configuration

Snapshot of the host's own configuration, taken 2026-12-21 before the boot SSD was replaced and
Fedora reinstalled. These are reference copies, not a provisioning tool.

`${HOME}` and `GPU-UUID-OF-P100-*` are placeholders: systemd and plain `docker run` scripts do not
expand them for you, so put the real values in before use. Real UUIDs come from `nvidia-smi -L`.

| Folder | Goes to | What it is |
|---|---|---|
| `sbin/` | `/usr/local/bin` (on Fedora 44, `/usr/local/sbin` links there) | GPU driver boot script, fan control, `nvidia-smi` wrapper |
| `systemd/` | `/etc/systemd/system` | Services and drop-ins |
| `etc/` | see below | Kernel module, Docker, containerd, SELinux and GRUB settings |
| `serve/` | the matching folder under `/data` | Model server launch scripts |
| `compose/` | one folder per file, as `docker-compose.yml` | Docker Compose services |
| `packages.txt` | | Packages installed by name (kernels left out) |

Files in `etc/`: `daemon.json` → `/etc/docker/`, `containerd-config.toml` → `/etc/containerd/config.toml`,
`*.conf` → `/etc/modprobe.d/`, `default-grub` → `/etc/default/grub`, `sysconfig-lm_sensors` →
`/etc/sysconfig/lm_sensors`, `rpm-macros.nvidia-kmod` →
`/etc/rpm/macros.nvidia-kmod`. `selinux-file_contexts.subs` is written by
`semanage fcontext -a -e /var/lib/docker /data/docker` (same for containerd).

Not included: keys, user accounts, network, firewall and sudo files, exporter binaries, driver
modules and firmware.

## Order matters on a new install

1. Mount the data disk at `/data`.
2. Put the Docker, containerd and SELinux settings in place **before Docker first starts**. Images and
   containers live on `/data`, and Docker would otherwise create an empty store on the boot disk.
3. Restore the home directory before starting Docker too. Containers mount folders from it, and Docker
   creates missing ones as empty, root-owned folders.
4. Start `gpu-fan-control` and check that the fans respond **before installing the GPUs**. The cards are
   passively cooled.
5. Turn Secure Boot off if the new install boots in UEFI mode, or the kernel rejects the drivers.
6. Put `macros.nvidia-kmod` in place before building the 580 driver. The package picks the open or
   proprietary module from the cards present at build time, and the open one does not support these cards.
7. `p100-rs-boot.sh` needs a driver module built for the running kernel. Without one it leaves the
   cards on the stock driver.
