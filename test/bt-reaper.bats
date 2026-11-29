#!/usr/bin/env bats
# bt-reaper against mocked bluetoothctl, systemctl and notify-send (test/mocks/).
# The watcher's checks run with `bt-reaper run --once`; a countdown "started N
# seconds ago" is set up by writing its start into the state file.

load test_helper

setup() {
    setup_mocks
}

# --- commands ---------------------------------------------------------------

@test "help: prints usage; an unknown command prints it to stderr and fails" {
    run bt-reaper help
    [ "$status" -eq 0 ]
    [[ "$output" == "Usage: bt-reaper"* ]]

    run --separate-stderr bt-reaper frobnicate
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" == "Usage: bt-reaper"* ]]
}

@test "version: a checkout reads VERSION" {
    run bt-reaper version
    [ "$status" -eq 0 ]
    [ "$output" = "bt-reaper $(tr -d '[:space:]' <"$REPO_ROOT/VERSION")" ]
}

# --- settings ---------------------------------------------------------------

@test "config: defaults with no config file" {
    run bt-reaper config
    [ "$status" -eq 0 ]
    [ "$output" = $'timeout=30\nmode=idle\ninterval=30\nnotify=yes' ]
}

@test "set timeout: minutes, with m or h, and keeps the other settings" {
    bt-reaper set mode always
    run bt-reaper set timeout 1h
    [ "$output" = "timeout = 60" ]
    run bt-reaper set timeout 45m
    [ "$output" = "timeout = 45" ]
    run bt-reaper config
    [ "$output" = $'timeout=45\nmode=always\ninterval=30\nnotify=yes' ]
    # Written whole, with no temporary file left behind
    [ "$(find "${CONF%/*}" -type f | wc -l)" -eq 1 ]
}

@test "set: refuses bad values and leaves the config alone" {
    bt-reaper set timeout 60
    for bad in "timeout 0" "timeout 08" "timeout 1441" "timeout 25h" "timeout abc" \
        "timeout -5" "timeout 1.5" "mode sometimes" "notify maybe" "interval 4" "interval 3601"; do
        # shellcheck disable=SC2086 # split into key and value on purpose
        run bt-reaper set $bad
        [ "$status" -eq 1 ]
        [[ "$output" == *"invalid value for"* ]]
    done
    run bt-reaper set colour blue
    [ "$status" -eq 1 ]
    [[ "$output" == *"unknown setting 'colour'"* ]]
    run bt-reaper set timeout
    [ "$status" -eq 1 ]
    [[ "$output" == *"usage:"* ]]
    run bt-reaper config
    [ "$output" = $'timeout=60\nmode=idle\ninterval=30\nnotify=yes' ]
}

@test "config: a hand-edited bad value or unknown key falls back to the default, and says so" {
    mkdir -p "${CONF%/*}"
    printf '# mine\nTIMEOUT = 45\nMODE=sometimes\nCOLOUR=blue\nNOTIFY=no' >"$CONF" # no final newline
    run --separate-stderr bt-reaper config
    [ "$status" -eq 0 ]
    [ "$output" = $'timeout=45\nmode=idle\ninterval=30\nnotify=no' ]
    [[ "$stderr" == *"bad MODE 'sometimes'"* ]]
    [[ "$stderr" == *"unknown key 'COLOUR'"* ]]
}

# --- the watcher --------------------------------------------------------------

@test "run: Bluetooth off means no countdown, and nothing is powered off" {
    bt_off
    countdown_started 100
    run bt-reaper run --once
    [ "$status" -eq 0 ]
    [ ! -e "$STATE" ]
    assert_not_log "bluetoothctl power off"
}

@test "run: no controller at all is the same as off" {
    touch "$MOCK_BT_DIR/no-controller"
    run bt-reaper run --once
    [ "$status" -eq 0 ]
    [ ! -e "$STATE" ]
}

@test "run: idle and nothing connected starts the countdown" {
    bt_on 0
    before=$(date +%s)
    run bt-reaper run --once
    [ "$status" -eq 0 ]
    since=$(cat "$STATE")
    [ "$since" -ge "$before" ] && [ "$since" -le "$(date +%s)" ]
    assert_not_log "bluetoothctl power off"
}

@test "run: idle, a connection cancels the countdown, which starts over after it disconnects" {
    bt-reaper set timeout 30
    bt_on 0
    countdown_started 1700 # 100s left
    bt_on 1
    run bt-reaper run --once
    [ ! -e "$STATE" ]
    assert_not_log "bluetoothctl power off"

    bt_on 0
    bt-reaper run --once
    left=$(($(cat "$STATE") + 1800 - $(date +%s)))
    [ "$left" -ge 1795 ] # the full 30 minutes again, not the 100s that were left
}

@test "run: powers off when the countdown runs out, and says so" {
    bt_on 0
    countdown_started 1801
    run --separate-stderr bt-reaper run --once
    [ "$status" -eq 0 ]
    assert_log "bluetoothctl power off"
    [ ! -f "$MOCK_BT_DIR/powered" ]
    [ ! -e "$STATE" ]
    [[ "$stderr" == *"powered off: No devices connected for 30 min."* ]]
    assert_log "notify-send -a bt-reaper -i bluetooth Bluetooth turned off No devices connected for 30 min."
}

@test "run: always mode powers off even with devices connected" {
    bt-reaper set mode always
    bt-reaper set timeout 60
    bt_on 2
    countdown_started 3590 # 10s left: room for a slow check
    bt-reaper run --once
    assert_not_log "bluetoothctl power off"
    countdown_started 3601
    bt-reaper run --once
    assert_log "bluetoothctl power off"
    assert_log "Bluetooth turned off On for 60 min."
}

@test "run: a failed power off keeps the countdown, to retry at the next check" {
    bt_on 0
    touch "$MOCK_BT_DIR/power-off-fails"
    countdown_started 1801
    run --separate-stderr bt-reaper run --once
    [ "$status" -eq 0 ]
    [ -e "$STATE" ]
    [[ "$stderr" == *"failed to power off Bluetooth, will retry"* ]]
    assert_not_log "Bluetooth turned off"
}

@test "run: warns once in the last minute, and again after a reset" {
    bt_on 0
    countdown_started 1750 # 50s left
    bt-reaper run --once
    bt-reaper run --once
    [ "$(log_count "Bluetooth turning off soon")" -eq 1 ]

    run bt-reaper reset
    [ "$output" = "Countdown restarted: 30 min." ]
    bt-reaper run --once
    [ "$(log_count "Bluetooth turning off soon")" -eq 1 ] # 30 minutes left: no warning yet
    countdown_started 1745 # not 1750: that could be the first countdown's start, to the second
    bt-reaper run --once
    [ "$(log_count "Bluetooth turning off soon")" -eq 2 ]
}

@test "run: notify no sends nothing" {
    bt-reaper set notify no
    bt_on 0
    countdown_started 1750
    bt-reaper run --once
    countdown_started 1801
    bt-reaper run --once
    assert_log "bluetoothctl power off"
    assert_not_log "notify-send"
}

@test "run: a shorter timeout applies to the running countdown" {
    bt_on 0
    countdown_started 700 # fine at 30 minutes
    bt-reaper run --once
    assert_not_log "bluetoothctl power off"
    bt-reaper set timeout 10
    bt-reaper run --once
    assert_log "bluetoothctl power off"
}

@test "run: refuses an unknown flag" {
    run bt-reaper run --twice
    [ "$status" -eq 1 ]
    [[ "$output" == *"usage: bt-reaper run [--once]"* ]]
}

# --- status -----------------------------------------------------------------

@test "status: the service isn't running" {
    bt_on 0
    run bt-reaper status
    [ "$status" -eq 0 ]
    [[ "${lines[0]}" == "service    inactive (not installed)" ]]
    [[ "${lines[2]}" == "off in     - (service not running)" ]]
}

@test "status: a connected device holds it off" {
    unit_installed active
    bt_on 1
    run bt-reaper status
    [[ "${lines[0]}" == "service    active (enabled)" ]]
    [[ "${lines[1]}" == "bluetooth  on, 1 device(s) connected" ]]
    [[ "${lines[2]}" == "off in     - (device connected; 30 min after it disconnects)" ]]
}

@test "status: time left on the countdown" {
    unit_installed active
    bt_on 0
    countdown_started 600
    run bt-reaper status
    [[ "${lines[2]}" =~ ^off\ in\ +([0-9]+)m\ ([0-9]{2})s$ ]]
    left=$((BASH_REMATCH[1] * 60 + 10#${BASH_REMATCH[2]}))
    [ "$left" -le 1200 ] && [ "$left" -ge 1190 ] # 20 minutes, less however long the check took
}

@test "status: Bluetooth off" {
    unit_installed active
    bt_off
    run bt-reaper status
    [[ "${lines[2]}" == "off in     - (Bluetooth is off)" ]]
}

# --- enable / disable ---------------------------------------------------------

@test "enable: refuses when the unit isn't installed" {
    run bt-reaper enable
    [ "$status" -eq 1 ]
    [[ "$output" == *"bt-reaper.service not found"* ]]
    assert_not_log "systemctl --user enable"
}

@test "enable and disable: start and stop the user service, and enable writes a config" {
    unit_installed
    run bt-reaper enable
    [ "$status" -eq 0 ]
    assert_log "systemctl --user enable --now bt-reaper.service"
    [ -f "$CONF" ]
    run bt-reaper disable
    [ "$status" -eq 0 ]
    assert_log "systemctl --user disable --now bt-reaper.service"
}
