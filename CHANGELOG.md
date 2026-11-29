# Changelog

## v0.1.0

First release.

### Added

- `bt-reaper`: powers off Bluetooth after a timeout, as a systemd user service (`bt-reaper.service`).
- Two modes: `idle` (counts from the last disconnect; a connection cancels the countdown) and
  `always` (counts from power-on).
- `bt-reaper set timeout|mode|interval|notify`, applied at the next check without a restart.
- `bt-reaper status`, `config`, `reset`, `enable`, `disable`, `run [--once]`, `version`.
- Desktop notifications (`notify-send`): a warning before power-off and a notice at it.
- A Makefile (`install`, `uninstall`, `installcheck`, `lint`, `test-unit`, `dist`), a bats
  suite with mocked `bluetoothctl` and `systemctl`, CI on Ubuntu, Debian and Arch, a signed
  release workflow, and an AUR `PKGBUILD` template.
