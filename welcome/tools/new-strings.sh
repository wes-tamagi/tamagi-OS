#!/usr/bin/bash
# Lists the English strings of tamagi-welcome that have no translation yet:
# every string the interface looks up, minus the keys already in
# system_files/usr/share/tamagi/i18n/pt.tsv, catalog.tsv and flatpaks.list.
#   tools/new-strings.sh           the strings still missing in pt.tsv
#   tools/new-strings.sh --all     every string (NEW_STRINGS.txt, which
#                                  tests/i18n-strings.py checks in pt/es/fr)
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
share=${SHARE:-$here/../system_files/usr/share/tamagi}
strings() {
    # tr("…") in the Rust state machines and the QML windows.
    grep -ohP '\btr\(&?"\K([^"\\]|\\.)*(?=")' "$here"/src/installer.rs "$here"/src/firstrun.rs "$here"/qml/*.qml
    grep -ohP '\bbackend\.t\("\K([^"\\]|\\.)*(?=")' "$here"/qml/*.qml
    # The page names of both windows and the user name checks.
    sed -n '/fn label(self)/,/^    }/p' "$here"/src/installer.rs | grep -oP '=> "\K[^"]*'
    grep -oP 'Err\("\K[^"]*' "$here"/src/setup.rs
    # Badge labels and explanations (method.rs), page names (flow.rs), step
    # titles and browser methods (plan.rs), the tips of the last page (QML).
    sed -n '/pub fn label/,/^    }/p; /pub fn explanation/,/^    }/p; /pub fn short/,/^    }/p' "$here"/src/method.rs "$here"/src/flow.rs | grep -oP '=> "\K[^"]*'
    grep -oP 'title: "\K[^"]*' "$here"/src/plan.rs
    sed -n '/^pub const BROWSER_METHODS/,/^];/p' "$here"/src/plan.rs | grep -oP '", "\K[^"]*'
    sed -n '/model: \[$/,/\]$/p' "$here"/qml/Welcome.qml | grep -oP '^\s*"\K[^"]*(?=",?$)'
}
if [[ ${1:-} == --all ]]; then
    strings | sort -u
else
    strings | sort -u | grep -vxFf <(cut -f1 "$share/i18n/pt.tsv") || true
fi
