#!/usr/bin/bash
# WANTED check: does not trigger a rollback, only recorded in the journal.
failed=$(systemctl --failed --no-legend --plain | awk '{print $1}' | tr '\n' ' ')
[[ -z $failed ]] && { echo "ok: no service failed"; exit 0; }
echo "services that failed this boot: $failed"
exit 1
