# Contributing to bt-reaper

## Development setup

```sh
git clone https://github.com/joshua-hvmn/bt-reaper.git
cd bt-reaper
make lint
make test-unit
make installcheck
```

You need `shellcheck`, `shfmt` and `bats`. Nothing needs Bluetooth hardware: the tests mock
`bluetoothctl`, `systemctl` and `notify-send` (`test/mocks/`).

## Code style

- POSIX sh: no bashisms in `bt-reaper` (`shellcheck -s sh` must be clean, and CI runs the tests
  under dash and bash)
- 4-space indent (`shfmt -i 4`)
- Prefer small, single-purpose functions
- Keep all of the watcher's state in `$XDG_RUNTIME_DIR/bt-reaper`, so `bt-reaper run --once`
  behaves like one check of the running service

## Tests

- `test/bt-reaper.bats` runs the real script with mocked commands; a check is `bt-reaper run --once`.
- The mocks fail on any call they don't know, so bt-reaper can't come to depend on behaviour
  nothing tested. Add a call to a mock only the way the real command answers it.
- `test/packaging.bats` checks the PKGBUILD template and `packaging/render`.

## Workflow

GitHub flow, with [git-workflow](https://github.com/joshua-hvmn/git-workflow) if you use it:

```sh
git b start topic my-change   # from main
git c describe the change
git b finish                  # pushes it and opens a pull request into main
```

Releases are tags on main. Bump `VERSION` and add a `## vX.Y.Z` section to `CHANGELOG.md` in a
pull request first; then `git b pre` tags a prerelease, and `git b release` tags the commit it
tested.

## Pull requests

1. Keep the change focused.
2. Update or add tests for any behavioural change.
3. Run `make check installcheck`.
