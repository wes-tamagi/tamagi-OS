#!/usr/bin/env bash
#
# ai-spec-bench.sh — benchmark llama-server MTP (draft-speculative) decoding.
#
# Sends the same three fixed prompts to a running llama-server router via
# POST /v1/chat/completions (messages + max_tokens) and prints
# timings.predicted_per_second plus the MTP draft-token status (draft_n,
# draft_n_accepted and the acceptance rate, accepted/draft_n). Run it twice:
# once with MTP disabled and once with MTP enabled in the model's presets INI
# section, restarting the server between runs.
#
# The MTP draft model for the Gemma 4 router is
# mtp-gemma-4-26B-A4B-it-Q4_0.gguf (~/.local/share/tamagi/mtp/, OUTSIDE the
# models dir); never point spec-draft-model at the main model.
#
# This script never changes presets or defaults; enabling MTP by default is a
# separate owner decision (RFC Gate 6).
#
# Usage:
#   tools/ai-spec-bench.sh <model-id> <mtp-file> [options]
# Example:
#   tools/ai-spec-bench.sh ornith-1.5-9b-Q4_K_M \
#     ~/.local/share/tamagi/mtp/mtp-gemma-4-26B-A4B-it-Q4_0.gguf
#
set -euo pipefail

# --- configuration ---------------------------------------------------------

SERVER="${SERVER:-http://127.0.0.1:9931}"
N_PREDICT=300
PROMPT_COUNT=3
WARMUP=1
LIST_MODELS=0
PRINT_TEMPLATE=0
COMPARE=0
NO_WARMUP=0

PROMPTS=(
  'Write a Bash function that validates a UTF-8 string is well-formed and prints its byte length. Add a short comment explaining what the check does.'
  'In three short paragraphs, describe how a rootless systemd podman service differs from a rootful one. Keep the tone technical but accessible.'
  'Explain the difference between speculative decoding and normal autoregressive decoding in one paragraph, then give one concrete example.'
)

RESP=""

# --- argument parsing ------------------------------------------------------

model_id=
mtp_file=

while [[ $# -gt 0 ]]; do
  case "$1" in
    --server)
      SERVER="${2:-}"; shift 2 || exit 2 ;;
    --server=*)
      SERVER="${1#*=}"; shift ;;
    --prompts)
      PROMPT_COUNT="${2:-}"; shift 2 || exit 2 ;;
    --prompts=*)
      PROMPT_COUNT="${1#*=}"; shift ;;
    --n-predict)
      N_PREDICT="${2:-}"; shift 2 || exit 2 ;;
    --n-predict=*)
      N_PREDICT="${1#*=}"; shift ;;
    --warmup)
      WARMUP="${2:-1}"; shift 2 || exit 2 ;;
    --warmup=*)
      WARMUP="${1#*=}"; shift ;;
    --no-warmup)
      NO_WARMUP=1; shift ;;
    --compare)
      COMPARE=1; shift ;;
    --prev-pps)
      PREV_PPS="${2:-}"; shift 2 || exit 2 ;;
    --prev-pps=*)
      PREV_PPS="${1#*=}"; shift ;;
    --list-models)
      LIST_MODELS=1; shift ;;
    --print-template)
      PRINT_TEMPLATE=1; shift ;;
    -h|--help)
      grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*)
      echo "error: unknown option '$1'" >&2
      exit 2 ;;
    *)
      if [[ -z "$model_id" ]]; then
        model_id="$1"
      else
        mtp_file="$1"
      fi
      shift ;;
  esac
done

# --- helpers ---------------------------------------------------------------

list_models() {
  echo "Available models on $SERVER:"
  curl -fsS "$SERVER/v1/models" \
    | jq -r '.data[] | "\(.id)\t\(.size_gb // .size // "?")"'
}

print_template() {
  cat <<'EOF'
# ai-spec-bench results — <model-id>
# server: <SERVER>   max_tokens: <N>   speculative: <draft_n / accepted / acc>

| prompt | predicted_per_second |
|--------|----------------------|
| 1      | ...                  |
| 2      | ...                  |
| 3      | ...                  |
| **avg**| **...**              |

Notes:
- Run 1 = MTP disabled (baseline). Run 2 = spec-type = draft-mtp + spec-draft-model =
  ~/.local/share/tamagi/mtp/mtp-gemma-4-26B-A4B-it-Q4_0.gguf (the small MTP draft model,
  NOT the main model).
- Enable MTP in the model's section of ~/.config/tamagi/llama-presets.ini, then
  `systemctl --user restart llama-server`.
EOF
}

if [[ $LIST_MODELS -eq 1 ]]; then
  list_models; exit 0
fi

if [[ $PRINT_TEMPLATE -eq 1 ]]; then
  print_template; exit 0
fi

if [[ -z "$model_id" ]]; then
  echo "error: missing <model-id> (e.g. ornith-1.5-9b-Q4_K_M)" >&2
  echo "usage: $0 <model-id> <mtp-file> [--server URL] [--prompts N] [--n-predict N] [--warmup N] [--no-warmup] [--compare --prev-pps N] [--list-models] [--print-template]" >&2
  exit 2
fi

if [[ "$model_id" == *'"'* || "$model_id" == *'\'* || "$model_id" == *$'\n'* ]]; then
  echo "error: model-id contains characters that would break the JSON request" >&2
  exit 2
fi

if [[ -n "$mtp_file" && ! -f "$mtp_file" ]]; then
  echo "warning: MTP file '$mtp_file' not found — this script only reads it as an argument; enable it in the presets INI and restart the server to actually use it" >&2
fi

# --prompts must be an integer within 1 and the number of fixed prompts we ship.
if ! [[ "$PROMPT_COUNT" =~ ^[0-9]+$ ]] || [[ "$PROMPT_COUNT" -lt 1 ]] || [[ "$PROMPT_COUNT" -gt ${#PROMPTS[@]} ]]; then
  echo "error: --prompts must be an integer in 1..${#PROMPTS[@]}" >&2
  exit 2
fi

# One POST /v1/chat/completions; stores raw JSON in RESP, returns curl's exit status.
# Body is built with jq -n --arg (safe escaping), never string interpolation.
fetch() {
  local body
  body="$(jq -n \
    --arg model "$model_id" \
    --arg content "$1" \
    '{model: $model, messages: [{role: "user", content: $content}], max_tokens: '"$N_PREDICT"'}')"
  RESP="$(curl -fsS -X POST "$SERVER/v1/chat/completions" \
    -H 'Content-Type: application/json' \
    -d "$body")" \
    || {
        echo "error: request to $SERVER/v1/chat/completions failed" >&2
        exit 1
      }
}

is_json() {
  printf '%s\n' "$1" | jq empty >/dev/null 2>&1
}

extract_pps() {
  # timings.predicted_per_second, or "NA" if absent.
  printf '%s\n' "$RESP" | jq -r 'if .timings.predicted_per_second == null then "NA" else .timings.predicted_per_second end'
}

mtp_status() {
  # Reports speculative-decoding status. The router (Ornith) exposes no
  # .speculative.types field, so we read the draft-token timings instead.
  # Prints "MTP OFF" only when draft_n is null or 0; otherwise prints
  # draft_n, draft_n_accepted and the acceptance rate (accepted/draft_n).
  printf '%s\n' "$RESP" | jq -r '
    if (.timings.draft_n == null) or (.timings.draft_n == 0)
    then "MTP OFF"
    else
      .timings.draft_n as $dn
      | (.timings.draft_n_accepted // 0) as $accepted
      | "MTP ON: draft_n=\($dn) accepted=\($accepted) acc=\(if $dn == 0 then "NA" else (\($accepted / $dn) * 100) end)%"
    end' 2>/dev/null
}

# --- main ------------------------------------------------------------------

echo "Benchmarking model: $model_id"
echo "Server: $SERVER"
echo "Prompts: $PROMPT_COUNT (n_predict=$N_PREDICT)"
[[ $NO_WARMUP -eq 1 ]] || echo "Warmup: $WARMUP request(s), discarded"
echo

declare -a results=()

# Warmup: stabilize caches/timers, results discarded.
if [[ $NO_WARMUP -eq 0 ]]; then
  for ((i = 0; i < WARMUP; i++)); do
    printf 'warmup %d/%d ... ' "$((i + 1))" "$WARMUP"
    fetch "${PROMPTS[0]}" || exit 1
    is_json "$RESP" || { echo "error: server returned non-JSON response" >&2; exit 1; }
    printf '\n'
  done
fi

# Fixed prompts.
for ((i = 0; i < PROMPT_COUNT; i++)); do
  idx=$((i + 1))
  printf '\n--- prompt %d/%d ---\n' "$idx" "$PROMPT_COUNT"
  fetch "${PROMPTS[$i]}" || exit 1
  is_json "$RESP" || { echo "error: server returned non-JSON response" >&2; exit 1; }

  pps="$(extract_pps)"
  spec="$(mtp_status)"
  printf 'predicted_per_second: %s   speculative: %s\n' "$pps" "$spec"

  if [[ "$pps" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
    results+=("$pps")
  else
    echo "warning: non-numeric predicted_per_second '$pps' — excluded from the average" >&2
  fi
done

# Average.
if [[ ${#results[@]} -gt 0 ]]; then
  avg="$(printf '%s\n' "${results[@]}" | awk '{s+=$1; n++} END {if (n==0) print "NA"; else printf "%.2f", s/n}')"
else
  avg="NA"
fi
echo
echo "average predicted_per_second: $avg"
echo

# Optional comparison against a previous baseline run.
if [[ $COMPARE -eq 1 && -n "${PREV_PPS:-}" && "$PREV_PPS" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
  delta="$(awk -v a="$PREV_PPS" -v b="$avg" 'BEGIN { printf "%.2f", (b - a) / a * 100 }')"
  printf 'vs baseline (%s): %s%%\n' "$PREV_PPS" "$delta"
fi

echo
echo "Results table template:"
print_template
