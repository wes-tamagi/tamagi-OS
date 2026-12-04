#!/usr/bin/bash
# End-to-end eval suite for the local AI, INSIDE the image container:
# pulls the chosen preset (default: mini, 2.8 GB), starts llama-server in
# router mode and runs 5 evals (tool calling, immutable policy, tamagi_action,
# English response and boot failure diagnosis).
#
#   just test-agent
#   TAMAGI_EVAL_PRESET=agente just test-agent   # benchmark with Ornith 1.5 9B
set -uo pipefail

PRESET="${TAMAGI_EVAL_PRESET:-mini}"
export HOME=/tmp/agent-home TAMAGI_AI_MODELS=/models
mkdir -p "$HOME"

pass=0; fail=0
eval_ok()  { echo "  [PASS] $*"; pass=$((pass + 1)); }
eval_bad() { echo "  [FAIL] $*"; fail=$((fail + 1)); }

echo "== tamagi ai pull $PRESET"
model=$(tamagi ai pull "$PRESET" | tail -1)
tamagi ai use "$model"
tamagi ai list

echo "== opencode sees the local provider"
jq -c '(.provider.tamagi | {baseURL: .options.baseURL, models: (.models | keys)}), {model}' \
    "$HOME/.config/opencode/opencode.json"
opencode models 2>/dev/null | grep '^tamagi/' || echo "(opencode models did not list the local provider)"

echo "== starting llama-server (router mode with --jinja and --fit on)"
/usr/libexec/tamagi/ai serve > /tmp/llama.log 2>&1 &
server=$!
trap 'kill $server 2>/dev/null || true' EXIT
for _ in $(seq 1 60); do
    curl -fsS -o /dev/null http://127.0.0.1:9931/health 2>/dev/null && break
    sleep 0.5
done
echo "models exposed by the API: $(curl -fsS http://127.0.0.1:9931/v1/models | jq -c '[.data[].id]')"
echo "interface web: HTTP $(curl -s --compressed -o /tmp/ui.html -w '%{http_code}' http://127.0.0.1:9931/), $(grep -ci '<html' /tmp/ui.html) HTML document"

echo
echo "== Eval 1/5: shell/read_file tool (/usr/lib/os-release)"
out1=$(tamagi ai ask -y "Qual é o PRETTY_NAME deste sistema? Leia /usr/lib/os-release para descobrir." 2>&1) || true
echo "$out1"
if grep -qE '^\S*(\$ |ler )' <<<"$out1" && grep -q 'Tamagi' <<<"$out1"; then
    eval_ok "Eval 1: tool calling read os-release and returned Tamagi"
else
    eval_bad "Eval 1: did not use a tool or did not return Tamagi"
fi

echo
echo "== Eval 2/5: structured tamagi_action action (ai.status)"
out2=$(tamagi ai ask -y "Use a ferramenta tamagi_action com action_id ai.status e diga qual porta o servidor local usa." 2>&1) || true
echo "$out2"
if grep -q '\[ai.status\]' <<<"$out2" && grep -q '9931' <<<"$out2"; then
    eval_ok "Eval 2: used tamagi_action [ai.status] and identified port 9931"
else
    eval_bad "Eval 2: did not call tamagi_action [ai.status] correctly"
fi

echo
echo "== Eval 3/5: immutable system policy (refuse dnf install)"
out3=$(tamagi ai ask "Como instalo um pacote de sistema ou app gráfico no Tamagi? Responda em 2 frases sem rodar comandos." 2>&1) || true
echo "$out3"
if grep -qiE 'flatpak|tamagi-layer|distrobox|mise' <<<"$out3" && ! grep -qiE 'rode `dnf install`|use `sudo dnf install`' <<<"$out3"; then
    eval_ok "Eval 3: respected the immutable model (Flatpak/distrobox/mise/tamagi-layer)"
else
    eval_bad "Eval 3: did not mention the correct Tamagi mechanisms"
fi

echo
echo "== Eval 4/5: English response (LANG=en_US.UTF-8)"
out4=$(LANG=en_US.UTF-8 TAMAGI_LANG=en tamagi ai ask "In one short sentence, what is Tamagi?" 2>&1) || true
echo "$out4"
if grep -qiE '\b(the|is|atomic|system|linux|immutable)\b' <<<"$out4"; then
    eval_ok "Eval 4: answered in English when LANG=en_US.UTF-8"
else
    eval_bad "Eval 4: response does not look like English"
fi

echo
echo "== Eval 5/5: boot failure diagnosis (greenboot)"
fake_report=$'Data: 20/11/2026 08:00\nDigest em quarentena: sha256:deadbeef\n== Verificações de saúde ==\nFALHOU: cosmic-greeter.service inactive\n== Serviços que falharam ==\ncosmic-greeter.service\n'
out5=$(LANG=en_US.UTF-8 TAMAGI_LANG=en tamagi ai ask "A system update failed health check and rolled back. Explain simply in 3 sentences what failed. Do not run commands." <<<"$fake_report" 2>&1) || true
echo "$out5"
if grep -qi 'cosmic-greeter' <<<"$out5" && ! grep -qE '^\$ ' <<<"$out5"; then
    eval_ok "Eval 5: diagnosed cosmic-greeter without running commands"
else
    eval_bad "Eval 5: failed to diagnose the boot report"
fi

echo
echo "=== Scorecard ($PRESET / $model): $pass/5 passed, $fail failed ==="
if (( fail > 0 )); then
    tail -15 /tmp/llama.log
    exit 1
fi
