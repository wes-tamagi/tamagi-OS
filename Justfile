# Tamagi — image development tasks (Tamagi-DxAI and SKL, the school edition). `just` lists everything.

image := env("TAMAGI_IMAGE", "localhost/tamagi")
skl_image := env("TAMAGI_SKL_IMAGE", "localhost/skl")
tag := env("TAMAGI_TAG", "latest")
fedora := env("FEDORA_VERSION", "45")
kernel := env("KERNEL_FLAVOR", "main")
target := env("TAMAGI_TARGET_IMGREF", "ghcr.io/wes-tamagi/tamagi:latest")
skl_target := env("TAMAGI_SKL_TARGET_IMGREF", "ghcr.io/wes-tamagi/skl:latest")
nvidia_image := env("TAMAGI_NVIDIA_IMAGE", "localhost/tamagi-nvidia")
# Private half of the Tamagi kernel module signing key (never in the repository).
# When the file exists, builds sign v4l2loopback and NVIDIA with it.
mok_key := env("TAMAGI_MOK_KEY", env("HOME", "") + "/.local/share/tamagi-signing/tamagi-mok.priv")
mok_secret := if path_exists(mok_key) == "true" { "--secret id=tamagi_mok_key,src=" + mok_key } else { "" }
iso := "output/imagens_iso/tamagi_nova.iso"
bib := "quay.io/centos-bootc/bootc-image-builder:latest"

_default:
    @just --list

# Build the Tamagi-DxAI OCI image (regular edition: AI, containers, VM, native Steam + gaming)
build *ARGS:
    podman build --pull=newer \
        --build-arg FEDORA_VERSION={{ fedora }} \
        --build-arg TAMAGI_EDITION=dxai \
        --build-arg IMAGE_NAME=tamagi-dxai \
        --build-arg IMAGE_REF={{ image }} \
        --build-arg KERNEL_FLAVOR={{ kernel }} \
        --build-arg TAMAGI_DEFAULT_LANG={{ env("TAMAGI_DEFAULT_LANG", "en") }} \
        {{ mok_secret }} -t {{ image }}:{{ tag }}-layers {{ ARGS }} .
    if [ "${TAMAGI_RECHUNK:-1}" = 1 ]; then bash rechunk.sh {{ image }}:{{ tag }}-layers {{ image }}:{{ tag }}; else podman tag {{ image }}:{{ tag }}-layers {{ image }}:{{ tag }}; fi

# Build the SKL OCI image (school + skills: locked panel, managed Chromium, admin SSH)
build-skl *ARGS:
    podman build --pull=newer \
        --build-arg FEDORA_VERSION={{ fedora }} \
        --build-arg TAMAGI_EDITION=skl \
        --build-arg IMAGE_NAME=skl \
        --build-arg IMAGE_REF={{ skl_image }} \
        --build-arg KERNEL_FLAVOR={{ kernel }} \
        --build-arg TAMAGI_DEFAULT_LANG={{ env("TAMAGI_DEFAULT_LANG", "en") }} \
        {{ mok_secret }} -t {{ skl_image }}:{{ tag }}-layers {{ ARGS }} .
    if [ "${TAMAGI_RECHUNK:-1}" = 1 ]; then bash rechunk.sh {{ skl_image }}:{{ tag }}-layers {{ skl_image }}:{{ tag }} "$(pwd)/output/rechunk-skl"; else podman tag {{ skl_image }}:{{ tag }}-layers {{ skl_image }}:{{ tag }}; fi

# Build Tamagi-DxAI NVIDIA (driver open modules + CUDA, signed with the Tamagi MOK when the key exists)
build-nvidia *ARGS:
    podman build --pull=newer \
        --build-arg FEDORA_VERSION={{ fedora }} \
        --build-arg TAMAGI_EDITION=dxai \
        --build-arg TAMAGI_VARIANT=nvidia \
        --build-arg IMAGE_NAME=tamagi-nvidia \
        --build-arg IMAGE_REF={{ nvidia_image }} \
        --build-arg KERNEL_FLAVOR={{ kernel }} \
        --build-arg TAMAGI_DEFAULT_LANG={{ env("TAMAGI_DEFAULT_LANG", "en") }} \
        {{ mok_secret }} -t {{ nvidia_image }}:{{ tag }}-layers {{ ARGS }} .
    if [ "${TAMAGI_RECHUNK:-1}" = 1 ]; then bash rechunk.sh {{ nvidia_image }}:{{ tag }}-layers {{ nvidia_image }}:{{ tag }} "$(pwd)/output/rechunk-nvidia"; else podman tag {{ nvidia_image }}:{{ tag }}-layers {{ nvidia_image }}:{{ tag }}; fi

# Tamagi-DxAI NVIDIA image tests (the DxAI checks plus the driver, signature and kernel arguments)
test-nvidia:
    podman run --rm -v ./tests:/tests:ro,Z {{ nvidia_image }}:{{ tag }} bash /tests/image.sh

# Build both editions (Tamagi-DxAI + SKL)
build-all: build build-skl

# Tamagi-DxAI image tests
test:
    podman run --rm -v ./tests:/tests:ro,Z {{ image }}:{{ tag }} bash /tests/image.sh

# SKL image tests
test-skl:
    podman run --rm -v ./tests:/tests:ro,Z {{ skl_image }}:{{ tag }} bash /tests/image.sh

# End-to-end test of the local agent
test-agent:
    mkdir -p .cache/models
    podman run --rm -v ./tests:/tests:ro,Z -v ./.cache/models:/models:Z \
        {{ image }}:{{ tag }} bash /tests/agent.sh

# Start a Plasma session (KWin virtual backend), check the components and save output/desktop.png
test-desktop:
    mkdir -p output
    podman run --rm --cap-add SYS_NICE -v ./tests:/tests:ro,Z -v ./output:/out:Z {{ image }}:{{ tag }} bash /tests/desktop.sh

# Boot the built image as a throwaway VM and open a shell in it (bcvk; nothing is installed or kept)
vm *ARGS:
    bcvk ephemeral run-ssh {{ ARGS }} {{ image }}:{{ tag }}

# Walk through the installer headlessly (dark and light theme)
test-installer-ui:
    bash welcome/tools/test-installer-ui.sh {{ image }}:{{ tag }}

# First-login window (tamagi-welcome), every page in dark + light (output/firstrun-shots)
test-firstrun-ui:
    bash welcome/tools/test-installer-ui.sh {{ image }}:{{ tag }} firstrun

# Test the browser box locally
test-browser:
    bash tests/browser.sh

# Open a shell inside the DxAI image
shell:
    podman run --rm -it {{ image }}:{{ tag }} bash

# ── Development container (Podman on the host, Cargo inside the image) ──
# Same tools as the Containerfile's rustdesk/tamagitools stages, plus ShellCheck
# and the wallpaper generators. The Cargo cache and target/ live in persistent
# volumes; the repository never gains build artifacts.
dev_image := env("TAMAGI_DEV_IMAGE", "localhost/tamagi-dev")

# Build the development container (Rust, ShellCheck, art generators)
dev-build:
    podman build --pull=newer -t {{ dev_image }} -f dev/Containerfile dev/

# Development shell: repository at /src, persistent Cargo cache
dev *ARGS:
    podman run --rm -it -v .:/src:Z -v tamagi-dev-cargo:/cargo:Z -v tamagi-dev-target:/target:Z \
        -w /src {{ dev_image }} {{ ARGS }}

# Rust unit tests (rust/ + welcome/) with the same toolchain as just build
dev-test:
    podman run --rm -v .:/src:Z -v tamagi-dev-cargo:/cargo:Z -v tamagi-dev-target:/target:Z \
        -w /src/rust {{ dev_image }} cargo test --release --locked
    podman run --rm -v .:/src:Z -v tamagi-dev-cargo:/cargo:Z -v tamagi-dev-target:/target:Z \
        -w /src/welcome {{ dev_image }} cargo test --release --locked
    podman run --rm -v .:/src:Z -v tamagi-dev-cargo:/cargo:Z -v tamagi-dev-target:/target:Z \
        -w /src/tamagi-status {{ dev_image }} cargo test --release --locked

# Regenerate the illustrated wallpapers (crests); no names means all, with names only those
dev-wallpapers *ARGS:
    podman run --rm -v .:/src:Z -w /src {{ dev_image }} python3 tools/art-wallpapers.py crests {{ ARGS }}

# Lint the repository's scripts and i18n strings
lint:
    podman run --rm -v .:/src:ro,Z -w /src quay.io/fedora/fedora:{{ fedora }} bash -c '\
        dnf -y -q install --setopt=install_weak_deps=False ShellCheck python3 >/dev/null && \
        shellcheck -x -S warning build_files/*.sh tests/*.sh live/*.sh welcome/tools/test-installer-ui.sh welcome/tools/screenshots.sh welcome/tools/new-strings.sh welcome/tools/stubs/setup/backend welcome/tools/stubs/setup/detect \
            system_files/etc/profile.d/tamagi.sh system_files/usr/share/bash-completion/completions/tamagi \
            $(grep -lE "^#!/usr/bin/(env )?bash" system_files/usr/bin/* system_files/usr/libexec/tamagi/* live/files/usr/libexec/*) \
        && python3 -c "import ast, sys; [ast.parse(open(p).read()) for p in sys.argv[1:]]" \
            system_files/usr/libexec/tamagi/agent-local system_files/usr/libexec/tamagi/ai-heal system_files/usr/libexec/tamagi/ai-profile system_files/usr/libexec/tamagi/tamagi-dns \
            system_files/usr/libexec/tamagi/tamagi-snap system_files/usr/libexec/tamagi/tamagi-capture system_files/usr/libexec/tamagi/tamagi-rewind \
            system_files/usr/libexec/tamagi/tamagi-workspace \
            system_files/usr/libexec/tamagi/egress-guard system_files/usr/libexec/tamagi/sandbox system_files/usr/libexec/tamagi/hdr-displays \
            system_files/usr/libexec/tamagi/mcp-tamagi-os \
            system_files/usr/libexec/tamagi/tamagi_i18n.py system_files/usr/libexec/tamagi/gum-multi \
            system_files/usr/libexec/tamagi/update-changes system_files/usr/libexec/tamagi/krunner-tamagi \
        && ! grep -rnE "tamagi (agents|devbox|db) " system_files/usr/bin/ system_files/usr/libexec/tamagi/ \
        && ! grep -nE "^command = .*[^/[:alnum:]_-]tamagi-(try|devbox|db|doctor|update|perf|boot-report|snap|setup)([^[:alnum:]_-]|$)" system_files/usr/share/tamagi/actions.toml \
        && python3 tests/i18n-strings.py system_files --check \
        && echo "lint ok"'

# ── Installer: multi-edition live ISO (Tamagi-DxAI + SKL) ──

build-live *ARGS:
    podman build --build-arg IMAGE={{ image }}:{{ tag }} \
        --build-arg TARGET_IMGREF={{ target }} \
        --build-arg SKL_TARGET_IMGREF={{ skl_target }} \
        -t {{ image }}-live:{{ tag }} {{ ARGS }} -f live/Containerfile .

# Generate output/imagens_iso/tamagi_nova.iso with Tamagi-DxAI and SKL deduplicated into tamagi-oci/
build-iso: build-live
    mkdir -p output/imagens_iso
    bash live/build-iso.sh {{ image }}:{{ tag }} {{ image }}-live:{{ tag }} {{ iso }} {{ skl_image }}:{{ tag }}

# Install the ISO in a VM (DxAI by default; pass --skl to test SKL)
test-iso *ARGS:
    bash tests/iso.sh {{ iso }} {{ ARGS }}

test-iso-skl:
    bash tests/iso.sh {{ iso }} --skl

test-preserve-home:
    bash tests/iso.sh {{ iso }} --preserve-home

test-upgrade:
    bash tests/iso.sh {{ iso }} --upgrade

run-iso:
    bash tests/iso.sh {{ iso }} --interactive

run-vm:
    bash tests/iso.sh {{ iso }} --boot-disk

_to-root:
    podman save {{ image }}:{{ tag }} | sudo podman load

build-qcow2: _to-root
    mkdir -p output
    sudo podman run --rm -it --privileged --pull=newer \
        --security-opt label=type:unconfined_t \
        -v ./disk_config/disk.toml:/config.toml:ro \
        -v ./output:/output \
        -v /var/lib/containers/storage:/var/lib/containers/storage \
        {{ bib }} --type qcow2 --rootfs btrfs --use-librepo=True {{ image }}:{{ tag }}
    sudo chown -R "$(id -u):$(id -g)" output

clean:
    rm -rf output .cache
