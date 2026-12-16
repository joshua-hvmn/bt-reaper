# bt-reaper

Reaps idle (or just forgotten) Bluetooth: powers it off automatically after a timeout.

**bt-reaper** is a small POSIX sh script that runs as a systemd user service. It checks Bluetooth
every 30 seconds and turns it off with `bluetoothctl power off` once your timeout runs out. You
change the timeout and the other settings with `bt-reaper set`, and the change applies at the next
check without a restart.

## Features

- **Zero Compilation**: one POSIX sh script, tested under dash and bash
- **Two modes**:
  - `idle` (default): the countdown starts when Bluetooth is on and nothing is connected.
    A connection cancels it, and it starts over from the full timeout once the last device
    disconnects, so it never powers off headphones in the middle of a call.
  - `always`: the countdown starts when Bluetooth turns on, whatever is connected.
- **Live settings**: `bt-reaper set timeout 60` takes effect at the next check
- **Desktop notifications**: a warning about a minute before, with a way to keep it on
  (`bt-reaper reset`), and a notice when it turns off
- **No root**: it runs as your user, through the user manager (`systemctl --user`), and your
  desktop's Bluetooth toggle shows the change
- **XDG Compliant**: settings in `$XDG_CONFIG_HOME/bt-reaper/config`, the countdown in
  `$XDG_RUNTIME_DIR/bt-reaper`

## Requirements

- **systemd** (user services)
- **bluez-utils** (`bluetoothctl`), bluez 5.65 or later
- **Optional**: `libnotify` (`notify-send`) for the desktop notifications

## Installation

### AUR

Once it's published there: `paru -S bt-reaper` (or your AUR helper of choice). Then, as your user:

```sh
bt-reaper enable
```

### From a release

Download the latest release tarball, signature, and checksum file from the
[Releases page](https://github.com/joshua-hvmn/bt-reaper/releases).

**1. Download the artifacts** (Replace `v0.1.0` with the target version):

```sh
VERSION="v0.1.0"
base="https://github.com/joshua-hvmn/bt-reaper/releases/download/${VERSION}"
curl -sLO "$base/bt-reaper-${VERSION}.tar.gz"
curl -sLO "$base/bt-reaper-${VERSION}.tar.gz.sig"
curl -sLO "$base/bt-reaper-${VERSION}.tar.gz.sha256"
```

**2. Verify checksum and signature**:

```sh
sha256sum -c "bt-reaper-${VERSION}.tar.gz.sha256"

# Import the signing key (once), then verify the GPG signature
gpg --keyserver keyserver.ubuntu.com --recv-keys 4474376DA30B98D6FC34D217348CC5A7E89CC1CD
gpg --verify "bt-reaper-${VERSION}.tar.gz.sig" "bt-reaper-${VERSION}.tar.gz"
```

[Verifying a release](#verifying-a-release) explains the key.

**3. Extract, install and enable**:

```sh
tar -xzf "bt-reaper-${VERSION}.tar.gz"
cd "bt-reaper-${VERSION}"
sudo make install  # into /usr/local; or for just you: make install prefix="$HOME/.local"
bt-reaper enable   # as your user, not root
```

The tarball includes the unit tests: `make test-unit` runs them before you install.

### Verifying a release

Every release tarball is signed, and its build provenance is attested by GitHub. A stable
release's `PKGBUILD` is signed with the same key: `gpg --verify PKGBUILD.sig PKGBUILD`.

**Primary key**, the one to trust (confirm it somewhere other than this repository):

```
4474 376D A30B 98D6 FC34  D217 348C C5A7 E89C C1CD
```

Build provenance: `gh attestation verify bt-reaper-${VERSION}.tar.gz --repo joshua-hvmn/bt-reaper`.

**Signing subkey**, used only for this repository's releases:

```
2C37 6393 CE5E FF56 7752  C9C4 A03F 0800 C5A7 8B30
```

gpg's "using EDDSA key" line names the signing subkey. Its binding signature names this
repository, so a release signed by another project's subkey doesn't pass for this one's:

```sh
gpg --list-options show-notations --check-sigs 4474376DA30B98D6FC34D217348CC5A7E89CC1CD
# under the subkey, below its "sig!" (a good signature, checked):
#   Signature notation: signs-for@joshua-hvmn.github.io=https://github.com/joshua-hvmn/bt-reaper
```

**verifying with gh-release-key** (gh extension install joshua-hvmn/gh-release-key)

`gh release-key verify joshua-hvmn/bt-reaper bt-reaper-vX.Y.Z.tar.gz --master 4474376DA30B98D6FC34D217348CC5A7E89CC1CD`

## Usage

```sh
bt-reaper status           # the service, Bluetooth, time left, and the settings
bt-reaper set timeout 60   # minutes; 45m and 1h work too (1-1440)
bt-reaper set mode always  # or: idle
bt-reaper set notify no    # or: yes
bt-reaper set interval 30  # seconds between checks (5-3600)
bt-reaper reset            # restart the countdown, to keep Bluetooth on longer
bt-reaper disable          # turn auto-off off (and `bt-reaper enable` back on)
bt-reaper config           # print the settings
bt-reaper help
```

```console
$ bt-reaper status
service    active (enabled)
bluetooth  on, 0 device(s) connected
off in     17m 42s
timeout    30 min
mode       idle
interval   30s
notify     yes
```

### Settings

| Setting    | Values               | Default | What it does                                                        |
| ---------- | -------------------- | ------- | ------------------------------------------------------------------- |
| `timeout`  | 1-1440 (`45m`, `1h`) | `30`    | Minutes until Bluetooth is turned off                               |
| `mode`     | `idle`, `always`     | `idle`  | `idle` counts from the last disconnect; `always` from power-on      |
| `interval` | 5-3600               | `30`    | Seconds between checks; it can turn off up to this late             |
| `notify`   | `yes`, `no`          | `yes`   | A warning in the last minute (or interval), and a notice at the end |

They're kept in `~/.config/bt-reaper/config`, which you can also edit by hand:

```ini
TIMEOUT=30
MODE=idle
INTERVAL=30
NOTIFY=yes
```

A value that isn't valid is logged and the default is used in its place.

### Logs

```sh
journalctl --user -u bt-reaper
```

## Uninstallation

```sh
bt-reaper disable
sudo make uninstall         # with the same prefix you installed with
rm -rf ~/.config/bt-reaper  # your settings, if you want them gone too
```

## Development

bt-reaper uses GitHub flow, with [git-workflow](https://github.com/joshua-hvmn/git-workflow)
(see [`.gitworkflow`](.gitworkflow)). See [CONTRIBUTING.md](CONTRIBUTING.md).

```sh
make lint          # shellcheck and shfmt
make test-unit     # bats, with bluetoothctl, systemctl and notify-send mocked
make installcheck  # install into a temporary prefix, run it, uninstall
```

## License

[MIT](LICENSE)
