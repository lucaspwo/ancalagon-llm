#!/bin/bash
# check-presets.sh — falha se a lista de presets do anc-delegate divergir do bin/lmswitch.
#
# Fonte de verdade: a linha `Usage: lmswitch {...}` do bin/lmswitch, menos os
# subcomandos que não são preset (off, sleep, status, logs). O anc-delegate guarda
# uma cópia em PRESETS=(...) para validar --model sem SSH; esta checagem existe
# porque essa cópia já envelheceu em silêncio uma vez (flint, 2026-11-02).
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
LMSWITCH="$REPO/bin/lmswitch"
HELPER="$REPO/skills/delegando-ancalagon/anc-delegate"
NON_PRESETS="off sleep status logs"

lmswitch_presets() {
  local line
  line="$(grep -m1 -E '^Usage: lmswitch \{' "$LMSWITCH")" || {
    echo "ERRO: linha 'Usage: lmswitch {...}' não encontrada em $LMSWITCH" >&2; return 1; }
  line="${line#*\{}"; line="${line%%\}*}"
  local p
  for p in ${line//|/ }; do
    [[ " $NON_PRESETS " == *" $p "* ]] || echo "$p"
  done | sort
}

helper_presets() {
  local line
  line="$(grep -m1 -E '^PRESETS=\(' "$HELPER")" || {
    echo "ERRO: linha 'PRESETS=(...)' não encontrada em $HELPER" >&2; return 1; }
  line="${line#*\(}"; line="${line%%\)*}"
  local -a arr; read -ra arr <<< "$line"
  printf '%s\n' "${arr[@]}" | sort
}

expected="$(lmswitch_presets)"
actual="$(helper_presets)"

if [[ "$expected" != "$actual" ]]; then
  echo "ERRO: presets divergentes entre bin/lmswitch e anc-delegate:" >&2
  diff <(echo "$expected") <(echo "$actual") \
    --label "bin/lmswitch (fonte de verdade)" --label "anc-delegate PRESETS" >&2 || true
  exit 1
fi

echo "OK: $(wc -l <<< "$expected" | tr -d ' ') presets em sincronia: $(tr '\n' ' ' <<< "$expected")"
