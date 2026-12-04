# Installation

## Prerequisites

Requires Linux with systemd and an Alienware Alpha R1 (ASM100) exposing the
`alienware-wmi` sysfs interface. Building from source additionally requires
Go 1.23+, make, and a C compiler for race tests. The optional widget requires
Omarchy's Quickshell-based shell with `qs.Ui`.

## Install from GitHub Releases (recommended)

Download the package for your distribution from the
[GitHub Releases](https://github.com/srmr-net/alphactl/releases) page (replace
`<version>` with the release number, e.g. `0.1.0`):

**Arch Linux / Omarchy:**

```sh
curl -fsSLO "https://github.com/srmr-net/alphactl/releases/download/v<version>/alphactl-<version>-1-x86_64.pkg.tar.zst" &&
curl -fsSLO "https://github.com/srmr-net/alphactl/releases/download/v<version>/SHA256SUMS" &&
sudo bash -euo pipefail -c '
  dir="$(mktemp -d /tmp/alphactl-install.XXXXXX)"
  cleanup() { rm -rf -- "$dir"; }
  trap cleanup EXIT
  pkg="$(basename -- "$1")"
  install -o root -g root -m 0600 -- "$1" "$dir/$pkg"
  install -o root -g root -m 0600 -- "$2" "$dir/SHA256SUMS"
  (cd "$dir" && sha256sum -c SHA256SUMS --ignore-missing)
  pacman -U -- "$dir/$pkg"
' _ "./alphactl-<version>-1-x86_64.pkg.tar.zst" ./SHA256SUMS
```

*(With GitHub CLI installed, you can also chain `gh attestation verify "./alphactl-<version>-1-x86_64.pkg.tar.zst" --repo srmr-net/alphactl &&` before `sudo bash ...`.)*

**Debian / Ubuntu:**

```sh
curl -fsSLO "https://github.com/srmr-net/alphactl/releases/download/v<version>/alphactl_<version>-1_amd64.deb" &&
curl -fsSLO "https://github.com/srmr-net/alphactl/releases/download/v<version>/SHA256SUMS" &&
sudo bash -euo pipefail -c '
  dir="$(mktemp -d /tmp/alphactl-install.XXXXXX)"
  cleanup() { rm -rf -- "$dir"; }
  trap cleanup EXIT
  pkg="$(basename -- "$1")"
  install -o root -g root -m 0600 -- "$1" "$dir/$pkg"
  install -o root -g root -m 0600 -- "$2" "$dir/SHA256SUMS"
  (cd "$dir" && sha256sum -c SHA256SUMS --ignore-missing)
  apt install -- "$dir/$pkg"
' _ "./alphactl_<version>-1_amd64.deb" ./SHA256SUMS
```

**Fedora / RHEL:**

```sh
curl -fsSLO "https://github.com/srmr-net/alphactl/releases/download/v<version>/alphactl-<version>-1.x86_64.rpm" &&
curl -fsSLO "https://github.com/srmr-net/alphactl/releases/download/v<version>/SHA256SUMS" &&
sudo bash -euo pipefail -c '
  dir="$(mktemp -d /tmp/alphactl-install.XXXXXX)"
  cleanup() { rm -rf -- "$dir"; }
  trap cleanup EXIT
  pkg="$(basename -- "$1")"
  install -o root -g root -m 0600 -- "$1" "$dir/$pkg"
  install -o root -g root -m 0600 -- "$2" "$dir/SHA256SUMS"
  (cd "$dir" && sha256sum -c SHA256SUMS --ignore-missing)
  dnf install -- "$dir/$pkg"
' _ "./alphactl-<version>-1.x86_64.rpm" ./SHA256SUMS
```

Then grant your user socket access and enable the socket:

```sh
sudo usermod -aG alphactl "$USER"
sudo systemctl enable --now alphactld.socket
```

Log out completely and back in to apply the `alphactl` group to your desktop
session, then verify access with `alphactl status`.

## Build and install from source

Run these from the repository root. Build as your normal user; sudo may not
include Go in its PATH. Installation and adding group membership need root;
subsequent CLI and widget commands do not. Rebuild before installing updated
sources.

```sh
make build
sudo make install
sudo systemd-sysusers /usr/lib/sysusers.d/alphactl.conf
sudo usermod -aG alphactl "$USER"
sudo systemctl daemon-reload
sudo systemctl enable --now alphactld.socket
```

Log out completely and back in to apply the group to the desktop session.
The first client connection starts `alphactld.service`. Nothing changes on
hardware merely by starting the service. If sysfs is missing, inspect
`ls /sys/devices/platform/alienware-wmi` and try `sudo modprobe alienware-wmi`.
Do not force driver quirks for unrelated models.

Verify access after logging back in:

```sh
alphactl status
```

See [CLI usage](README.md#cli-usage) for LED and HDMI commands.

## Omarchy plugin

The Omarchy shell widget is maintained in [omarchy-alphactl](https://github.com/srmr-net/omarchy-alphactl)
and targets Omarchy's Quickshell-based shell with `qs.Ui`. Install and enable it
after setting up `alphactl` and logging back in for `alphactl` group membership:

```sh
omarchy plugin add https://github.com/srmr-net/omarchy-alphactl.git --enable
```

To update later:

```sh
omarchy plugin update io.github.srmr-net.alphactl
```

If an update is not visible immediately, run `omarchy restart shell`.

## HDMI keybindings

Check `omarchy menu keybindings --print` before copying the examples in
`integrations/omarchy/bindings.lua` into `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + CTRL + H", "Alpha HDMI passthrough", "alphactl hdmi toggle")
o.bind("SUPER + CTRL + A", "Alpha HDMI GPU", "alphactl hdmi gpu")
```

Use `o.rebind` if a chosen key already exists. Validate with `hyprctl reload`
and `hyprctl configerrors`. No desktop settings are changed by `make install`.

Personally, I just rebind "Toggle laptop display on/off" to HDMI Passthrough:

```lua
hl.unbind("SUPER + CTRL + Delete")
o.bind("SUPER + CTRL + Delete", "Toggle HDMI Passthrough", "alphactl hdmi toggle")
```


## Troubleshooting

If `sudo make install` reports missing binaries, run `make build` as your normal
user first. Rebuild before installing updated sources. If Git metadata prevents
a build, use `GOFLAGS=-buildvcs=false make build`.

For socket permission errors, check `id` and
`ls -l /run/alphactl/control.sock`. The socket should be owned by `root:alphactl`
with mode `0660`. After adding group membership, fully log out and back in to
update the desktop session. `newgrp alphactl` allows a temporary CLI test in a
new subshell but does not update the running desktop shell.

Inspect failures with `systemctl status alphactld.socket alphactld.service`,
`journalctl -u alphactld.service`, and `id`. To disable the daemon, stop both
units: `sudo systemctl disable --now alphactld.socket` followed by
`sudo systemctl stop alphactld.service`.

