#!/usr/bin/env python3
"""
Extrai artigos publicados em periódicos de um currículo Lattes (HTML salvo)
e grava em SQLite.

Uso:
    pip install beautifulsoup4
    python lattes_scraper.py cv1.html cv2.html --db lattes.db
    python lattes_scraper.py cv.html --url http://lattes.cnpq.br/1234567890123456

Como obter o HTML: abra o currículo no navegador, espere carregar tudo e use
Ctrl+S ("Página da Web, somente HTML"). Baixar via requests costuma esbarrar
no captcha do CNPq, por isso o script trabalha com arquivos locais.

Estratégia de parsing (cobre currículos novos e antigos):
  1. Currículos novos: cada artigo está em <div class="artigo-completo"> e traz
     <span class="informacao-artigo" data-tipo-ordenacao="ano|doi|issn|jcr">.
  2. Currículos antigos / sem esses spans: cai para regex em cima do texto da
     citação (ano, ISSN, DOI, revista).
  3. Se não achar nenhum div.artigo-completo, procura a seção
     "Artigos completos publicados em periódicos" pelo texto.
"""
import argparse
import re
import sqlite3
import sys
from pathlib import Path

from bs4 import BeautifulSoup

SCHEMA = """
CREATE TABLE IF NOT EXISTS pesquisador (
    lattes_id  TEXT PRIMARY KEY,   -- 16 dígitos (pode ser NULL-like '' se não informado)
    nome       TEXT,
    arquivo    TEXT
);
CREATE TABLE IF NOT EXISTS artigo (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    lattes_id   TEXT NOT NULL REFERENCES pesquisador(lattes_id),
    titulo      TEXT,
    autores     TEXT,
    periodico   TEXT,              -- nome extraído do texto (heurístico)
    issn        TEXT,              -- formato XXXX-XXXX: chave para casar com o SJR
    ano         INTEGER,
    doi         TEXT,
    secao       TEXT,              -- seção do Lattes onde o item aparece
    citacao_raw TEXT,              -- texto original, para conferência
    UNIQUE (lattes_id, titulo, ano, secao)
);
CREATE INDEX IF NOT EXISTS idx_artigo_issn ON artigo(issn);
CREATE INDEX IF NOT EXISTS idx_artigo_ano  ON artigo(ano);
"""

HEADINGS_OK = ("artigos completos publicados em periódicos",)
HEADINGS_STOP = ("artigos aceitos para publicação",)

RE_ISSN = re.compile(r"\b(\d{4})-?(\d{3}[\dXx])\b")
RE_DOI = re.compile(r"\b(10\.\d{4,9}/[^\s\"<>]+)", re.I)
RE_ANO = re.compile(r"\b(19[5-9]\d|20[0-4]\d)\b")
RE_FIM_TITULO = re.compile(r",\s*(?:v\.|n\.|p\.|ed\.|\d{4}\b)")


def norm(s: str) -> str:
    return re.sub(r"\s+", " ", s or "").strip()


def lattes_id_from_url(url: str) -> str:
    m = re.search(r"(\d{16})", url or "")
    return m.group(1) if m else ""


def fmt_issn(raw: str) -> str:
    m = RE_ISSN.search(raw or "")
    return f"{m.group(1)}-{m.group(2).upper()}" if m else ""


def read_html(path: Path) -> BeautifulSoup:
    # Lattes antigo costuma ser ISO-8859-1; passar bytes deixa o bs4 detectar
    return BeautifulSoup(path.read_bytes(), "html.parser")


def get_nome(soup: BeautifulSoup) -> str:
    for sel in ("h2.nome", "div.nome", "h2"):
        el = soup.select_one(sel)
        if el and norm(el.get_text()):
            return norm(el.get_text())
    if soup.title:
        return norm(soup.title.get_text().split("(")[0])
    return ""


def heading_of(div) -> str:
    """Último título de subseção anterior ao artigo, em minúsculas."""
    h = div.find_previous(
        lambda t: t.name in ("b", "h1", "div")
        and norm(t.get_text()).lower().startswith(HEADINGS_OK + HEADINGS_STOP)
        and len(norm(t.get_text())) < 80
    )
    return norm(h.get_text()).lower() if h else ""


SECAO_PERIODICOS = "Artigos completos publicados em periódicos"


def find_article_blocks(soup: BeautifulSoup, todas_secoes: bool = False):
    """Retorna lista de (nome_da_secao, bloco_html)."""
    out = []

    # Layout novo: div.artigo-completo
    for b in soup.select("div.artigo-completo"):
        h = heading_of(b)
        if h.startswith(HEADINGS_STOP):
            continue
        out.append((SECAO_PERIODICOS, b))

    # Layout antigo: títulos em div.cita-artigos e itens em span.transform
    # (dentro de "Produção bibliográfica")
    ancora = soup.find("a", attrs={"name": "ProducaoBibliografica"})
    wrapper = ancora.find_parent("div", class_="title-wrapper") if ancora else None
    if wrapper is not None:
        ativo, secao = False, ""
        for el in wrapper.select("div.inst_back, div.cita-artigos, span.transform"):
            cls = el.get("class") or []
            if "inst_back" in cls:
                ativo = norm(el.get_text()).lower().startswith("produção bibliográfica")
            elif "cita-artigos" in cls:
                secao = norm(el.get_text())
            elif ativo and "transform" in cls:
                eh_periodico = secao.lower().startswith(HEADINGS_OK)
                ja_pego = any(b is el for _, b in out)
                if (eh_periodico or todas_secoes) and not ja_pego:
                    out.append((secao or "Produção bibliográfica", el))

    if out:
        return out

    # Último recurso: procura o título da seção pelo texto
    start = soup.find(
        lambda t: t.name in ("b", "h1", "div")
        and norm(t.get_text()).lower().startswith(HEADINGS_OK)
        and len(norm(t.get_text())) < 80
    )
    if not start:
        return out
    for el in start.find_all_next("div"):
        txt = norm(el.get_text()).lower()
        if txt.startswith(HEADINGS_STOP) and len(txt) < 80:
            break
        cls = el.get("class") or []
        if "layout-cell-pad-5" in cls and RE_ANO.search(txt) and len(txt) > 40:
            if not el.find("div", class_="layout-cell-pad-5"):
                out.append((SECAO_PERIODICOS, el))
    return out


def span_val(block, tipo: str) -> str:
    el = block.find("span", attrs={"data-tipo-ordenacao": tipo})
    return norm(el.get_text()) if el else ""


def parse_block(block) -> dict:
    # texto da citação sem os spans de metadados
    clone = BeautifulSoup(str(block), "html.parser")
    for s in clone.select("span.informacao-artigo, sup, .cita-artigos, img"):
        s.decompose()
    for s in clone.find_all("span", attrs={"data-tipo-ordenacao": True}):
        if s.get("data-tipo-ordenacao") != "autores":
            s.decompose()
    texto = norm(clone.get_text(" "))
    texto = re.sub(r"^\d+\.\s*", "", texto)  # numeração "1."

    ano = span_val(block, "ano")
    doi = span_val(block, "doi")
    issn = fmt_issn(span_val(block, "issn"))

    # --- fallbacks por regex ---
    full_text = norm(block.get_text(" "))
    if not issn:
        # link/atributo com issn= ou texto "ISSN: 1234-5678"
        m = re.search(r"issn\D{0,5}(\d{4}-?\d{3}[\dXx])", str(block), re.I)
        issn = fmt_issn(m.group(1)) if m else ""
    if not doi:
        m = RE_DOI.search(str(block))
        doi = m.group(1).rstrip(".,;)") if m else ""
    if not ano:
        anos = RE_ANO.findall(texto)
        ano = anos[-1] if anos else ""

    # --- autores / título / periódico (heurístico; ISSN é a chave confiável) ---
    autores, titulo, periodico = "", "", ""
    # Lattes separa autores do título por " . " ou por ". " logo após a inicial ("S.. Título")
    partes = re.split(r"\s\.\s|(?<=\.)\.\s", texto, maxsplit=1)
    if len(partes) == 2:
        autores, resto = partes
    else:
        resto = texto
    m = RE_FIM_TITULO.search(resto)
    antes = resto[: m.start()] if m else resto.rstrip(". ")
    # "Título. Revista" -> separa no último ". " seguido de maiúscula
    cortes = [x.start() for x in re.finditer(r"\.\s+(?=[A-ZÀ-Ý])", antes)]
    if cortes:
        c = cortes[-1]
        titulo, periodico = antes[:c].strip(), antes[c + 1 :].strip()
    else:
        titulo = antes.strip()

    return {
        "titulo": titulo,
        "autores": autores,
        "periodico": periodico.rstrip("."),
        "issn": issn,
        "ano": int(ano) if str(ano).isdigit() else None,
        "doi": doi,
        "citacao_raw": texto,
    }


def process_file(path: Path, conn: sqlite3.Connection, url: str = "", todas_secoes: bool = False) -> int:
    soup = read_html(path)
    lid = lattes_id_from_url(url) or lattes_id_from_url(str(soup)[:5000]) or path.stem
    conn.execute(
        "INSERT OR REPLACE INTO pesquisador VALUES (?,?,?)",
        (lid, get_nome(soup), path.name),
    )
    n = 0
    for secao, b in find_article_blocks(soup, todas_secoes):
        a = parse_block(b)
        if not a["titulo"] and not a["citacao_raw"]:
            continue
        cur = conn.execute(
            """INSERT OR IGNORE INTO artigo
               (lattes_id,titulo,autores,periodico,issn,ano,doi,secao,citacao_raw)
               VALUES (?,?,?,?,?,?,?,?,?)""",
            (lid, a["titulo"], a["autores"], a["periodico"], a["issn"],
             a["ano"], a["doi"], secao, a["citacao_raw"]),
        )
        n += cur.rowcount
    conn.commit()
    return n


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("html", nargs="+", type=Path)
    ap.add_argument("--db", default="lattes.db")
    ap.add_argument("--url", default="", help="link do Lattes (para guardar o ID)")
    ap.add_argument("--todas-secoes", action="store_true",
                    help="inclui também jornais/revistas, anais etc. da Produção bibliográfica "
                         "(para currículos em que o docente não cadastrou 'Artigos em periódicos')")
    args = ap.parse_args()

    conn = sqlite3.connect(args.db)
    conn.executescript(SCHEMA)
    for p in args.html:
        n = process_file(p, conn, args.url, args.todas_secoes)
        sem_issn = conn.execute(
            "SELECT COUNT(*) FROM artigo WHERE issn='' AND lattes_id IN "
            "(SELECT lattes_id FROM pesquisador WHERE arquivo=?)", (p.name,)
        ).fetchone()[0]
        print(f"{p.name}: {n} artigos inseridos ({sem_issn} sem ISSN)")
        if n == 0:
            print("  ! nenhum artigo em periódicos encontrado. Pode ser que o docente não tenha "
                  "essa seção no Lattes; rode com --todas-secoes para ver o que existe.",
                  file=sys.stderr)
    conn.close()


if __name__ == "__main__":
    main()
