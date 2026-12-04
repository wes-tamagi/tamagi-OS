#!/usr/bin/bash
# Runs when the health check fails, before the computer reboots:
# 1. saves the report in /var/lib/tamagi/boot-failures (shared between images);
# 2. records the digest of the image that failed in /var/lib/tamagi/quarantine.list,
#    preventing the automatic update from reinstalling the same defective image.
DIR=${TAMAGI_BOOT_FAILURES:-/var/lib/tamagi/boot-failures}
QUARANTINE=${TAMAGI_QUARANTINE:-/var/lib/tamagi/quarantine.list}
mkdir -p "$DIR" "$(dirname "$QUARANTINE")"

STATUS=${TAMAGI_BOOTC_STATUS:-/run/tamagi/bootc-status.json}
digest=$(jq -r '.status.booted.image.imageDigest // empty' "$STATUS" 2>/dev/null || true)
# Only the new image that failed goes into quarantine (boot-check decides).
if [[ -n $digest && -z ${TAMAGI_BOOT_NO_QUARANTINE:-} ]]; then
    touch "$QUARANTINE"
    grep -qxF "$digest" "$QUARANTINE" 2>/dev/null || echo "$digest" >> "$QUARANTINE"
    chmod 644 "$QUARANTINE" 2>/dev/null || true
fi

report="$DIR/$(date +%Y%m%d-%H%M%S).txt"
{
    echo "Date: $(date '+%d/%m/%Y %H:%M')"
    echo "Failed image: $(jq -r '.status.booted.image | "\(.image.image) \(.imageDigest)"' "$STATUS" 2>/dev/null)"
    [[ -n $digest && -z ${TAMAGI_BOOT_NO_QUARANTINE:-} ]] && echo "Quarantined digest: $digest"
    echo "Version: $(jq -r '.status.booted.image | "\(.version) (\(.timestamp))"' "$STATUS" 2>/dev/null)"
    echo
    echo "== Health checks =="
    journalctl -b -u tamagi-boot-check.service --no-pager -o cat 2>/dev/null | grep -E 'FAILED|ERROR|failed|ok:' | cut -c1-300 | tail -n 20
    echo
    echo "== Failed services =="
    systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}'
    echo
    echo "== Boot errors (journal, priority err) =="
    journalctl -b -p err --no-pager -o short 2>/dev/null | grep -v "Failed to resolve group" | tail -n 30 | cut -c1-300
} > "$report" 2>&1
chgrp wheel "$report" 2>/dev/null; chmod 640 "$report"
# Keeps only the ten most recent.
ls -1t "$DIR"/*.txt 2>/dev/null | tail -n +11 | xargs -r rm -f --
exit 0
