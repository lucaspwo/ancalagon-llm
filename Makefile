REMOTE ?= Anc_U-T
# WoL (desde 2026-12-12): o Ancalagon está no Wi-Fi e nenhum broadcast o acorda. O Pi do painel tem
# cabo direto na eno1 dele e manda o magic packet: a chave do Mac só roda o `anc-wol` lá
# (forced-command; repo homelab, scripts/panel/wol-authorized_keys). Pela tailnet, vale fora de casa.
# Reserva: o Scatha pede ao Pi pela LAN (`panel-anc-wake`), se o Tailscale do Pi cair.
WOL_PI ?= wol@100.99.208.30
WOL_BRIDGE ?= root@100.91.10.29

.PHONY: install install-system install-gla install-memoria install-skill install-gateway-local uninstall-gateway-local sync-opencode-skills sync-opencode-template check-presets eval wake status coder qwen36 qwen38 gemma4 flint qwen4 colibri off sleep logs video-off video-on video-status bootwin bootwin-dry

install:
	@bash scripts/install.sh

install-system:
	@ssh $(REMOTE) 'mkdir -p /tmp/ancalagon-system/systemd /tmp/ancalagon-system/scripts /tmp/ancalagon-system/bin'
	@scp systemd/99-wol.yaml systemd/console-setup systemd/gpu-guard.service systemd/usb-port-guard.service systemd/openrgb-boot.service systemd/videoswitch-boot.service $(REMOTE):/tmp/ancalagon-system/systemd/
	@scp bin/gpu-guard bin/usb-port-guard $(REMOTE):/tmp/ancalagon-system/bin/
	@scp scripts/setup-system.sh $(REMOTE):/tmp/ancalagon-system/scripts/
	@ssh $(REMOTE) 'bash /tmp/ancalagon-system/scripts/setup-system.sh'

install-gla:
	@mkdir -p $(HOME)/.local/bin
	@ln -sf $(CURDIR)/clients/glaurung-llm/gla $(HOME)/.local/bin/gla
	@echo "installed: $(HOME)/.local/bin/gla -> $(CURDIR)/clients/glaurung-llm/gla"
	@command -v gla >/dev/null && echo "gla in PATH" || echo "WARN: ~/.local/bin not in PATH; add 'export PATH=\$$HOME/.local/bin:\$$PATH' to ~/.zshrc"

install-memoria:
	@mkdir -p $(HOME)/.local/bin
	@chmod +x $(CURDIR)/clients/opencode/bin/memoria-gravar
	@ln -sf $(CURDIR)/clients/opencode/bin/memoria-gravar $(HOME)/.local/bin/memoria-gravar
	@echo "installed: $(HOME)/.local/bin/memoria-gravar -> $(CURDIR)/clients/opencode/bin/memoria-gravar"

install-skill:
	@mkdir -p $(HOME)/.claude/skills
	@chmod +x $(CURDIR)/skills/delegando-ancalagon/anc-delegate
	@ln -sfn $(CURDIR)/skills/delegando-ancalagon $(HOME)/.claude/skills/delegando-ancalagon
	@echo "installed: $(HOME)/.claude/skills/delegando-ancalagon -> $(CURDIR)/skills/delegando-ancalagon"

install-gateway-local:
	@chmod +x $(CURDIR)/clients/opencode/llm-gateway-local.sh
	@sed -e 's|__REPO__|$(CURDIR)|g' -e 's|__HOME__|$(HOME)|g' clients/opencode/com.lucaspwo.llm-gateway-local.plist > $(HOME)/Library/LaunchAgents/com.lucaspwo.llm-gateway-local.plist
	@launchctl bootout gui/$$(id -u)/com.lucaspwo.llm-gateway-local 2>/dev/null || true
	@launchctl bootstrap gui/$$(id -u) $(HOME)/Library/LaunchAgents/com.lucaspwo.llm-gateway-local.plist
	@echo "llm-gateway local em http://127.0.0.1:8090/v1 (log: ~/Library/Logs/llm-gateway-local.log)"

uninstall-gateway-local:
	@launchctl bootout gui/$$(id -u)/com.lucaspwo.llm-gateway-local 2>/dev/null || true
	@rm -f $(HOME)/Library/LaunchAgents/com.lucaspwo.llm-gateway-local.plist
	@echo "llm-gateway local removido"

sync-opencode-skills:
	@bash clients/opencode/sync-claude-skills.sh

check-presets:
	@bash scripts/check-presets.sh

# Bateria de regressão dos modelos locais (velocidade + agente + questionário), com PASS/FAIL. Ver benchmarks/eval.sh.
PRESET ?= flint
eval:
	@benchmarks/eval.sh $(PRESET)

# Regenera o template versionado a partir do opencode.json em uso: tira o model (o gla o reescreve), o MCP
# (perfil AWS pessoal) e troca o baseURL do gateway local pelo do Ancalagon direto (fallback, com placeholder).
sync-opencode-template:
	@jq --indent 2 'del(.mcp, .model) | .provider.ancalagon.options.baseURL = "http://100.64.0.10:1234/v1"' \
		$(HOME)/.config/opencode/opencode.json > clients/opencode/opencode.json
	@git diff --stat -- clients/opencode/opencode.json

wake:
	@ssh -o BatchMode=yes -o ConnectTimeout=5 $(WOL_PI) anc-wol || { \
		echo "Pi ($(WOL_PI)) inacessível pela tailnet — pedindo pelo Scatha ($(WOL_BRIDGE), Pi pela LAN)" >&2; \
		ssh -o BatchMode=yes -o ConnectTimeout=5 $(WOL_BRIDGE) panel-anc-wake; }

status:
	@ssh $(REMOTE) /home/lucas/.local/bin/lmswitch status

coder:
	@ssh $(REMOTE) /home/lucas/.local/bin/lmswitch coder

qwen36:
	@ssh $(REMOTE) /home/lucas/.local/bin/lmswitch qwen36

qwen38:
	@ssh $(REMOTE) /home/lucas/.local/bin/lmswitch qwen38

gemma4:
	@ssh $(REMOTE) /home/lucas/.local/bin/lmswitch gemma4

flint:
	@ssh $(REMOTE) /home/lucas/.local/bin/lmswitch flint

qwen4:
	@ssh $(REMOTE) /home/lucas/.local/bin/lmswitch qwen4

colibri:
	@ssh $(REMOTE) /home/lucas/.local/bin/lmswitch colibri

off:
	@ssh $(REMOTE) /home/lucas/.local/bin/lmswitch off

sleep:
	@ssh $(REMOTE) /home/lucas/.local/bin/lmswitch sleep

logs:
	@ssh -t $(REMOTE) /home/lucas/.local/bin/lmswitch logs

video-off:
	@ssh $(REMOTE) /home/lucas/.local/bin/videoswitch off

video-on:
	@ssh $(REMOTE) /home/lucas/.local/bin/videoswitch on

video-status:
	@ssh $(REMOTE) /home/lucas/.local/bin/videoswitch status

bootwin-dry:
	@ssh $(REMOTE) /home/lucas/.local/bin/bootwin --dry-run

bootwin:
	@ssh $(REMOTE) /home/lucas/.local/bin/bootwin
