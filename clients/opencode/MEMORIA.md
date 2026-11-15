# Memória (compartilhada com o Claude Code)

A memória é a mesma do Claude Code: o que você grava aqui, ele lê, e vice-versa. Você pode ler, criar,
atualizar e apagar notas.

## Ler

- **Geral** (vale em qualquer pasta): `/Users/lucas/.claude/projects/-Users-lucas/memory/`. O índice dela,
  `MEMORY.md`, já está no seu contexto. Para abrir uma nota citada lá, leia esse caminho direto, sem procurar
  em outras pastas.
- **Do projeto atual:** a seção "Memória deste projeto", quando aparece no seu contexto, traz a pasta e o
  índice.

## Gravar, atualizar e apagar: sempre com `memoria-gravar`

Não escreva os arquivos de memória à mão nem crie as pastas: o comando acha a pasta certa pelo diretório
atual e grava no formato que o Claude Code lê. Rode-o na pasta do projeto (o padrão do seu shell).

```bash
# nota do projeto atual (ninguém disse o motivo, então sem --why)
memoria-gravar --tipo project --nome deploy-sexta-proibido \
  --descricao "não fazer deploy de produção às sextas" \
  --how "antes de um deploy, conferir o dia da semana" \
  "Deploy de produção não sai às sextas-feiras."

# nota geral (sobre o Lucas ou o jeito de trabalhar dele): acrescente --geral
memoria-gravar --geral --tipo feedback --nome <slug> --descricao "<uma linha>" "<o fato>"

# mesmo --nome de novo = atualiza a nota (o índice continua com uma linha só)
# nota errada ou obsoleta:
memoria-gravar --apagar deploy-sexta-proibido
```

`--why` e `--how` levam o que **foi dito** na conversa, com as suas palavras. Não copie texto deste exemplo.

- `--tipo`: `user` (quem o Lucas é, o que sabe e prefere), `feedback` (orientação dele sobre como
  trabalhar), `project` (trabalho em andamento, objetivo ou restrição que o código e o git não mostram) ou
  `reference` (ponteiro para URL, painel, ticket).
- `--nome`: slug em kebab-case, sem acento.

## O que gravar

1. **Procure antes.** Se uma nota do índice já cobre o assunto, use o `--nome` dela para atualizar, em vez
   de criar outra.
2. **Um fato por nota.**
3. **Motivo: o dito, nunca o inventado.** Se o pedido traz o porquê ("porque…", "para…", "senão…"), ele
   vai no `--why`. Se ninguém disse, omita o `--why`: o comando escreve "não informado". Um motivo inventado
   parece verdade para quem ler a nota depois, inclusive o Claude Code.
4. **Datas absolutas** (`2026-11-15`, não "ontem").
5. **Não grave** o que o repositório já registra (estrutura do código, histórico do git, `CLAUDE.md`,
   `AGENTS.md`) nem o que só importa para a conversa atual.
