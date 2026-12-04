#!/usr/bin/bash
# Runs when the health check fails, before the computer reboots.
# tamagi-layer layers live in /var, outside the image: an image rollback
# would not remove them. So they are disabled here; if a layer was to blame,
# the next boot already passes, without needing an image rollback.
EXT=/var/lib/extensions
OFF=/var/lib/tamagi/layers-off
compgen -G "$EXT/*.raw" >/dev/null || exit 0
mkdir -p "$OFF"
mv "$EXT"/*.raw "$OFF"/
echo "tamagi: layers disabled after a failed boot (re-enable: tamagi-layer on)"
exit 0
