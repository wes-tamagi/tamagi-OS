#!/usr/bin/bash
# Packages always at the newest version (decision of 2026-11-24).
#
# 1. Everything that came in the base is upgraded to the latest stable Fedora
#    version (updates repository): the base image may be a few days old, the build is not.
#    The kernel is left out: it is swapped right after for the chosen flavor's
#    kernel (12-kernel.sh), and a bootc image has only one kernel.
# 2. bootc comes from Fedora's updates-testing, which is where new versions
#    land first (fixes to the composefs backend and systemd-boot, which
#    Tamagi uses). Only it: the rest stays on stable. The build checks that the
#    installed version is the newest Fedora offers.
set -euo pipefail

dnf5 -y upgrade --refresh --exclude='kernel*'

# When dnf5 updates selinux-policy-targeted in a container build, the RPM
# overwrites file_contexts.subs_dist with the traditional variant (/var/home -> /home
# instead of /home -> /var/home), making restorecon/tmpfiles label /var/home
# as default_t. Restore the fedora-bootc / rpm-ostree aliases.
subs=/etc/selinux/targeted/contexts/files/file_contexts.subs_dist
if [[ -f $subs ]]; then
    sed -i 's|^/var/home[[:space:]]\+/home$|# /var/home /home|' "$subs"
    while IFS= read -r alias_line; do
        grep -qxF "$alias_line" "$subs" || echo "$alias_line" >> "$subs"
    done <<'SUBS'
/home /var/home
/usr/etc/systemd/system /usr/lib/systemd/system
/usr/etc/systemd/user /usr/lib/systemd/user
/usr/etc/extensions/* /
/usr/lib/opt /opt
/var/lib/selinux /etc/selinux
SUBS
fi

dnf5 -y upgrade --enablerepo=updates-testing bootc
have=$(rpm -q --qf '%{VERSION}-%{RELEASE}' bootc)
newest=$(dnf5 -q repoquery --enablerepo=updates-testing --latest-limit 1 --qf '%{VERSION}-%{RELEASE}' bootc | tail -1)
[[ -n $newest && $have == "$newest" ]] || { echo "bootc $have installed, but Fedora offers $newest" >&2; exit 1; }
echo "bootc $have (the newest from Fedora)"
