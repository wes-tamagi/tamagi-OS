#!/usr/bin/bash
# Orchestrates the Tamagi build inside the container (called by the Containerfile).
set -euo pipefail

for script in /ctx/build_files/[0-9][0-9]-*.sh; do
    echo "::group::$(basename "$script")"
    bash -euo pipefail "$script"
    echo "::endgroup::"
done
