#!/usr/bin/bash
# Tamagi's REQUIRED health check (boot-check). Runs every boot; if it fails
# on a new image, the computer reboots and, on the second consecutive failure,
# rolls back to the previous image by itself (bootc rollback). That is why only what, broken,
# makes the system unusable goes here: nothing that depends on network or optional hardware.
set -u

fail() { echo "FAILED: $*"; exit 1; }

# To test the mechanism: tamagi.failboot on the kernel command line simulates a bad image.
grep -qw tamagi.failboot /proc/cmdline && fail "simulated boot failure (tamagi.failboot on the kernel command line)"

wait_active() { # wait_active <unit> <seconds>: waits for the unit to come up; fails if it fails or does not come up
    local unit=$1 limit=$2 state i
    for (( i = 0; i < limit; i++ )); do
        state=$(systemctl is-active "$unit" 2>/dev/null)
        [[ $state == active ]] && return 0
        [[ $state == failed ]] && return 1
        sleep 1
    done
    return 1
}

touch /var/lib/.tamagi-healthcheck 2>/dev/null && rm -f /var/lib/.tamagi-healthcheck || fail "/var does not accept writes"
wait_active dbus.service 30 || fail "the system bus (dbus) did not come up"
wait_active systemd-logind.service 30 || fail "the session manager (logind) did not come up"
wait_active NetworkManager.service 60 || fail "NetworkManager did not come up"
if [[ $(systemctl get-default) == graphical.target ]]; then
    wait_active display-manager.service 120 || fail "the login screen (cosmic-greeter) did not come up"
fi
echo "ok: Tamagi essentials are up"
