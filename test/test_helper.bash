bats_require_minimum_version 1.5.0

REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

# An isolated home for bt-reaper: its config and runtime state under the test's
# own directory, and mocks for everything it talks to (test/mocks/)
setup_mocks() {
    export HOME="$BATS_TEST_TMPDIR/home"
    export XDG_CONFIG_HOME="$HOME/.config"
    export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/run"
    mkdir -p "$XDG_CONFIG_HOME" "$XDG_RUNTIME_DIR"

    export MOCK_LOG="$BATS_TEST_TMPDIR/mock.log"
    export MOCK_BT_DIR="$BATS_TEST_TMPDIR/bt"
    export MOCK_SD_DIR="$BATS_TEST_TMPDIR/systemd"
    mkdir -p "$MOCK_BT_DIR" "$MOCK_SD_DIR"
    : >"$MOCK_LOG"

    export MOCK_BIN_DIR="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$MOCK_BIN_DIR"
    cp "$BATS_TEST_DIRNAME"/mocks/* "$MOCK_BIN_DIR/"
    # The mocks first, then the bt-reaper under test, so tests run it by name
    export PATH="$MOCK_BIN_DIR:$REPO_ROOT:$PATH"

    # shellcheck disable=SC2034 # used by the .bats files
    STATE="$XDG_RUNTIME_DIR/bt-reaper/since"
    # shellcheck disable=SC2034
    WARNED="$XDG_RUNTIME_DIR/bt-reaper/warned"
    # shellcheck disable=SC2034
    CONF="$XDG_CONFIG_HOME/bt-reaper/config"
}

## Bluetooth's state, as the mock reports it
#  USAGE: bt_on [connected devices]   bt_off
bt_on() {
    touch "$MOCK_BT_DIR/powered"
    echo "${1:-0}" >"$MOCK_BT_DIR/connected"
}
bt_off() { rm -f "$MOCK_BT_DIR/powered"; }

## A countdown that started <seconds> ago
countdown_started() {
    mkdir -p "${STATE%/*}"
    echo $(($(date +%s) - $1)) >"$STATE"
}

## The unit is installed (and, with "active", running)
unit_installed() {
    touch "$MOCK_SD_DIR/unit"
    [[ "${1:-}" == active ]] && touch "$MOCK_SD_DIR/active" "$MOCK_SD_DIR/enabled"
    return 0
}

# Assert a substring appears in the mock log
assert_log() {
    if ! grep -qF -- "$1" "$MOCK_LOG"; then
        echo "ERROR: expected log entry not found: $1" >&3
        echo "--- Mock Log Contents ---" >&3
        cat "$MOCK_LOG" >&3
        return 1
    fi
}

# Assert a substring does NOT appear
assert_not_log() {
    if grep -qF -- "$1" "$MOCK_LOG"; then
        echo "ERROR: unexpected log entry found: $1" >&3
        echo "--- Mock Log Contents ---" >&3
        cat "$MOCK_LOG" >&3
        return 1
    fi
}

# How many log lines contain a substring
log_count() { grep -cF -- "$1" "$MOCK_LOG" || true; }
