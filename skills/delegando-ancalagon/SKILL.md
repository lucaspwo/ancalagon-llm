---
name: delegando-ancalagon
description: Use quando quiser terceirizar trabalho de código ao Ancalagon (LLM local) — gerar boilerplate/testes/conversões (Caminho 1) ou tarefas que precisam rodar e iterar com tools como "faça os testes passarem" (Caminho 2). Não use para reescrever documentação, config ou script que já existe. Headless, o Claude orquestra de ponta a ponta.
---

# Delegando para o Ancalagon (headless)

Terceiriza trabalho ao Ancalagon (RTX 4070 Ti SUPER, llama.cpp na :1234).
Charter completo em `~/git/apps_mac/ancalagon-llm/docs/delegation.md`.

**A decisão tem dois passos, nesta ordem — e o primeiro é o filtro:**

1. **O modelo local dá conta desta tarefa sem supervisão?** Se não, para aqui:
   faça no cloud. **Ganho de token não compra competência.**
2. Só então: qual caminho economiza mais (`gen` vs `iter`)?

Delegue **por capacidade, não por custo**. A economia de token é o motivo de
existir da skill, não critério de elegibilidade — uma tarefa que o Ancalagon
executa mal custa mais caro em retrabalho do que os tokens que poupou.

Helper: `~/.claude/skills/delegando-ancalagon/anc-delegate` (instalado por
`make install-skill`). O host resolve via MagicDNS Tailscale (`ancalagon-ubuntu`).
Para o reboot Windows→Linux, o nó Windows é `ancalagon` (override: `ANC_WIN_HOST`).

## Quando NÃO delegar

**Regra estrutural, aplicável sem interpretação — pergunte "o arquivo já existe?":**

- **Criar do zero é seguro. Reescrever ou reorganizar artefato existente não é.**
  Documentação, config, script em produção — a tarefa embute decidir o que pode
  sair, e isso exige saber o que é operacionalmente crítico. O Ancalagon não sabe.
  Se delegar mesmo assim: briefing em **modo aditivo** + `diff-guard` antes do
  commit (ver Guard-rails). Ver "Modo aditivo" em delegation.md.

Os critérios semânticos continuam valendo (decisões arquiteturais, cross-repo,
PRs, julgamento — ficam no cloud; o Ancalagon é executor, não arquiteto), mas
**não substituem o estrutural**: "atualizar os docs de manutenção" não parece
julgamento, parece formatação — e foi assim que uma delegação degradou a
documentação do `intellissis-infra` (commit `824bd4f`). Decidir o que, numa doc
operacional, pode ser descartado **é** julgamento.

## Escolha do caminho

A economia depende mais de **qual caminho** que de como briefar. Detalhes e o caso
que motivou esta regra: memória `feedback_anc_caminho1_economia_tokens`.

- **Caminho 1 (`gen`)** — usar **somente** quando os três valem:
  1. **Output ≫ spec** — boilerplate/expansão mecânica (ex.: N fixtures de um
     schema pequeno). Se especificar é quase tão caro quanto escrever, não delega.
  2. **Revisão leve** — baixo risco de bug, output verificável de relance.
  3. **Pouca referência embutida** — o briefing não precisa carregar trechos
     grandes de outros arquivos (o Ancalagon não os lê).

  **Aplicação (preserva a economia):** `cp` da saída crua para o destino + `Edit`
  cirúrgico nos ajustes. **Nunca** re-Write o arquivo inteiro no cloud — re-emitir
  o conteúdo gerado joga fora a economia da geração.

- **Caminho 2 (`iter`)** — default para qualquer coisa com **muita referência**
  (o agente headless lê os arquivos — o briefing vira tarefa + ponteiros, não
  conteúdo copiado), **testável** (o agente roda os testes e te entrega verde +
  `git diff`), ou **sutil**. O custo de cloud desacopla do tamanho da tarefa:
  briefing curto + resumo curto; o trabalho pesado roda local na GPU.

  **Lembrete:** o filtro de competência do topo desta skill vale aqui também —
  o Caminho 2 desacopla o custo do tamanho da tarefa, não da dificuldade dela.

Cada chamada imprime no stderr um one-liner `[anc] ...` com a **economia bruta**
(tokens do lado Ancalagon). É teto, não líquido: não inclui seu custo de cloud de
escrever o briefing nem de revisar. Some-os ao decidir se valeu.

## Procedimento

1. Monte um **briefing autocontido** (formato em delegation.md: contexto do
   projeto, decisões já tomadas, arquivos relevantes inline, critério de pronto).
   Salve em arquivo temporário (ex.: `/tmp/brief.md`).
   **Se a tarefa toca arquivo existente**, o briefing vai em **modo aditivo** — a
   lista fechada de tokens que não podem desaparecer está em delegation.md, e o
   briefing precisa pedir um campo **"Remoções propostas"** no relatório. Um
   contrato que só pergunta "o que você preservou?" nunca revela o que foi perdido.
2. Caminho 1: `anc-delegate gen /tmp/brief.md` → recebe o texto no stdout → você
   aplica via Edit/Write → mostre o diff ao Lucas.
   Caminho 2: `anc-delegate iter /tmp/brief.md --cwd <repo>` → o agente edita os
   arquivos → você roda `git diff` no repo e revisa.
3. O `anc-delegate` faz o **preflight** sozinho (liga/acorda/sobe o modelo). Se ele
   retornar erro de indisponibilidade, **reporte ao Lucas na hora** com o sintoma
   exato — não retente em loop (regra de delegation.md).
4. **Se a tarefa tocou arquivo existente:** rode o `diff-guard` antes de qualquer
   commit (ver Guard-rails). Revisão a olho não é verificação.
5. **Se a tarefa mexeu em MÁQUINA** (subir serviço, deployar, tocar host/LXC/Pi) —
   e não só em arquivo — o relatório do modelo **não** fecha a tarefa: feche você,
   do Mac, com os comandos. Ver "Relato de estado não é estado" nos Guard-rails.

Outros subcomandos do helper: `anc-delegate health` (JSON com service ativo, saúde
da `:1234`, temperatura e throttle da GPU — não acorda a máquina) e
`anc-delegate preflight [--model M]` (só a escada SSH/WoL/reboot, sem enviar
trabalho). Use o `health` para confirmar **qual modelo está de fato no ar**.

## Guard-rails

- **Tocou arquivo existente? Rode o `diff-guard` antes de commitar.** Ele compara,
  por arquivo, os tokens de classes protegidas (IPs/octetos, nomes de arquivo,
  caminhos, flags, links, código inline, vocabulário de segurança) antes e depois,
  e falha se algum desapareceu. `git diff` lido a olho **não** substitui isto — foi
  exatamente o que deixou passar os seis defeitos do `824bd4f`.

  ```bash
  ~/.claude/skills/atualizando-docs-manutencao/diff-guard.sh --repo <repo>
  ```

  Reprovou? Restaure o que sumiu. Se a remoção era intencional, `--forcar` libera
  registrando o que foi liberado. **Nunca contorne o guard editando/desativando
  ele.** Quem verifica não pode ser quem errou: o guard roda no Mac, no Claude
  Code, nunca no modelo local.
- **Relato de estado NÃO é estado. Verifique do Mac, sempre.** Medido em
  **10/09/2026**: o modelo relatou **"tudo de pé"** com o contêiner em `exited`. E
  **não foi falta de contexto** — era o `coder`, o default, com 98k de janela.
  É o mesmo princípio do `diff-guard` acima, aplicado ao **runtime**: quem verifica
  não pode ser quem errou. ⚠️ O sintoma é o pior possível — o relatório *parece*
  sucesso, e nada no texto dele denuncia a diferença.

  ⚠️ **E o dano não fica no serviço.** Quem declara "de pé" sem rodar `docker ps`
  também declara a task concluída sem rodar `git status`. Na mesma delegação
  sobraram, sem nada alarmar: o **rascunho** versionado no repo com a versão BOA
  só dentro da máquina, e o **clone espelho travado** — arquivo untracked copiado
  à mão para dentro dele bloqueia o `pull --ff-only`, o que congela **todos** os
  verbos do painel, não só os do serviço novo.

  **Portão de saída — rode do Mac antes de dar QUALQUER delegação por concluída.**
  Ele não exige que o modelo tenha entendido a tarefa; é sobre o estado, não sobre
  o relato:

  ```bash
  git status --porcelain   # VAZIO. Qualquer '??' = trabalho fora do versionamento
  git log --oneline -1     # tem de bater com o do clone/deploy de destino
  ```

  No homelab, o destino é o clone espelho do host, e o serviço tem estado próprio:

  ```bash
  ssh root@100.91.10.29 'zsh -ilc "cd /opt/homelab && git log --oneline -1"'
  ssh root@100.91.10.29 'pct exec 110 -- docker ps -a --format "{{.Names}}\t{{.State}}"'
  ```

  📌 Estas linhas pegam o que **nenhuma leitura do relatório pega** — e foram
  exatamente as três coisas que ficaram para trás na delegação de 08/09.
- Briefing > 40K tokens = recorte ruim. Pare e re-planeje (o `gen` também aborta).
- **Nunca desligue o service depois** — deixe para o Lucas via `anc_lin_off`/`make off`.
- Modelo: default `coder`. Use `--model qwen36` ou `--model qwen38` para tarefas que
  pedem reasoning explícito (mais lentos, ~40 tok/s, mas com cadeia de raciocínio).
  Entre os dois, `qwen38` é o modelo mais novo (ago/2026) com throughput equivalente.
- **`qwen36`/`qwen38` no `gen` de tarefa longa: suba `ANC_MAX_TOKENS`.** Modelos com
  reasoning explícito gastam o orçamento no canal `reasoning_content`, que não é o
  `content`. Medido: o `qwen38` consumiu os 8192 tokens pensando e devolveu
  `content` vazio. O `gen` agora **aborta** (`finish_reason=length` ou content
  vazio) em vez de devolver string vazia com exit 0 — mas o teto continua seu.
- `--model gemma4`: **80 tok/s medidos** (quase igual ao `coder`, dobro do que o
  threshold sugeria). Foi o modelo do `824bd4f`, mas com briefing em modo aditivo
  preservou todos os 5 tokens críticos e o doc cresceu. O `coder` ainda é o único
  que passa limpo no teste de modo aditivo — mantenha-o como default. Tabela de
  perfis medidos em "Perfis medidos" em delegation.md.
- `--model flint`: **86,6 tok/s**, ctx 128K, o melhor agente no opencode (6/6 no
  benchmark agêntico, TUNING.md §20). **Não** passou pelo teste de modo aditivo:
  para arquivo existente, o `coder` continua sendo o default. Separa
  `reasoning_content` como o `qwen38`, então no `gen` longo vale a mesma regra do
  `ANC_MAX_TOKENS`. Sem visão (nenhum preset tem `--mmproj`).
- `--model colibri`: aceito, mas **não serve para delegação**. Sem tool calling
  nativo e com contexto de 8K (TUNING.md §17).
- Presets válidos: `PRESETS=(...)` no `anc-delegate`, espelho do `bin/lmswitch`.
  Ao criar um preset novo, atualize os dois; o `make check-presets` falha se
  divergirem. `--model` desconhecido aborta antes de qualquer SSH ou WoL.
- **`--model` é preferência, não garantia.** Se já houver `llama-*`/`colibri-*`
  ativo, o helper **não troca** (`ensure_model()`, `anc-delegate:72`, loga `Service
  ativo: <s> (não troco)` e um AVISO se não for o que você pediu). Confirme com
  `anc-delegate health` qual modelo está realmente no ar — não presuma pelo que
  você pediu na linha de comando.
- Se o `anc-delegate` reportar que a `:1234` caiu durante o trabalho, pode ser
  corte térmico do `gpu-guard` (watchdog parou o service por temperatura
  sustentada). Pare e reporte — não retente.
- **Permissões no `iter`:** o `local-claude` roda em `acceptEdits` (o modo auto não funciona com servidor
  local: a checagem dele roda no servidor da Anthropic, e em 15/11 recusou 5 escritas e 4 comandos e encerrou
  o turno). O agente edita dentro do `--cwd`; fora dele, é recusado. Bash: só a lista `ALLOWED_TOOLS` do
  helper (executores de teste e git de leitura). Precisa de outro comando? `ANC_ALLOWED_TOOLS='Bash(make
  check:*);Bash(git diff:*)'`. Relatório pedido no briefing tem de ir **dentro** do `--cwd`.
- O Ancalagon não tem Git, MCP, nem memória entre conversas. Tudo que ele precisa
  saber vai no briefing. Ver anti-padrões em delegation.md.
