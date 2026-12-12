#!/bin/bash
# Roda o llm-gateway (repo homelab, compose/llm-gateway) no proprio Mac, em 127.0.0.1:8090, falando
# direto com o Ancalagon via Tailscale. Substitui o gateway do Scatha quando ele esta fora do ar:
# o opencode continua com "escolher o modelo e ele sobe sozinho" (lmswitch + hot-swap por request).
# Instalado como LaunchAgent por `make install-gateway-local`; logs em ~/Library/Logs/llm-gateway-local.log.
# WoL: broadcast na LAN + SSH no Pi do painel (cabo direto no Ancalagon; funciona fora de casa, pela tailnet).
set -euo pipefail

GW_DIR="${LLM_GATEWAY_DIR:-$HOME/git/homelab/compose/llm-gateway}"
cd "$GW_DIR"

# Defaults do app/config.py ja apontam para os nos MagicDNS (ancalagon-ubuntu / ancalagon).
export ANC_SSH_KEY="${ANC_SSH_KEY:-$HOME/.ssh/id_ed25519}"
export ANC_MODELS="${ANC_MODELS:-coder,qwen36,qwen38,gemma4,flint,qwen4}"
export LISTEN_PORT="${LISTEN_PORT:-8090}"
# WoL também por SSH, no Pi do painel (desde 2026-12-12): o Ancalagon está no Wi-Fi, o broadcast não o
# acorda, e o Pi tem cabo direto na eno1 dele. A chave ANC_SSH_KEY tem forced-command (`anc-wol`) lá, então
# o `ether-wake -i <iface>` que o gateway envia é ignorado. Mesmo caminho do `make wake`. Vazio = só broadcast.
export ANC_WAKE_ROUTER="${ANC_WAKE_ROUTER:-wol@100.99.208.30}"
# "Flint com olhos": imagem pedida a um modelo sem visão é transcrita pelo visao do Mac (gla up visao) e vai
# como texto, sem trocar o preset do Ancalagon. O gateway NÃO sobe o visao sozinho (derrubaria um
# glaurung/flint em uso na :1235); fora do ar, a imagem vira um aviso "rode gla up visao".
export VISION_URL="${VISION_URL:-http://127.0.0.1:1235/v1}"
export VISION_MODEL="${VISION_MODEL:-visao}"
export ANC_VISION_NATIVE="${ANC_VISION_NATIVE:-gemma4}"

# O __main__.py do gateway binda 0.0.0.0; aqui so o proprio Mac precisa acessar.
exec "$GW_DIR/.venv/bin/python" -c '
import logging
from aiohttp import web
from app.config import Config
from app.gateway import make_app
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
cfg = Config()
web.run_app(make_app(cfg), host="127.0.0.1", port=cfg.listen_port)
'
