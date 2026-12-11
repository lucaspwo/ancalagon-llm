# AI_CONTEXT — ancalagon-llm

Bootstrap de contexto para assistentes (humanos ou LLMs) que vão trabalhar neste repo sem histórico prévio. Seguir a convenção dos projetos Intellissis: cada repo tem um `AI_CONTEXT.md` enxuto que cabe como primeiro turn de uma sessão Claude/Qwen/etc.

> **Para quem consome isto via Ancalagon** (`srl-coder` ou `curl`): leia primeiro [`docs/delegation.md`](docs/delegation.md), especialmente a seção "Boas práticas para quem recebe uma tarefa".

## O que este repo faz

Provisionamento operacional do **Ancalagon-Ubuntu** como servidor LLM local dedicado, exposto via Tailscale em `100.64.0.10:1234` com API OpenAI-compatível. Substitui a instalação anterior baseada em LM Studio por `llama.cpp` nativo controlado por systemd, mais um quinto preset (`colibri-qwen36.service`) que roda um engine diferente ([Colibrì](https://github.com/JustVugg/colibri)) atrás da mesma porta/API.

Não inclui: compilação do `llama.cpp`, download de modelos, configuração de Tailscale, ou código do Mac client (`local-claude`). Ver "O que NÃO está aqui" em [`CLAUDE.md`](CLAUDE.md).

## Hardware e ambiente

- Máquina: Ancalagon (dual-boot Windows + Ubuntu Server 24.04)
- GPU: NVIDIA RTX 4070 Ti SUPER, 16 GB VRAM, CUDA 13.2
- CPU: Ryzen 5 7600X (6c/12t)
- RAM: 32 GB DDR5 — com a VRAM, teto prático de ~40-42 GB para pesos (descontados SO, buffers CUDA e KV). O Flint (25 GB) já põe 25 camadas de experts na RAM; um GGUF acima disso não roda (ex.: Qwen3.8-Flash-Next, 85-93 GB em Q4)
- Acesso: SSH por chave a `Anc_U-T` (alias no `~/.ssh/config` do Glaurung → Tailscale `100.64.0.10`; LAN por DHCP, sem IP fixo — use `Ancalagon.local`; em 2026-11-02 era `.19` e o antigo `.8` é outro aparelho)

## Arquitetura em uma tela

```
Glaurung (Mac)                        Ancalagon-Ubuntu
aliases .zshrc                         systemd --user (Conflicts= entre si):
  anc_lin_coder  ──ssh──▶              llama-coder.service     (llama.cpp upstream)
  anc_lin_qwen36 ──ssh──▶              llama-qwen36.service    (llama.cpp fork TQ3)
  anc_lin_qwen38 ──ssh──▶              llama-qwen38.service    (llama.cpp fork TQ3)
  anc_lin_gemma4 ──ssh──▶              llama-gemma4.service    (llama.cpp upstream)
  make flint     ──ssh──▶              llama-flint.service     (llama.cpp upstream)
  make colibri   ──ssh──▶              colibri-qwen36.service  (engine Colibri)
  anc_lin_off    ──ssh──▶              lmstudio.service      (DISABLED)
  srl-coder                                 │
  srl-tq                                    ▼
                                       :1234 (OpenAI-compat)
                                            ▲
curl http://100.64.0.10:1234 ──────────────┘
```

Cinco services mutuamente exclusivos (`Conflicts=`), todos na :1234. LM Studio service foi desabilitado em `2026-04-22` e **não deve voltar** — a razão está em [`benchmarks/TUNING.md`](benchmarks/TUNING.md) (LM Studio subutilizava GPU em ~35% de utilização vs 96% com llama.cpp nativo + quant TQ3). O `colibri-qwen36.service` (2026-09-27) não é `llama.cpp`: é o engine [Colibrì](https://github.com/JustVugg/colibri), que faz streaming de experts MoE entre RAM/VRAM/disco — aqui com o tier CUDA promovendo ~70% dos experts pra VRAM (`--auto-tier --cap 256`, `COLI_ALLOW_INSECURE_BIND=1`).

## Artefatos mantidos por este repo

| Arquivo | O que é | Onde vai |
|---|---|---|
| `systemd/llama-coder.service` | user unit — Qwen3-Coder 30B MoE, `--n-cpu-moe 17 -ub 2048 -t 6`, KV q4/q4, ctx 96K | `~/.config/systemd/user/` no Ancalagon |
| `systemd/llama-qwen36.service` | user unit — Qwen3.6-27B TQ3_4S (fork), KV q8/q8, ctx 40K | idem |
| `systemd/llama-qwen38.service` | user unit — Qwen3.8-27B IQ3_M (fork), KV q8/q8, ctx 40K, `-np 1` (TUNING.md §20) | idem |
| `systemd/llama-gemma4.service` | user unit — Gemma 4 26B-A4B-it MoE, `--n-cpu-moe 8 -ub 2048 -t 6`, KV q4/q4, ctx 96K | `~/.config/systemd/user/` no Ancalagon |
| `systemd/llama-flint.service` | user unit — Recursive Flint 40B-A2.5B MoE UD-Q4_K_XL, `--n-cpu-moe 25 -ub 2048 -t 6`, KV q8/q8, ctx 128K | idem |
| `systemd/llama-qwen4.service` | user unit — Qwen4-35B-A3B MoE UD-Q4_K_XL (+ tabela de n-gramas no SSD), build separado `~/git/llama.cpp-qwen4`, `--n-cpu-moe 24 -ub 2048 -t 6`, KV q8/q8, ctx 128K | idem |
| `systemd/colibri-qwen36.service` | user unit — Qwen3.6-35B-A3B via engine Colibri, tier CUDA (`--auto-tier --cap 256`) | `~/.config/systemd/user/` no Ancalagon |
| `bin/lmswitch` | wrapper com subcomandos `coder\|qwen36\|qwen38\|gemma4\|flint\|qwen4\|colibri\|off\|sleep\|status\|logs` | `~/.local/bin/` no Ancalagon |
| `bin/gpu-guard` | watchdog térmico (nvidia-smi, escalonado WARN/CRIT) | `~/.local/bin/` + user unit `enabled` |
| `systemd/gpu-guard.service` | user unit do watchdog, persistente (sobe no boot) | `~/.config/systemd/user/` no Ancalagon |
| `bin/usb-port-guard` | desabilita a USB port11 morta (erro -71 em loop) | `/usr/local/bin/` no Ancalagon |
| `systemd/usb-port-guard.service` | system unit do guard — dispara no boot e em cada resume | `/etc/systemd/system/` no Ancalagon |
| `skills/delegando-ancalagon/` | skill global + `anc-delegate` (delegação headless do cloud) | symlink em `~/.claude/skills/` no Mac |
| `scripts/install.sh` | deploy idempotente via scp + daemon-reload | — (roda do Mac) |
| `Makefile` | targets `install`/`install-skill`/`coder`/`qwen36`/`qwen38`/`gemma4`/`flint`/`off`/`sleep`/`wake`/`status`/`logs` | — |

## Decisões não-óbvias

1. **Mesma porta 1234 em todos os services** (não 1234/1235/1236). `Conflicts=` garante exclusão mútua, clientes existentes não trocam URL.
2. **`--n-cpu-moe 16` no coder, não `--n-cpu-moe 12`** (que seria o pico de tok/s). Trocou-se ~2% de velocidade por +50% de contexto (64K → 96K), porque o system prompt do Claude Code sozinho já consome ~32K. Em 2026-11-02 virou `17` para caber o `-ub 2048` (prefill ~2×; TUNING.md §19).
3. **KV q4/q4 no coder, q8/q8 no qwen36**. No qwen3.6 com offload parcial, K≠V quebra CUDA flash-attn e cai para 1 tok/s. No coder MoE quase tudo na GPU, q4 simétrico funciona e libera VRAM.
4. **TQ3_4S em vez de Q4_K_M no qwen3.6**. 13 GB cabe 100% GPU; qualidade perceptível equivalente (validado contra bug de rate-limiter com concorrência + clock drift).
5. **Services NÃO são `enabled`**. Boot limpo não sobe nada; Lucas invoca sob demanda. Decisão consciente — VRAM é compartilhada com outras tarefas eventuais.

## Estado atual (2026-04-24)

- Services rodando com `ctx=96K` no coder, `ctx=40K` no qwen36, `ctx=40K` no qwen38, `ctx=96K` no gemma4 (alternativa ao coder), `ctx=128K` no flint (desde 2026-11-02; o melhor no opencode — TUNING.md §18)
- Documentação em 3 arquivos: `README.md` (arquitetura), `CLAUDE.md` (visão para futuras sessões Claude), `docs/delegation.md` (charter para delegação do cloud para Ancalagon)
- Mac `.zshrc` tem aliases `anc_lin_coder`/`anc_lin_qwen36`/`anc_lin_qwen38`/`anc_lin_gemma4`/`anc_lin_off`/`anc_lin_sleep`/`anc_lin_status`/`anc_lin_logs` (controle) e `srl-coder`/`srl-tq`/`srl` (entrada no Claude Code)
- `lmstudio.service` stopped + disabled no Ancalagon (conflito de VRAM e porta com os llama services)
- `/etc/sudoers.d/lucas-nopasswd` concede `NOPASSWD: ALL` ao usuário `lucas` — usado por `lmswitch sleep` e facilita manutenção via SSH. Uso pessoal, máquina não compartilhada.
- Suspend/WoL validado ciclo completo em 2026-04-24: `anc_lin_sleep` → S3 real → `wakeonlan` na LAN → resume (uptime preservado). Exigiu configurar `nvidia-suspend/resume/hibernate.service` (habilitar — a série 615 do driver não tem mais essas units, ver `scripts/setup-system.sh`) + netplan `wakeonlan: true` na eno1.

## Como testar uma mudança

```bash
# Editar aqui (systemd/, bin/)
# Deploy via scp + daemon-reload
make install

# Restart do service afetado
make coder     # ou make qwen36, make qwen38, make gemma4, make flint, make qwen4, make colibri

# Verificar saúde
make status

# Bench rápido: prompt de "quantum entanglement 5 paragraphs", 400 tokens
# (automatizado: scp scripts/bench-presets.py Anc_U-T:~ && ssh Anc_U-T 'python3 ~/bench-presets.py LABEL coder ...')
# Thresholds de regressão:
#   coder: <55 tok/s = regressão
#   qwen36: <25 tok/s = regressão
#   qwen38: <25 tok/s = regressão
#   gemma4: <40 tok/s = regressão
#   flint: <60 tok/s = regressão (86,6 tok/s medido em 2026-11-02; piso = 70%)
#   qwen4: <47 tok/s = regressão (69,8 tok/s medido em 2026-12-11; piso = 70%)
#   colibri: <19 tok/s = regressão (medido 27,4 tok/s estável em 2026-09-27, tier CUDA
#            com 7142/10240 experts residentes em VRAM; piso = 70% do medido. Com o
#            bench-presets.py e OMP_WAIT_POLICY=PASSIVE dá ~33,6 tok/s — TUNING.md §17)
```

## Próximos passos potenciais

Não planejados, só registrados como ideias que surgiram durante o tuning:

- **Quant mais agressivo do coder** (Q3_K_M ou IQ3_M) se quisermos ctx >96K no mesmo hardware
- **Observabilidade**: endpoint Prometheus ou log estruturado para auditoria de uso
- **Integração com Open WebUI** para conversa web direta sem Claude Code

## Onde mais procurar

- [`CLAUDE.md`](CLAUDE.md) — guia para futuras sessões do Claude Code; inclui threshold de regressão e "O que NÃO está aqui"
- [`docs/delegation.md`](docs/delegation.md) — charter de delegação cloud↔Ancalagon, boas práticas universais para qualquer assistente, e tratamento de Ancalagon offline
- [`benchmarks/TUNING.md`](benchmarks/TUNING.md) — dados empíricos que levaram às configs atuais (KV quant armadilha, sweep `-ncmoe`, TQ3 vs Q4_K_M)
- [`benchmarks/POWER.md`](benchmarks/POWER.md) — consumo de energia GPU por estado operacional (22W dormente → 288W qwen36 inferindo)
- `~/.claude/projects/-Users-lucas/memory/project_ancalagon_ubuntu.md` — memória Claude com histórico completo de setup do Ancalagon (drivers NVIDIA, MOK, compilação llama.cpp, modelos)
