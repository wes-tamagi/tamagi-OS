# Tamagi — bootc images on Fedora bootc (quay.io/fedora/fedora-bootc) with KDE Plasma and the Fedora kernel.
# Two editions from the same source (ARG TAMAGI_EDITION):
#   dxai  Tamagi-DxAI — atomic workstation for AI agents, containers, VM and base gaming
#   skl   SKL         — school edition (school + skills) with locked panel, managed Chromium and admin SSH
#
#   just build              (Tamagi-DxAI)
#   just build-skl          (SKL)

ARG FEDORA_VERSION=45
ARG BASE_IMAGE=quay.io/fedora/fedora-bootc
ARG TAMAGI_EDITION=dxai
ARG KERNEL_FLAVOR=main
ARG TAMAGI_DEFAULT_LANG=en

# ── Stage 1: build llama.cpp (CPU + Vulkan) ──────────────────────────
FROM quay.io/fedora/fedora:${FEDORA_VERSION} AS llama
# v1.1.1 adds the Qwen4 models (qwen4 pre-tokenizer, ggml-org/llama.cpp#33626).
# The tag is pinned to its commit: a moved tag fails the build.
ARG LLAMA_CPP_REF=v1.1.1
ARG LLAMA_CPP_COMMIT=1579b02545274244eb159d204218d8dfab37baf0
RUN dnf -y install --setopt=install_weak_deps=False \
        git-core cmake ninja-build clang llvm lld \
        vulkan-headers vulkan-loader-devel spirv-headers-devel glslc \
        openssl-devel && dnf clean all
RUN git clone --filter=blob:none --branch "${LLAMA_CPP_REF}" \
        https://github.com/ggml-org/llama.cpp /src \
    && test "$(git -C /src rev-parse HEAD)" = "${LLAMA_CPP_COMMIT}"
WORKDIR /src
RUN cmake -B build -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_C_COMPILER=clang \
        -DCMAKE_CXX_COMPILER=clang++ \
        -DCMAKE_EXE_LINKER_FLAGS="-fuse-ld=lld" \
        -DCMAKE_SHARED_LINKER_FLAGS="-fuse-ld=lld" \
        -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=ON \
        -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_INSTALL_LIBDIR=lib64 \
        -DGGML_NATIVE=OFF \
        -DGGML_BACKEND_DL=ON \
        -DGGML_BACKEND_DIR=/usr/lib64/ggml \
        -DGGML_CPU_ALL_VARIANTS=ON \
        -DGGML_VULKAN=ON \
        -DLLAMA_OPENSSL=ON \
        -DLLAMA_BUILD_TESTS=OFF \
        -DLLAMA_BUILD_EXAMPLES=OFF \
    && cmake --build build -j"$(nproc)" \
    && DESTDIR=/out cmake --install build --strip \
    && rm -rf /out/usr/include /out/usr/lib64/cmake /out/usr/lib64/pkgconfig \
    && install -Dm644 LICENSE /out/usr/share/licenses/llama.cpp/LICENSE

# ── Stage 1b: first-login window and installer (welcome/, libcosmic) ──
FROM quay.io/fedora/fedora:${FEDORA_VERSION} AS rustdesk
RUN dnf -y install --setopt=install_weak_deps=False \
        git-core cargo rust just gcc clang clang-libs pkgconf-pkg-config \
        libxkbcommon-devel wayland-devel fontconfig-devel freetype-devel \
        openssl-devel \
    && dnf clean all
ENV CARGO_HOME=/cargo CARGO_TERM_COLOR=never CARGO_NET_GIT_FETCH_WITH_CLI=true
# First-login window and installer (welcome/)
COPY welcome /src/welcome
RUN cd /src/welcome && CARGO_TARGET_DIR=/target-welcome cargo test --release --locked \
    && CARGO_TARGET_DIR=/target-welcome cargo build --release --locked \
    && install -Dm755 /target-welcome/release/tamagi-welcome /out/usr/bin/tamagi-welcome \
    && strip /out/usr/bin/tamagi-welcome

# ── Stage 1b2: the Tamagi colours for libcosmic apps (tamagi-welcome) ──
# Plasma replaced COSMIC, but the first-login window and the installer are
# libcosmic apps that read their theme from /usr/share/cosmic. Only the theme
# files are made here (cosmic-settings imports the Tamagi themes); nothing of
# the COSMIC desktop reaches the image.
FROM quay.io/fedora/fedora:${FEDORA_VERSION} AS cosmictheme
RUN dnf -y install --setopt=install_weak_deps=False cosmic-settings python3 \
    && dnf clean all
COPY build_files/make-cosmic-themes.py build_files/templates /src/
COPY system_files/usr/share/tamagi/themes /src/themes
RUN python3 /src/make-cosmic-themes.py /src/themes /tmp/ron /src/nebula-dark.ron /src/comet-light.ron \
    && for t in ipe-light ipe; do \
         XDG_CONFIG_HOME=/tmp/cfg HOME=/tmp/cfg timeout 60 cosmic-settings appearance import /tmp/ron/tamagi-$t.ron >/dev/null 2>&1; \
       done \
    && ls -d /tmp/cfg/cosmic/com.system76.CosmicTheme.Dark.Builder/v*/ /tmp/cfg/cosmic/com.system76.CosmicTheme.Light.Builder/v*/ \
    && grep -rqi "16211C" /tmp/cfg/cosmic/com.system76.CosmicTheme.Dark.Builder \
    && mkdir -p /out/usr/share/cosmic \
    && cp -a /tmp/cfg/cosmic/com.system76.CosmicTheme.* /out/usr/share/cosmic/

# ── Stage 1c: Tamagi CLI tools in static Rust (rust/) ─────────
FROM quay.io/fedora/fedora:${FEDORA_VERSION} AS tamagitools
RUN dnf -y install --setopt=install_weak_deps=False cargo rust gcc glibc-static \
    && dnf clean all
ENV CARGO_HOME=/cargo CARGO_TERM_COLOR=never CARGO_TARGET_DIR=/target
COPY rust /src
WORKDIR /src
RUN cargo test --release --locked \
    && RUSTFLAGS="-C target-feature=+crt-static" cargo build --release --locked --target x86_64-unknown-linux-gnu \
    && install -Dm755 /target/x86_64-unknown-linux-gnu/release/agent-jail /out/usr/libexec/tamagi/agent-jail \
    && install -Dm755 /target/x86_64-unknown-linux-gnu/release/tamagi /out/usr/bin/tamagi \
    && install -Dm755 /target/x86_64-unknown-linux-gnu/release/tamagi-layer /out/usr/bin/tamagi-layer \
    && install -Dm755 /target/x86_64-unknown-linux-gnu/release/tamagi-doctor /out/usr/libexec/tamagi/tamagi-doctor \
    && install -Dm755 /target/x86_64-unknown-linux-gnu/release/tamagi-why /out/usr/libexec/tamagi/tamagi-why \
    && install -Dm755 /target/x86_64-unknown-linux-gnu/release/tamagi-launcher-plugin /out/usr/libexec/tamagi/tamagi-launcher-plugin \
    && install -Dm755 /target/x86_64-unknown-linux-gnu/release/tamagi-boot /out/usr/libexec/tamagi/tamagi-boot \
    && ln -sf tamagi-boot /out/usr/libexec/tamagi/once-per-image \
    && ln -sf tamagi-boot /out/usr/libexec/tamagi/loader-conf

# ── Stage 2: build context (scripts + files) ──────────────────────
FROM scratch AS ctx
COPY build_files /build_files
COPY system_files /system_files
COPY README.md /README.md
COPY NOTICE /NOTICE

# ── Stage 3: the system image ─────────────────────────────────────────
FROM ${BASE_IMAGE}:${FEDORA_VERSION}

ARG FEDORA_VERSION=45
ARG TAMAGI_EDITION=dxai
ARG IMAGE_NAME=tamagi
ARG TAMAGI_VERSION=1.7.5
ARG TAMAGI_CODENAME="Kazunobu M"
ARG IMAGE_VENDOR=local
ARG IMAGE_REF=
ARG STARSHIP_VERSION=v1.27.0
ARG BOTTOM_VERSION=0.15.0
ARG BOTTOM_SHA256=051888e0e064aa037728efed3fcf77820714f8f4dc7bea2b0179d40c54400c26
ARG MISE_VERSION=v2026.11.9
ARG KERNEL_FLAVOR=main
ARG TAMAGI_DEFAULT_LANG=en
# standard | nvidia (Tamagi-DxAI with the NVIDIA driver and CUDA, see 12-kernel.sh)
ARG TAMAGI_VARIANT=standard

COPY --from=llama /out/usr /usr
COPY --from=rustdesk /out/usr /usr
COPY --from=cosmictheme /out/usr /usr
COPY --from=ctx /system_files /
COPY --from=tamagitools /out/usr /usr

# tamagi_mok_key: the private half of the Tamagi kernel module signing key
# (CI secret MOK_PRIVATE_KEY; locally ~/.local/share/tamagi-signing). Optional:
# without it the out-of-tree modules are built unsigned. 12-kernel.sh deletes it
# from /etc/pki/akmods before this RUN ends, so no layer ever contains it.
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache/libdnf5 \
    --mount=type=tmpfs,dst=/tmp \
    --mount=type=tmpfs,dst=/run \
    --mount=type=secret,id=tamagi_mok_key,required=false \
    FEDORA_VERSION=${FEDORA_VERSION} TAMAGI_EDITION=${TAMAGI_EDITION} \
    TAMAGI_VARIANT=${TAMAGI_VARIANT} \
    IMAGE_NAME=${IMAGE_NAME} \
    TAMAGI_VERSION="${TAMAGI_VERSION}" TAMAGI_CODENAME="${TAMAGI_CODENAME}" \
    IMAGE_VENDOR=${IMAGE_VENDOR} IMAGE_REF=${IMAGE_REF} \
    STARSHIP_VERSION=${STARSHIP_VERSION} \
    BOTTOM_VERSION=${BOTTOM_VERSION} BOTTOM_SHA256=${BOTTOM_SHA256} \
    MISE_VERSION=${MISE_VERSION} \
    KERNEL_FLAVOR=${KERNEL_FLAVOR} TAMAGI_DEFAULT_LANG=${TAMAGI_DEFAULT_LANG} \
    /ctx/build_files/build.sh

LABEL org.opencontainers.image.title="Tamagi-${TAMAGI_EDITION}" \
      org.opencontainers.image.version="${TAMAGI_VERSION}"

RUN bootc container lint
