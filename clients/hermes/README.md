# Hermes — agente conversacional sobre o preset `flint`

Setup do [Hermes Agent](https://hermesagent.com) (Nous Research) no Ancalagon para conversar com o modelo **Flint** (Recursive Flint 40B-A2.5B, preset `flint` do `llama.cpp`) via API OpenAI-compatible.

## Estado (2026-12-10)

- Hermes Agent **v1.0.0** instalado no Ancalagon (`curl -fsSL https://hermes-agent.nousresearch.com/install.sh | bash`; venv staged em `/home/lucas/.hermes`).
- Backend `llama-flint.service` ativo (`make flint`); `llama-server` escutando em `0.0.0.0:1234` (`/health` ok, `/v1/models` → `/home/lucas/models/gguf/flint-UD_Q4_K_XL.gguf`).

## Configuração do provider custom → llama.cpp

```yaml
model:
  provider: custom
  base_url: http://localhost:1234/v1
  default: /home/lucas/models/gguf/flint-UD_Q4_K_XL.gguf
  context_length: 131072
```

Via CLI (persistente):

```bash
hermes config set model.provider custom
hermes config set model.base_url http://localhost:1234/v1
hermes config set model.default /home/lucas/models/gguf/flint-UD_Q4_K_XL.gguf
hermes config set model.context_length 131072
```

## Como conversar

Interativo (TUI):

```bash
ssh lucas@192.168.1.5
hermes            # ou: hermes chat
```

One-shot (headless / validação):

```bash
hermes chat -q "Reply with the single word: ok" --oneshot -Q \
  --provider custom --base-url http://localhost:1234/v1 \
  --model /home/lucas/models/gguf/flint-UD_Q4_K_XL.gguf
```

Flags principais: `-m/--model`, `-t/--toolsets` (csv), `--provider`, `--base-url` (endpoint OpenAI-compatible para `--provider custom`), `--api-key` (só no launch), `-q/--query`, `--oneshot`, `--max-turns N`, `--yolo`, `--safe-mode`, `--ignore-user-config`, `--format {text,stream-json}`.

## Troca de modelo / delegação para outros presets

O Hermes consegue trocar de modelo por conta própria (alias, override por invocação, fallback, subagentes, auxiliares, roteamento por API server) — não é preciso reinstalar:

- **Alias `gemma4`** (criado via `hermes config set`, 2026-12-10) → `model_aliases.gemma4` no `config.yaml`:
  - `model: /home/lucas/.lmstudio/models/lmstudio-community/gemma-4-26B-A4B-it-GGUF/gemma-4-26B-A4B-it-Q4_K_M.gguf`
  - `provider: custom`, `base_url: http://localhost:1234/v1`
- **Por invocação** (one-shot/TUI): `hermes chat -z "<prompt>" --oneshot -m gemma4 --provider custom --base-url http://localhost:1234/v1 --image <caminho>`.
- **Mid-session**: `/model gemma4` (via `model_aliases`).
- **Fallback**: `hermes fallback` (cadeia primário → fallbacks).
- **Auxiliares**: `auxiliary.vision` (provider/model) para imagem/browser screenshots.
- **Subagentes**: `delegate_task` com `model`/`provider`/`fallback_providers`.
- **API server**: `platforms.api_server.extra.model_routes` (roteamento por cliente).

### Delegação de imagem → gemma4

- Preset `flint` **não tem** `--mmproj` (só texto) → erro `500: image input is not supported`.
- Preset `gemma4` é o **único vision-capable** (`--mmproj` + encoder BF16 na CPU via `--no-mmproj-offload`).
- Delegação: apontar o Hermes pro modelo gemma4 (alias acima) e garantir o server `:1234` no preset `gemma4` (`lmswitch gemma4`).

## Validação

- `hermes doctor` → venv staged, config v57, sem retired model.
- `hermes config check` → config version 57 ✓, required ok.
- Smoke tests one-shot via provider custom → `llama-server` :1234 → Flint: respostas `hello` / `ok` ✓ (via flags e via config persistida).

## Gotchas

- `llama-server` bind `0.0.0.0:1234` — `localhost:1234` é alcançável a partir do host.
- `context_length` = janela total (input+output); auto-detect pode falhar num server local sem `/v1/models` — por isso fixado em `131072` (ctx do Flint).
- Sem API key (server local sem auth). `provider: "custom"` cobre llama.cpp/Ollama/vLLM; LM Studio é first-class (`lmstudio`).
- O install.sh pula setup/gateway quando não há TTY; gateway (`hermes gateway`) não configurado — conversa via CLI/TUI.
- **Unit systemd dedicada existe e está ativa**: `/home/lucas/.config/systemd/user/hermes-gateway.service` (`Type=simple`, `Restart=always`, `RestartSec=5`) — start via `systemctl --user enable --now hermes-gateway.service`; gateway rodando (Telegram) desde 2026-12-10.
- Preset `flint` **não tem** `--mmproj` (só texto) → erro `500: image input is not supported`; delegar ações com imagem ao preset `gemma4` (único com `--mmproj`, encoder de visão na CPU via `--no-mmproj-offload`).

## Próximos passos

- Habilitar toolsets/approval (`--toolsets`, `--yolo`) para uso agêntico; ver docs de Tools/Security.
- Validar delegação de imagem → gemma4: `lmswitch gemma4` no Ancalagon + one-shot `hermes chat -z "<prompt>" --oneshot -m gemma4 --provider custom --base-url http://localhost:1234/v1 --image <caminho>`; reverter com `lmswitch flint`.
