#!/usr/bin/bash
# Local AI: check the llama.cpp coming from the build stage (Tamagi-DxAI only).

if [[ ${TAMAGI_EDITION:-dxai} == skl || ${TAMAGI_EDITION:-dxai} == skl-os ]]; then
    echo "${TAMAGI_EDITION}: no local llama.cpp (lean school edition)"
    exit 0
fi

ldconfig
llama-server --version
[[ -f /usr/lib64/ggml/libggml-vulkan.so ]] || { echo "llama.cpp Vulkan backend missing" >&2; exit 1; }
compgen -G "/usr/share/vulkan/icd.d/*x86_64.json" >/dev/null || { echo "Vulkan x86_64 ICD missing" >&2; exit 1; }
