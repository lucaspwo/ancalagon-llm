# opencode + LLM local

Cliente recomendado para consumir tanto os services do **Ancalagon** (via Tailscale, GPU NVIDIA) quanto o `llama-server` local do **Glaurung** (M4 Pro, Metal). Dois providers no mesmo `opencode.json`.

## Instalação (Glaurung)

```bash
brew install sst/tap/opencode
# ou: npm i -g opencode-ai
```

## Caminho vigente (desde 2026-11-15): gateway local no Mac, com o Scatha ligado ou desligado

O Mac usa **sempre** o `llm-gateway` rodando nele mesmo (`127.0.0.1:8090`, seção "Scatha fora do ar" abaixo).
Ele fala direto com o Ancalagon pela Tailscale e acorda a máquina pelo broadcast da LAN **e** por SSH no
Pi do painel (`ANC_WAKE_ROUTER=wol@100.99.208.30`, desde 2026-12-12: o Ancalagon está no Wi-Fi e só o cabo
direto Pi↔Ancalagon leva o pacote), o que funciona também de fora de casa. Resultado: nada no Mac
depende do Scatha estar ligado, e quando ele voltar **não há nada a trocar** no opencode.

O gateway do Scatha (abaixo) continua servindo outros dispositivos. ⚠️ Os dois gateways não se conhecem: se
um outro dispositivo pedir um preset pelo do Scatha enquanto o Mac usa outro pelo local, um troca o modelo
do outro (a GPU tem um preset por vez). Para um usuário só, é raro; se acontecer, a resposta demora a troca.

## Caminho anterior: `llm-gateway` (Scatha)

Desde 2026-07-07 o `~/.config/opencode/opencode.json` real do Mac **não** aponta
direto para o Ancalagon — aponta para `http://llm.home.lab/v1` (`provider.ancalagon.options.baseURL`),
um gateway OpenAI-compatible (`homelab/compose/llm-gateway/`) rodando no Scatha (LXC 110) que:

- Acorda o Ancalagon sob demanda (SSH + WoL + `lmswitch`), sem precisar do `anc_lin_*` manual antes.
- Faz **hot-swap** de preset por-request: pedir `qwen38` com o `coder` carregado troca sozinho.
- Anuncia sempre os 4 aliases em `/v1/models`, acordado ou dormindo.

Não é preciso rodar `anc_lin_*` nem editar `opencode.json` para o dia a dia — é só usar
`/model ancalagon/<preset>` no `opencode` e o gateway resolve o resto (~20-70s no cold
start/troca, com heartbeat SSE cobrindo o timeout do cliente).

⚠️ **`ANC_MODELS` no `.env` do gateway precisa espelhar os presets do `lmswitch` deste
repo** — é a lista que ele anuncia, o allowlist do `/v1/chat/completions` **e** a lista
que detecta o preset ativo. Um preset novo aqui (`systemd/llama-*.service` + `bin/lmswitch`)
que não entrar em `ANC_MODELS` fica invisível ao gateway: ele passa a servir o modelo
carregado sob **qualquer** alias pedido, sem erro. Ver `homelab/compose/llm-gateway/README.md`.

## Scatha fora do ar: o mesmo gateway rodando no Mac

O `llm-gateway` é Python puro (`aiohttp`) e só precisa de SSH e HTTP até o Ancalagon, então roda no
próprio Mac via Tailscale. O comportamento continua o mesmo: escolher `/model ancalagon/<preset>` sobe
ou troca o preset sozinho.

```bash
make install-gateway-local    # LaunchAgent: 127.0.0.1:8090, sobe no login, KeepAlive
# no ~/.config/opencode/opencode.json: provider.ancalagon.options.baseURL = http://127.0.0.1:8090/v1
make uninstall-gateway-local  # só se quiser voltar a depender do gateway do Scatha (e restaurar http://llm.home.lab/v1) — não recomendado desde 2026-11-15
```

Wrapper: [`llm-gateway-local.sh`](llm-gateway-local.sh), que usa a `.venv` e o código de
`~/git/homelab/compose/llm-gateway` (`LLM_GATEWAY_DIR` sobrescreve). Log em
`~/Library/Logs/llm-gateway-local.log`. Validado em 2026-11-02: com nenhum preset ativo, o `coder` subiu
sozinho e o opencode corrigiu e rodou um script; a troca para `gemma4` funcionou a quente.

Limitações: o WoL é broadcast na LAN, então só acorda o Ancalagon suspenso se o Mac estiver na mesma
rede (via Tailscale ele precisa estar acordado). E não deixe os dois gateways em uso ao mesmo tempo:
cada um serializa as próprias trocas, mas não as do outro, então dois clientes pedindo modelos
diferentes ficam trocando de preset entre si.

## `opencode.json` deste diretório — fallback direto ao Ancalagon

Uso quando o Scatha/gateway estiver fora do ar, ou para bypassar o gateway de propósito.

É a config em uso (regras, memória, permissões, `modalities`, todos os modelos) sem o `model`, sem o MCP e
com o Ancalagon direto na `:1234` no lugar do gateway. Gerado por `make sync-opencode-template`: rode depois
de mudar o `~/.config/opencode/opencode.json`, senão um `cp` deste arquivo apaga o que foi configurado.

> **Nota sobre o IP:** o `baseURL` do arquivo versionado usa `100.64.0.10` como placeholder (convenção do repo para artefatos públicos). O IP real do Ancalagon-Ubuntu na Tailscale é diferente — substitua ao instalar.
>
> **Não use symlink direto** — o placeholder iria junto. Copie e edite.

**A) Global** (afeta qualquer pasta no Mac):
```bash
mkdir -p ~/.config/opencode
cp opencode.json ~/.config/opencode/opencode.json
sed -i '' 's|100\.64\.0\.10|<IP_REAL>|' ~/.config/opencode/opencode.json
```

**B) Por-projeto** (apenas dentro do diretório alvo):
```bash
cp opencode.json ~/git/<projeto>/opencode.json
sed -i '' 's|100\.64\.0\.10|<IP_REAL>|' ~/git/<projeto>/opencode.json
```

Confirmar IP real com `tailscale status | grep ancalagon-ubuntu`.

### Pré-condição: subir o modelo manualmente

Só se aplica a este fallback — o `llm-gateway` faz isso sozinho. `opencode` é cliente
puro; o provider direto só responde se algum service estiver ativo.

```bash
# do Mac, via SSH (alias do .zshrc)
anc_lin_coder    # ou anc_lin_qwen36 / anc_lin_qwen38 / anc_lin_gemma4 (flint: make flint)
anc_lin_status   # confirma :1234 respondendo
```

### Glaurung (local, M4 Pro)

Sob demanda — não há service systemd no macOS, sobe manualmente antes de abrir o `opencode`. Configs validadas empiricamente em [`clients/glaurung-llm/TUNING.md`](../glaurung-llm/TUNING.md). Só **um** modelo de cada vez (compartilham :1235).

**Gemma 4 26B-A4B-it (default — MoE, ~55 tok/s, ctx 80K):**

```bash
PIDS=$(lsof -tnP -iTCP:1235 -sTCP:LISTEN); [ -n "$PIDS" ] && kill $PIDS

nohup ~/git/llama.cpp/build/bin/llama-server \
  -m /Users/lucas/.lmstudio/models/lmstudio-community/gemma-4-26B-A4B-it-GGUF/gemma-4-26B-A4B-it-Q4_K_M.gguf \
  --host 127.0.0.1 --port 1235 \
  -c 81920 -np 1 -ngl 99 -fa on \
  --cache-type-k q8_0 --cache-type-v q8_0 \
  --no-mmap --jinja --alias gemma4 \
  > /tmp/llama-server.log 2>&1 &

until curl -sf http://127.0.0.1:1235/v1/models > /dev/null; do sleep 1; done && echo ready
```

**Qwen3.6-27B (dense, raciocínio mais forte mas ~12 tok/s, ctx 48K):**

```bash
PIDS=$(lsof -tnP -iTCP:1235 -sTCP:LISTEN); [ -n "$PIDS" ] && kill $PIDS

nohup ~/git/llama.cpp/build/bin/llama-server \
  -m /Users/lucas/.lmstudio/models/lmstudio-community/Qwen3.6-27B-GGUF/Qwen3.6-27B-Q4_K_M.gguf \
  --host 127.0.0.1 --port 1235 \
  -c 49152 -np 1 -ngl 99 -fa on \
  --cache-type-k q8_0 --cache-type-v q8_0 \
  --no-mmap --jinja --alias qwen3.6-27b \
  > /tmp/llama-server.log 2>&1 &

until curl -sf http://127.0.0.1:1235/v1/models > /dev/null; do sleep 1; done && echo ready
```

**Flint 40B-A2.5B (MoE, ~50 tok/s, ctx 64K — alternativa local ao `ancalagon/flint`):**

O jeito curto é `gla flint` (sobe, grava `glaurung/flint` como `model` e abre o opencode). Manual:

```bash
PIDS=$(lsof -tnP -iTCP:1235 -sTCP:LISTEN); [ -n "$PIDS" ] && kill $PIDS

# llama-server do Homebrew: o ~/git/llama.cpp (b8995) não conhece a arquitetura `flint`
nohup /opt/homebrew/bin/llama-server \
  -m ~/LLM-Models/flint-GGUF/flint-UD-IQ3_XXS.gguf \
  --host 127.0.0.1 --port 1235 \
  -c 65536 -np 1 -ngl 99 -fa on \
  --cache-type-k q8_0 --cache-type-v q8_0 \
  --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0 \
  --jinja --alias flint \
  > /tmp/llama-server.log 2>&1 &

until curl -sf http://127.0.0.1:1235/v1/models > /dev/null; do sleep 1; done && echo ready
```

Sem `--no-mmap` de propósito (no Flint, mmap foi ~10% mais rápido), e o GGUF fica no SSD interno, não no
IronWolf. O sampling vai no servidor porque o opencode não manda `temperature`/`top_p`/`top_k` no request. Os motivos estão em [`TUNING.md` § Flint](../glaurung-llm/TUNING.md#flint-40b-a25b-moe-25b-ativos--2026-11-13).

Para parar: `kill $(lsof -tnP -iTCP:1235 -sTCP:LISTEN)`.

### Glaurung MLX (porta 1236, troca dinâmica)

Provider alternativo `glaurung-mlx` usa `mlx_lm.server` da Apple. Comparado ao llama.cpp Metal: +14% no Gemma 4 e +37% no Qwen3.6 dense (números medidos em [TUNING.md § MLX](../glaurung-llm/TUNING.md#mlx--comparação-empírica)). Trade-off: keys mais longos no `/model` (repo HF completo, não alias curto), e qualidade levemente inferior em raciocínio matemático formal (K-quants do GGUF preserva precisão melhor em alguns casos).

**Suba sem `--model`** — um server serve os 2 modelos, troca on-the-fly conforme o `/model` no TUI:

```bash
PIDS=$(lsof -tnP -iTCP:1236 -sTCP:LISTEN); [ -n "$PIDS" ] && kill $PIDS

nohup ~/.venvs/mlx/bin/mlx_lm.server \
  --host 127.0.0.1 --port 1236 \
  --log-level INFO \
  > /tmp/mlx-server.log 2>&1 &

until curl -sf http://127.0.0.1:1236/v1/models > /dev/null; do sleep 1; done && echo ready
```

Pré-requisito: venv MLX em `~/.venvs/mlx/` (criar com `python3 -m venv ~/.venvs/mlx && ~/.venvs/mlx/bin/pip install mlx-lm`) e modelos baixados em `~/.cache/huggingface/hub/` (`hf download mlx-community/Qwen3.6-27B-4bit` etc).

A primeira request com cada modelo dispara o load (~6-7s); trocar com `/model` faz unload do anterior + load do novo (~7s extra; total ~14s por troca).

Para parar: `kill $(lsof -tnP -iTCP:1236 -sTCP:LISTEN)`.

### Wrapper formal

Wrapper formal (estilo `lmswitch` do Ancalagon) que orquestre os dois servidores (1235 + 1236) será adicionado depois — por enquanto é manual.

## Selecionando o modelo dentro do opencode

```bash
opencode
# dentro do TUI:
/model ancalagon/coder       # remoto, MoE 30B
/model ancalagon/qwen36      # remoto, dense 27B TQ3
/model ancalagon/gemma4      # remoto, MoE 26B
/model ancalagon/flint       # remoto, MoE 40B-A2.5B, ctx 128K — o melhor agente (TUNING.md §18)
/model glaurung/qwen36       # local llama.cpp, dense 27B Q4_K_M Metal (raciocínio, ~12 tok/s)
/model glaurung/gemma4       # local llama.cpp, MoE 26B-A4B Q4_K_M Metal (~55 tok/s, ctx 80K)
/model glaurung/flint        # local llama.cpp, MoE 40B-A2.5B UD-IQ3_XXS Metal (~50 tok/s, ctx 64K) — agente local
/model glaurung-mlx/mlx-community/Qwen3.6-27B-4bit                            # local MLX dense (~13.7 tok/s)
/model glaurung-mlx/lmstudio-community/gemma-4-26B-A4B-it-MLX-4bit            # local MLX MoE (~57 tok/s)
```

O `name` do model em `opencode.json` deve casar com o que está atualmente carregado. No Ancalagon, o `lmswitch` garante isso (services `Conflicts=`); no Glaurung, só rodar a inicialização de `glaurung/qwen36` acima carrega o modelo certo.

## Limites configurados

| Provider/model           | ctx     | output | Notas                                               |
|--------------------------|---------|--------|-----------------------------------------------------|
| ancalagon/coder          | 98 304  | 32 768 | Casamento com `-c 98304` do `llama-coder.service`   |
| ancalagon/qwen36         | 40 960  | 16 384 | Casamento com `-c 40960` do `llama-qwen36.service`  |
| ancalagon/gemma4         | 98 304  | 32 768 | Casamento com `-c 98304` do `llama-gemma4.service`  |
| ancalagon/flint          | 131 072 | 32 768 | Casamento com `-c 131072` do `llama-flint.service`  |
| **glaurung/qwen36**      | **49 152** | **16 384** | **llama.cpp Metal — M4 Pro 24 GB; teto antes de swap. Ver TUNING.md** |
| **glaurung/gemma4**      | **81 920** | **16 384** | **llama.cpp Metal — MoE 4B ativos, ctx maior viável. Ver TUNING.md** |
| **glaurung/flint**       | **65 536** | **16 384** | **llama.cpp Metal (Homebrew) — UD-IQ3_XXS 14,5 GB, cabe junto com navegador. Ver TUNING.md § Flint** |
| **glaurung-mlx/mlx-community/Qwen3.6-27B-4bit** | 49 152 | 16 384 | MLX (Apple-native) — Qwen3.6 dense; +37% vs llama.cpp |
| **glaurung-mlx/lmstudio-community/gemma-4-26B-A4B-it-MLX-4bit** | 81 920 | 16 384 | MLX (Apple-native) — Gemma 4 MoE; +14% vs llama.cpp |

Se mexer em `-c` nos `.service` (Ancalagon) ou no comando manual (Glaurung), ajustar `limit.context` aqui.

O `name` de cada model (o que a TUI mostra) é curto de propósito, no padrão `Modelo-Host`: `Flint-Anc`,
`Flint-Mac`, `Qwen3.8-Anc`, `Gemma4-Mac-MLX`. Quant, flags e tok/s ficam nesta tabela e nos `TUNING.md`, não no
nome. A chave (`ancalagon/flint`, `glaurung/flint`) é o ID enviado ao servidor e o que o `gla`/`llm-gateway`
usam: não renomear.

## Pré-prompt de regras para os modelos locais: [`AGENTS.md`](AGENTS.md)

9 regras contra os erros que os modelos locais cometem como agente: mexer em teste para passar, mudar a saída
numa refatoração, reler o repo até estourar o contexto, usar `git stash`/`checkout` no repo do usuário. As
duas últimas foram observadas no benchmark de 2026-11-04 ([`benchmarks/TUNING.md` §20](../../benchmarks/TUNING.md)).
Ali a v1 não mudou o acerto (efeito teto), custou +28% a +82% de tempo e rendeu +60-75% de testes de
regressão. A v2, que é a deste arquivo, ainda não foi medida.

Para usar em toda sessão do opencode sem copiar o arquivo (testado: o opencode lê caminho absoluto e o
request mostra `Instructions from: …/clients/opencode/AGENTS.md`), no `~/.config/opencode/opencode.json`:

```json
"instructions": ["/Users/lucas/git/apps_mac/ancalagon-llm/clients/opencode/AGENTS.md"]
```

Isto **soma** com o `AGENTS.md` de cada projeto (não substitui). Para um projeto só, copie o arquivo para a
raiz dele. Remeça com `benchmarks/agentic/matrix.sh <preset> <tag>` ao mexer nas regras.

## Integração com o Claude Code: regras, memória, permissões e sons

Configurado e testado com o `ancalagon/flint` em 2026-11-14, pelo gateway local. Backups da config anterior em
`~/.config/opencode/opencode.json.bak-pre-memory-20261114` e `opencode.json.bak-pre-claude-rules-20261114`.
Depois de mudar qualquer coisa abaixo, rode `opencode service stop`. A config resolvida aparece em
`opencode debug config`.

**`instructions`** (vale em qualquer pasta), nesta ordem:

| Arquivo | Para quê |
|---|---|
| `~/.claude/CLAUDE.md` | Regras globais (rigor, protocolo de confiança, nunca `--no-verify`). ⚠️ O opencode 2.3.0 **não** o lê sozinho: sem esta entrada, o `flint` respondia "não tenho" ao ser perguntado pelo protocolo de confiança. |
| [`PT-BR.md`](PT-BR.md) | Idioma. No Claude Code ele vem do `language` do `settings.json`, que o opencode não lê. |
| `~/.claude/projects/-Users-lucas/memory/MEMORY.md` | Índice da memória geral do Claude Code. |
| [`MEMORIA.md`](MEMORIA.md) | Em que pasta ficam as notas do índice, e que gravar/atualizar/apagar é com o `memoria-gravar` (com as regras do que gravar: não duplicar, não inventar o motivo). A memória é compartilhada: o opencode lê e escreve, como o Claude Code (desde 2026-11-15). Sem ele, o `flint` achou a nota pedida só depois de um glob em todo o `~/.claude` (32 s). Com ele, leu o caminho direto (17 s). |

O `AGENTS.md` do projeto continua entrando sozinho. O `CLAUDE.md` do projeto **não** entra quando existe um
`AGENTS.md`.

**Custo:** o prompt de sistema medido (capturando o request com um servidor falso) tem ~68K caracteres numa
pasta sem memória de projeto e ~85K no repo do site, ou ~17K a ~22K tokens. A maior parte é a lista de skills.
Cabe no `flint` (131K) e no `coder`/`gemma4` (98K). No `qwen36`/`qwen38` (40K) sobra pouco para trabalhar. O
primeiro pedido de uma sessão no repo do site levou 84 s.

**Corte de 2026-11-16 (`permission.skill`):** as 24 skills da AWS (`aws-*`, `amazon-*`, `launch-with-aws`,
`signing-in-to-aws`) ficam `deny` **só no opencode**: o opencode as tira da lista do prompt, e o Claude Code
cloud segue com elas. Medido com o mesmo "oi" numa pasta vazia (tokens de entrada na `opencode session
export`): **20.571 → 16.179 tokens (−21%)**. O Flint confirmou que não vê nenhuma `aws-*` e segue vendo
`consultando-obsidian`, `ajustando-ferramenta-llm` e `systematic-debugging`. Para trabalhar com AWS num modelo
local, tire a regra (`permission.skill` no `opencode.json`). O que sobrou, estimado por tamanho de arquivo:
prompt base do opencode + ferramentas ~6,3K, `MEMORY.md` geral ~3,3K, `CLAUDE.md` global ~2,4K, demais skills
~2,3K. ⚠️ O `opencode.json` de projeto não foi carregado pelo 2.3.0 numa pasta temporária (provider "Model
unavailable", mesmo com repo git e commit), então medir capturando o pedido num servidor falso não funcionou
nesta versão: meça pelos tokens da sessão.

**`permission`** (bash): tudo liberado, exceto `git push*` e `git * push*` (este pega `git -C . push`, que
escapava do primeiro), `rm -rf`, `git reset --hard`, `git clean`, `git stash` e `git checkout --`, que
**perguntam**, e `*--no-verify*`, que é **negado**. O opencode confere cada parte de um comando composto
(`cd . && git push` também pergunta). Na TUI, "perguntar" abre a confirmação; no `opencode run`, é recusado
sozinho. Sem isto, o opencode rodava qualquer comando sem pedir, inclusive um push no repo do site, onde push
publica.

**Plugins** (`~/.config/opencode/plugins/`, symlinks para [`plugins/`](plugins/)). ⚠️ A 2.x só aceita o formato
v2 (`export default { id, setup(ctx) }`,
[guia de migração](https://opencode.ai/v2/docs/build/plugins/migrate-v1)). Um plugin v1 é recusado com
"Plugin must export a default definition with an id and an effect or setup function".

- [`claude-project-memory.ts`](plugins/claude-project-memory.ts): acrescenta ao prompt de sistema o
  `MEMORY.md` da memória **do projeto atual**, que o `instructions` não consegue apontar, porque o caminho
  depende da pasta. Testado: no repo do site o `flint` respondeu a data de produção, que só está nessa memória.
  Em pasta sem memória, diz que ainda não há notas e que o `memoria-gravar` cria a pasta.

**Gravar memória: [`bin/memoria-gravar`](bin/memoria-gravar)** (`make install-memoria` põe em `~/.local/bin`).
O modelo decide o conteúdo; o comando acha a pasta pelo diretório atual, escreve o frontmatter e mantém o
`MEMORY.md` com uma linha por nota (mesmo `--nome` = atualiza; `--apagar` remove nota e linha). Medido em
2026-11-15 com o `flint`, numa pasta sem memória:

| Instrução | Resultado |
|---|---|
| "grave no formato X" (só o `MEMORIA.md`) | 400 s procurando a pasta pelo `~/.claude`, nada gravado |
| idem + `mkdir -p <pasta>` explícito no plugin | 1 acerto (260 s, mas inventou o **Why**) e 1 falha: copiou o caminho errado e criou a pasta no lugar errado |
| `memoria-gravar` | 28–48 s, formato certo nas 3 rodadas. Depois de 2 ajustes no `MEMORIA.md`: não copiar o exemplo e pôr no `--why` só o motivo dito |
- [`peon-ping-v2.ts`](plugins/peon-ping-v2.ts): sons do peon-ping. O adaptador oficial do Homebrew é v1 e não
  carrega. Testado pelo log do `peon.sh` (`PEON_DEBUG=1`): `UserPromptSubmit`, `PermissionRequest` e `Stop`
  chegam. O `session.created` (som de início) não chegou no `opencode run`, e não foi conferido na TUI. Sem
  `detached: true` no `spawn`, o `Stop` morria antes de rodar. `PEON_OC_DEBUG=<arquivo>` grava os eventos que o
  plugin recebe.

Ficam de fora: o `cc-status` do iTerm2 (é um utilitário do iTerm feito para os hooks do Claude Code); o
`specstory-sync` do `SessionStart` (o alias `so`, que é `specstory run opencode`, já grava a sessão); e os MCPs
do Claude Code, porque cada um soma as descrições das ferramentas em todo request.

## Imagens no opencode

**Desde 2026-11-15: todos os modelos do Ancalagon "veem" imagem, pelo gateway local.** Imagem mandada a
`ancalagon/flint` (ou `coder`, `qwen36`, `qwen38`) é transcrita pelo `glaurung/visao` do Mac e chega ao modelo
como texto (`homelab/compose/llm-gateway/app/vision.py`). O Ancalagon **não troca de preset**. No
`opencode.json` esses modelos passaram a declarar `["text", "image"]` e `attachment: true` para o opencode
mandar a imagem (backup: `opencode.json.bak-pre-olhos-20261115`). Requer o `visao` no ar no Mac
(`gla up visao`, ~9 GB de RAM); fora do ar, a imagem vira um aviso e o modelo diz que não a viu.

| Caso (2026-11-15) | Resultado |
|---|---|
| Print da Q05 do questionário para `ancalagon/flint` pelo opencode | "Classificação" (correta), 34 s, sem troca de preset |
| Mesma imagem de novo na sessão | vem do cache do gateway, sem reler |
| `visao` desligado, imagem nova | o flint diz que não viu a imagem e **oferece** `gla up visao` (com o custo); com o "sim", roda o comando, e na mensagem seguinte lê a imagem sem reenvio (teste de 3 turnos, print da Q09 → Scikit-learn, 2026-11-16) |
| Qualidade (benchmark `benchmarks/questionario/`) | `visao`→`flint` 19/19/18 de 20 × `gemma4`→`flint` 19/19/19: mesma faixa, ~2× mais rápido |

O texto abaixo é o histórico de antes desta mudança.

Só dois modelos aceitam imagem: `ancalagon/gemma4` (Gemma 4 26B com `--mmproj`, encoder de visão na CPU) e
`glaurung/visao` (Gemma 4 E4B, `gla visao`). No `opencode.json` todos os modelos têm `modalities` e
`attachment`: `["text", "image"]` nesses dois, `["text"]` nos demais (backup da config anterior:
`opencode.json.bak-pre-modalities-20261114`).

Por que isso importa: em 11/11/2026 uma imagem mandada ao `flint` travou a sessão. O `llama-server`
recusava cada pedido com `500: image input is not supported`, o gateway escondia o erro num 200 (corrigido
em `homelab/compose/llm-gateway`) e o opencode repetia sem parar. Como a imagem fica no histórico, a sessão
inteira deixava de funcionar. Testado em 2026-11-14:

| Caso | Resultado |
|---|---|
| Imagem para `ancalagon/gemma4` | Leu certo o print de terminal, em 15 s |
| Imagem para `ancalagon/flint` | O opencode troca a imagem por um aviso em texto ("this model does not support image input"); nenhum erro no servidor |
| Sessão com imagem continuada no `flint` | Continua; a imagem vira o mesmo aviso no histórico |

Na troca entre `gemma4` e `flint` o gateway troca o preset no Ancalagon, e o primeiro pedido leva ~60 s a
mais. Para a imagem ser útil depois da troca, peça ao modelo de visão que escreva no texto o que importa
dela: o modelo só de texto não vê a imagem.

## Skills do Claude Code no opencode: `make sync-opencode-skills`

O opencode já lê sozinho `~/.claude/skills/` e `~/.agents/skills/` (as suas, as AWS e as da Anthropic). O
[`sync-claude-skills.sh`](sync-claude-skills.sh) cobre o resto com symlinks, sem editar o `opencode.json`:

- **skills dos plugins habilitados no Claude Code** (superpowers ×15, frontend-design), via
  `~/.config/opencode/claude-plugins/<plugin>`, que aponta para o caminho com versão do cache e é refeito a
  cada execução. **Rode de novo depois de atualizar plugins no Claude Code.**
- **`create-prd` e `generate-tasks`** (`disable-model-invocation: true`): viram commands
  (`~/.config/opencode/commands/`), para usar como `/create-prd` na TUI.
- **links quebrados** em `~/.claude/skills`: só reporta. Hoje são `delegando-intellibuild` e
  `registrando-demandas`, que apontam para o `intellissis-infra`, não clonado nesta máquina.

Depois de sincronizar: `opencode service stop` (o próximo `opencode` sobe o serviço de novo, já com a config
nova). Medido em 2026-11-04 capturando o request: **66 skills** (eram 50), e a lista
`<available_skills>` passou de ~35K para ~39K caracteres (~10K tokens por request, que pesam no `qwen38`
com 40K).

Ficam de fora:
- **o bootstrap do superpowers** (o `using-superpowers` injetado em toda sessão, como faz o hook do Claude
  Code). O plugin nativo dele para o opencode (`"plugins": [<dir local>]`) travou o `opencode run` no 2.2.5.
  Para religar o bootstrap sem o plugin, acrescente em `instructions`:
  `"/Users/lucas/.config/opencode/claude-plugins/superpowers/skills/using-superpowers/SKILL.md"` (+~3K
  caracteres; ele empurra "invoque skills antes de tudo", o que gasta contexto nos modelos locais).
- **as skills embutidas no binário do Claude Code** (`code-review`, `simplify`, `init`, `security-review`…), que não são arquivos.

Armadilhas do opencode 2.2.5 vistas aqui:
- **O `opencode run` usa um serviço em background** (`opencode serve --service`), que fica com a config de
  quando subiu. `opencode service restart` disparado de outro processo deixou o serviço travando todo
  `run`. Já `opencode service stop`, deixando o próximo comando subir o serviço, resolveu.
  `--standalone` contorna o serviço.
- **O `opencode run` não expande slash commands**: `"/create-prd x"` vai literal para o modelo. Os commands só
  funcionam na TUI. O carregamento deles na TUI **não foi conferido**.
- **Um diretório `.opencode/` no projeto travou o `run`** (com qualquer conteúdo). Prefira a config global.

## Quando usar cada provider

| Caso | Provider |
|---|---|
| Mac em casa, Ancalagon ligado | `ancalagon/*` (3× mais rápido que local, ctx maior) |
| Avião / sem rede / Tailscale fora | `glaurung-mlx/*` (default offline); para tarefa agêntica, `glaurung/flint` (3/3 no benchmark agêntico, ~2× o tempo do Ancalagon — glaurung-llm/TUNING.md § Flint) |
| Privacidade total (nada sai do dispositivo) | `glaurung-mlx/*` ou `glaurung/*` |
| Velocidade local máxima | `glaurung-mlx/*` (MoE Gemma 57 tok/s, dense Qwen 13.7 tok/s) |
| Raciocínio formal / matemática crítica | `glaurung/qwen36` (llama.cpp Q4_K_M — K-quants preserva precisão melhor que MLX 4-bit uniforme) |
| Trocar entre Qwen e Gemma sem reiniciar server | `glaurung-mlx/*` (single server, dynamic load) |
| Métricas precisas (`timings.predicted_per_second`) | `glaurung/*` (llama.cpp expõe nativo; MLX só tem `usage`) |
| Tarefa pesada (refactor grande, ctx >50K, prompts longos) | `ancalagon/flint` (ctx 128K, tool calling nativo; 6/6 no benchmark agêntico de 2026-11-04, inclusive o refactor byte a byte — TUNING.md §20) — `coder`/`gemma4` como alternativa |
| Bugfix curto e localizado | `ancalagon/flint`; o `qwen38` também resolve, ~2× mais lento, mas **não aguenta sessão longa** (ctx 40K dividido entre 4 slots, TUNING.md §20) |

## Por que opencode e não pi.dev

- `pi.dev` exige escrever uma extensão TypeScript chamando `pi.registerProvider(...)` para qualquer endpoint custom — mais código, mais cerimônia.
- `opencode` aceita o endpoint OpenAI-compatible direto via `@ai-sdk/openai-compatible` no JSON.
- Para uso interativo casado com `lmswitch`, `opencode` é drop-in. `pi.dev` ganha se o objetivo for embutir o agente em scripts via RPC/SDK.
