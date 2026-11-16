# Questionário: taxa de acerto dos modelos locais em prova de múltipla escolha

[`run.py`](run.py) mede quantas questões um modelo local acerta numa prova com gabarito. As questões
**não ficam no repo**: o script lê uma nota do Obsidian na hora (formato no docstring do `run.py`: `## Qn`,
enunciado, alternativas com `✅` na correta, `![[prints/Qnn.png]]`).

## Por que o resultado é confiável

- O modelo é chamado **pela API, sem ferramentas**: ele não tem como abrir a nota com o gabarito. (Nos
  clientes com ferramentas — opencode, `local-claude` — o vault está acessível e as respostas estão lá.)
- O prompt **não leva** as marcas `✅`/`❌` nem a linha `**Tema:**` (que resume a resposta), nem o print de
  feedback.
- O modelo devolve o **texto** da alternativa; o script casa por similaridade (`SIMILARIDADE_MINIMA`). Os
  modos com e sem imagem são corrigidos do mesmo jeito (os prints não têm letras).
- Várias rodadas: uma rodada só não separa acerto de sorte.

## Uso

```bash
N=".../Questionário/Questionario-ML-BigData-2026-10-18-Enunciados.md"
python3 benchmarks/questionario/run.py --nota "$N" --modo texto --modelo flint --rodadas 3
python3 benchmarks/questionario/run.py --nota "$N" --modo imagem --modelo gemma4 --visao gemma4 --rodadas 2
python3 benchmarks/questionario/run.py --nota "$N" --modo transcrito --modelo flint --visao gemma4 --rodadas 3
# visão no Mac (gla up visao), resposta no Ancalagon:
python3 benchmarks/questionario/run.py --nota "$N" --modo transcrito --modelo flint --visao visao \
    --url-visao http://127.0.0.1:1235/v1 --rodadas 3
# A/B de prompt: --sistema <arquivo>; só algumas questões: --so Q11,Q18; resultados: --saida x.json
```

`--saida` grava enunciados e respostas: mantenha fora do repo.

## Resultados — Questionário ML e Big Data (20 questões, 2026-11-15)

| Caminho | Acerto | Rodadas | Tempo |
|---|---|---|---|
| `flint`, texto | 19/20 (95%) | 3 | ~7 s/questão |
| `gemma4`, direto do print | 19/20 (95%) | 2 | ~15 s/questão |
| `gemma4` transcreve → `flint` responde | 19/20 (95%) | 3 | transcrição ~40 s/print |
| `flint`, texto, com [`estrategia.txt`](estrategia.txt) | **20/20 (100%)** | 3 | ~6 s/questão |

Erro sempre na **Q18**, e sempre na mesma alternativa ("comitê interdisciplinar antes de qualquer aquisição"
em vez de "implementar a plataforma de Big Data"): é a mesma armadilha em que o Claude Code caiu na prova
real. A leitura da imagem não perde nada; o limite está no raciocínio dessa questão.

O [`estrategia.txt`](estrategia.txt) é um método genérico de leitura (achar o comando, cobrir todas as exigências,
padrões de distratora), sem citar nenhuma questão. Com ele, o `flint` acertou a Q18 nas 3 rodadas **e não perdeu
nenhuma** — inclusive a Q16, cuja correta é "governança de dados" (o teste de correção exagerada).

**Cuidado ao "otimizar":** as dicas de prova anotadas no vault foram tiradas *depois* do gabarito desta
prova. Um prompt que as usa e acerta 20/20 aqui mede pouco. Valide qualquer prompt novo num questionário
que o modelo não viu.
