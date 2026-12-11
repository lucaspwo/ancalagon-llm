#!/usr/bin/env bash
# eval.sh — bateria de regressão dos modelos locais, com critério de aprovação.
#
# Rodar depois de atualizar llama.cpp, modelo, opencode ou o gateway: pega a piora antes de você senti-la.
#   benchmarks/eval.sh [preset]        (padrão: flint)   — ou: make eval PRESET=coder
#
# Etapas (cada uma PASS/FAIL/SKIP; exit 1 se alguma falhar):
#   1. velocidade   bench-presets.py no Ancalagon: decode >= piso do preset (pisos de AI_CONTEXT.md)
#   2. agente       benchmarks/agentic/run.sh <preset> hard sem: testes visíveis OK e não mexidos
#   3. questionário benchmarks/questionario/run.py texto, 1 rodada: >= QUESTIONARIO_MINIMO acertos
#                   (SKIP se a nota do Obsidian não existir; as questões não ficam no repo)
set -uo pipefail

H="$(cd "$(dirname "$0")/.." && pwd)"
PRESET="${1:-flint}"
REMOTE="${ANC_REMOTE:-Anc_U-T}"
NOTA="${QUESTIONARIO_NOTA:-$HOME/Library/Mobile Documents/iCloud~md~obsidian/Documents/Notas-Glaurung/Questionário/Questionario-ML-BigData-2026-10-18-Enunciados.md}"
QUESTIONARIO_MINIMO="${QUESTIONARIO_MINIMO:-19}"   # 19/20 em todas as rodadas de 2026-11-15 (prompt padrão)
# Pisos de decode (tok/s) = ~70% do medido; mesma tabela de AI_CONTEXT.md § "Como testar uma mudança"
declare -A PISO=([coder]=55 [qwen36]=25 [qwen38]=25 [gemma4]=40 [flint]=60 [qwen4]=47 [colibri]=19)
[[ -n "${PISO[$PRESET]:-}" ]] || { echo "preset desconhecido: $PRESET (${!PISO[*]})" >&2; exit 2; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
declare -a LINHAS; falhas=0
registra() {  # registra <etapa> <PASS|FAIL|SKIP> <detalhe>
  LINHAS+=("$(printf '%-13s %-4s %s' "$1" "$2" "$3")")
  [[ "$2" == FAIL ]] && falhas=$((falhas + 1))
  echo "== $1: $2 — $3" >&2
}

# 1. velocidade -------------------------------------------------------------------------------------------
echo "== velocidade ($PRESET): bench-presets no Ancalagon…" >&2
if scp -q "$H/scripts/bench-presets.py" "$REMOTE:~/bench-presets.py" 2>/dev/null \
   && ssh -o BatchMode=yes "$REMOTE" "python3 ~/bench-presets.py eval $PRESET" > "$TMP/bench.out" 2>"$TMP/bench.err"; then
  decode="$(grep -h '"decode"' "$TMP/bench.out" | python3 -c 'import json,sys; print(json.loads(sys.stdin.readline())["decode"])' 2>/dev/null)"
  if [[ -n "$decode" ]] && python3 -c "import sys; sys.exit(0 if $decode >= ${PISO[$PRESET]} else 1)"; then
    registra velocidade PASS "$decode tok/s (piso ${PISO[$PRESET]})"
  else
    registra velocidade FAIL "${decode:-sem leitura} tok/s (piso ${PISO[$PRESET]}); ver $REMOTE:~/bench-presets.py"
  fi
else
  registra velocidade FAIL "bench não rodou: $(tail -1 "$TMP/bench.err" 2>/dev/null)"
fi

# O bench-presets termina com `lmswitch off` (A/B isolado). A etapa 2 fala direto com a :1234, então o preset
# tem de voltar: sem isto, o agente dava ECONNREFUSED e FAIL com calls=0 (2026-11-16).
ssh -o BatchMode=yes "$REMOTE" "/home/lucas/.local/bin/lmswitch $PRESET" >/dev/null 2>&1 \
  || echo "== aviso: lmswitch $PRESET falhou após o bench; a etapa do agente deve falhar" >&2

# 2. agente -----------------------------------------------------------------------------------------------
echo "== agente ($PRESET): tarefa hard no opencode…" >&2
linha="$(cd "$H/benchmarks/agentic" && ./run.sh "$PRESET" hard sem "eval-$(date +%Y%m%d%H%M)" 2>/dev/null | tail -1)"
if [[ "$linha" == *"visiveis=[OK]"* && "$linha" == *"testes_intactos=sim"* ]]; then
  registra agente PASS "$(grep -o -E '[0-9]+s' <<<"$linha" | head -1), $(grep -o 'calls=[0-9]*' <<<"$linha")"
else
  registra agente FAIL "${linha:-sem saída} "
fi

# 3. questionário -----------------------------------------------------------------------------------------
if [[ -f "$NOTA" ]]; then
  echo "== questionário ($PRESET): 20 questões, texto…" >&2
  saida="$(python3 -I "$H/benchmarks/questionario/run.py" --nota "$NOTA" --modo texto --modelo "$PRESET" --rodadas 1 2>/dev/null | tail -1)"
  acertos="$(grep -o -E '[0-9]+/[0-9]+' <<<"$saida" | head -1)"
  if [[ -n "$acertos" && "${acertos%/*}" -ge "$QUESTIONARIO_MINIMO" ]]; then
    registra questionário PASS "$acertos (mínimo $QUESTIONARIO_MINIMO)"
  else
    registra questionário FAIL "${acertos:-sem leitura} (mínimo $QUESTIONARIO_MINIMO)"
  fi
else
  registra questionário SKIP "nota não encontrada (QUESTIONARIO_NOTA)"
fi

echo
echo "eval $PRESET — $(date '+%Y-%m-%d %H:%M')"
printf '  %s\n' "${LINHAS[@]}"
(( falhas == 0 )) && echo "RESULTADO: OK" || echo "RESULTADO: $falhas etapa(s) falharam"
exit $(( falhas > 0 ? 1 : 0 ))
