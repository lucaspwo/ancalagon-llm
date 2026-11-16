#!/usr/bin/env python3
"""Taxa de acerto de modelos locais num questionário de múltipla escolha com gabarito.

As questões NÃO ficam no repo: são lidas de uma nota do Obsidian no formato

    ## Q1
    **Tema:** ...                       (descartado: resume a resposta)
    <enunciado>
    - alternativa
    - ✅ alternativa correta           (✅ = gabarito; ❌ = marcada por engano — ambos tirados do prompt)
    ![[prints/Q01.png]]                 (print da questão, usado no modo imagem)

O modelo é chamado pela API (sem ferramentas), então não tem como ler a nota com o gabarito.
Ele devolve o TEXTO da alternativa escolhida; o script casa com as alternativas por similaridade,
o que corrige do mesmo jeito os modos com texto e com imagem (o print não tem letras).

Modos:
  texto       enunciado transcrito -> modelo (teto: sem erro de leitura)
  imagem      print -> modelo com visão (gemma4 no Ancalagon, visao no Glaurung)
  transcrito  print -> modelo com visão transcreve -> modelo de texto responde

Uso:
  run.py --nota <Enunciados.md> --modo texto --modelo flint [--rodadas 3] [--saida resultados.json]
  run.py --nota <...> --modo transcrito --modelo flint --visao gemma4
"""

from __future__ import annotations

import argparse
import base64
import difflib
import json
import re
import sys
import time
import unicodedata
import urllib.request
from pathlib import Path

URL_PADRAO = "http://127.0.0.1:8090/v1"  # gateway local do ancalagon-llm: troca de preset sozinho
TIMEOUT_S = 900
MAX_TOKENS = 16_384  # o flint raciocina em reasoning_content; o teto vale para os dois canais
# Abaixo disto, a resposta não parece com nenhuma alternativa: conta como erro de formato, não chute
SIMILARIDADE_MINIMA = 0.45

SISTEMA = """Você responde questões de múltipla escolha de uma prova universitária.
Leia o enunciado e as alternativas e escolha a ÚNICA correta.
Responda SOMENTE com JSON: {"resposta": "<texto da alternativa escolhida, copiado>", "motivo": "<uma frase>"}"""

SISTEMA_TRANSCRICAO = """Transcreva a questão desta imagem, sem responder.
Copie o enunciado inteiro e depois cada alternativa numa linha começando com "- ", na ordem da tela.
Não acrescente nada."""


def normalizar(texto: str) -> str:
    sem_acento = unicodedata.normalize("NFKD", texto).encode("ascii", "ignore").decode()
    return re.sub(r"\s+", " ", re.sub(r"[^\w\s]", " ", sem_acento)).strip().lower()


def ler_questoes(nota: Path) -> list[dict]:
    texto = nota.read_text(encoding="utf-8")
    blocos = re.split(r"^## (Q\d+)\s*$", texto, flags=re.M)
    questoes = []
    for i in range(1, len(blocos), 2):
        qid, corpo = blocos[i], blocos[i + 1].split("\n---")[0]
        enunciado, alternativas, correta, imagem = [], [], None, None
        for linha in corpo.splitlines():
            s = linha.strip()
            if s.startswith("**Tema:**") or not s:
                continue
            m = re.match(r"!\[\[(.+?)\]\]", s)
            if m:
                imagem = imagem or m.group(1)
                continue
            if s.startswith("- "):
                alt = s[2:].strip()
                if alt.startswith("✅"):
                    correta = len(alternativas)
                alternativas.append(re.sub(r"^[✅❌]\s*", "", alt))
            elif not alternativas:
                enunciado.append(s)
        if correta is None or len(alternativas) < 2:
            raise SystemExit(f"{qid}: sem gabarito (✅) ou com menos de 2 alternativas — confira a nota")
        questoes.append({"id": qid, "enunciado": "\n".join(enunciado), "alternativas": alternativas,
                         "correta": correta, "imagem": imagem})
    return questoes


def pedir(url: str, modelo: str, sistema: str, conteudo, temperatura: float) -> tuple[str, dict]:
    corpo = json.dumps({
        "model": modelo, "temperature": temperatura, "max_tokens": MAX_TOKENS, "stream": False,
        "messages": [{"role": "system", "content": sistema}, {"role": "user", "content": conteudo}],
    }).encode()
    req = urllib.request.Request(f"{url}/chat/completions", corpo, {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=TIMEOUT_S) as r:
        dados = json.load(r)
    escolha = dados["choices"][0]
    if escolha.get("finish_reason") == "length":
        raise RuntimeError(f"truncado em {MAX_TOKENS} tokens")
    return (escolha["message"].get("content") or ""), dados.get("usage", {})


def imagem_url(caminho: Path) -> dict:
    b64 = base64.b64encode(caminho.read_bytes()).decode()
    return {"type": "image_url", "image_url": {"url": f"data:image/png;base64,{b64}"}}


def extrair_resposta(bruto: str) -> str:
    m = re.search(r"\{.*\}", bruto, re.S)
    if m:
        try:
            return str(json.loads(m.group(0)).get("resposta", ""))
        except json.JSONDecodeError:
            pass
    return bruto.strip()


def casar(resposta: str, alternativas: list[str]) -> tuple[int | None, float]:
    alvo = normalizar(resposta)
    notas = [difflib.SequenceMatcher(None, alvo, normalizar(a)).ratio() for a in alternativas]
    melhor = max(range(len(notas)), key=notas.__getitem__)
    return (melhor if notas[melhor] >= SIMILARIDADE_MINIMA else None), notas[melhor]


def montar_texto(q: dict, transcricao: str | None = None) -> str:
    if transcricao is not None:
        return transcricao
    alts = "\n".join(f"- {a}" for a in q["alternativas"])
    return f"{q['enunciado']}\n\nAlternativas:\n{alts}"


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("--nota", type=Path, required=True)
    p.add_argument("--modo", choices=("texto", "imagem", "transcrito"), required=True)
    p.add_argument("--modelo", required=True, help="modelo que responde (ex.: flint, coder, gemma4)")
    p.add_argument("--visao", default="gemma4", help="modelo com visão para os modos imagem/transcrito")
    p.add_argument("--url", default=URL_PADRAO)
    p.add_argument("--url-visao", help="servidor do modelo de visão, se for outro (ex.: http://127.0.0.1:1235/v1 do gla up visao)")
    p.add_argument("--so-transcrever", action="store_true", help="só transcreve (modo transcrito) e grava em --saida")
    p.add_argument("--transcricoes", type=Path, help="reaproveita as transcrições de um --saida anterior")
    p.add_argument("--rodadas", type=int, default=1)
    p.add_argument("--temperatura", type=float, default=0.2)
    p.add_argument("--sistema", type=Path, help="arquivo com outro prompt de sistema (para A/B)")
    p.add_argument("--so", help="só estas questões, ex.: Q11,Q18")
    p.add_argument("--saida", type=Path)
    a = p.parse_args()

    questoes = ler_questoes(a.nota)
    if a.so:
        alvo = set(a.so.split(","))
        questoes = [q for q in questoes if q["id"] in alvo]
    sistema = a.sistema.read_text(encoding="utf-8") if a.sistema else SISTEMA
    pasta = a.nota.parent

    url_visao = a.url_visao or a.url
    transcricoes: dict[str, str] = {}
    if a.transcricoes:
        transcricoes = json.loads(a.transcricoes.read_text(encoding="utf-8"))["transcricoes"]
    elif a.modo == "transcrito":
        for q in questoes:
            t0 = time.time()
            texto, _ = pedir(url_visao, a.visao, SISTEMA_TRANSCRICAO, [imagem_url(pasta / q["imagem"])], 0.0)
            transcricoes[q["id"]] = texto
            print(f"  transcrito {q['id']} ({time.time() - t0:.0f} s, {len(texto)} chars)", file=sys.stderr)

    if a.so_transcrever:
        if a.saida:
            a.saida.write_text(json.dumps({"transcricoes": transcricoes}, ensure_ascii=False, indent=1), encoding="utf-8")
        print(f"transcritas {len(transcricoes)} questões")
        return 0

    resultados = []
    for rodada in range(1, a.rodadas + 1):
        acertos = 0
        for q in questoes:
            t0 = time.time()
            try:
                if a.modo == "imagem":
                    conteudo = [{"type": "text", "text": "Responda a questão da imagem."}, imagem_url(pasta / q["imagem"])]
                    bruto, uso = pedir(url_visao, a.visao, sistema, conteudo, a.temperatura)
                else:
                    bruto, uso = pedir(a.url, a.modelo, sistema, montar_texto(q, transcricoes.get(q["id"])), a.temperatura)
                escolha, sim = casar(extrair_resposta(bruto), q["alternativas"])
                erro = None
            except Exception as e:  # registra e segue: uma questão não derruba a rodada
                bruto, uso, escolha, sim, erro = "", {}, None, 0.0, f"{type(e).__name__}: {e}"
            certo = escolha == q["correta"]
            acertos += certo
            resultados.append({"rodada": rodada, "id": q["id"], "certo": certo, "escolha": escolha,
                               "correta": q["correta"], "similaridade": round(sim, 2), "erro": erro,
                               "segundos": round(time.time() - t0), "tokens": uso.get("completion_tokens"),
                               "resposta": bruto[-600:]})
            marca = "✓" if certo else ("?" if escolha is None else "✗")
            print(f"  r{rodada} {q['id']:>3} {marca} (sim {sim:.2f}, {time.time() - t0:.0f} s)"
                  + (f" ERRO {erro}" if erro else ""), file=sys.stderr)
        print(f"rodada {rodada}: {acertos}/{len(questoes)} ({100 * acertos / len(questoes):.0f}%)")

    if a.saida:
        a.saida.write_text(json.dumps({"args": {k: str(v) for k, v in vars(a).items()},
                                       "transcricoes": transcricoes, "resultados": resultados},
                                      ensure_ascii=False, indent=1), encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
