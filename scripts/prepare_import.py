"""Bereitet die Rohdaten aus data/ für den Import in die SynLet-Datenbank (Oracle) auf.

Liest die BioGRID-, OMA- und SNAP-Dateien (die .gz-Dateien direkt, ohne Entpacken),
normalisiert mehrwertige Felder und schreibt pro Tabelle eine CSV nach build/.
Danach lädt scripts/load_oracle.sh diese CSVs mit SQL*Loader (Steuerdateien in sql/load/).

Übernommen werden drei genetische Interaktionstypen (siehe GI_SYSTEMS): Synthetic
Lethality aus tab3 und MITAB, Synthetic Growth Defect und Negative Genetic aus MITAB.
Orthologie wird über Entrez-IDs verknüpft; OMA-Proteine ohne Entrez-ID fallen weg.
Jedes Gen bekommt einen eigenen Schlüssel gene_id; die Entrez-ID steht als eindeutige Spalte
in gene. Alle weiteren IDs (Symbol, BioGRID-ID, Systematic Name, Synonyme) stehen in gene_identifier.

Aufruf aus dem Repo-Ordner (nur Python-Standardbibliothek, Python >= 3.8):
    python3 scripts/prepare_import.py
"""
import csv
import gzip
import re
import sys
from decimal import Decimal, InvalidOperation
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
OUT = ROOT / "build"

HUMAN, MOUSE, YEAST = 9606, 10090, 559292
ORGANISMS = {HUMAN, MOUSE, YEAST}

# Genetische Interaktionstypen: PSI-MI-Code -> system_id (wie in sql/schema.sql).
# 1 = Zelle stirbt, 2 = wächst schlechter, 3 = schwächer als aus den Einzeleffekten erwartet.
GI_SYSTEMS = {"MI:2370": 1, "MI:2369": 2, "MI:2373": 3}
SL_SYSTEM = GI_SYSTEMS["MI:2370"]

# data_source-IDs wie in sql/schema.sql
TAB3 = "BIOGRID-SYSTEM-Synthetic_Lethality-5.0.263.tab3.txt.gz"
MITAB = {
    2: "BIOGRID-ORGANISM-Homo_sapiens-4.4.225.mitab.txt.gz",
    3: "BIOGRID-ORGANISM-Mus_musculus-4.4.225.mitab.txt.gz",
    4: "BIOGRID-ORGANISM-Saccharomyces_cerevisiae_S288c-4.4.225.mitab.txt.gz",
}
OMA_FILES = {  # Datei -> Organismus der zweiten Spalte (die erste ist immer der Mensch)
    "OMA-Pairs_HUMAN-MOUSE_EntrezGene.csv": MOUSE,
    "OMA-Pairs_HUMAN-YEAST_EntrezGene.csv": YEAST,
}
ESS_FILE = "G-HumanEssential.tsv"

AUTHOR_RE = re.compile(r"^(.*?)\s*\((\d{4})[a-z]?\)$")

# ---------------------------------------------------------------- Sammelstrukturen
genes = {}          # entrez_id -> {"tax", "symbol"}  (intern über die Entrez-ID gesammelt)
identifiers = set() # (entrez_id, id_type, id_value)
publications = {}   # pubmed_id -> (first_author, pub_year)
interactions = {}   # interaction_id -> Zeile
orthology = set()   # (human_entrez, model_entrez)
essentiality = {}   # entrez_id -> bool
evidence = set()    # (entrez_id, pubmed_id)
warnings = []


def val(x):
    """BioGRID schreibt '-' für fehlende Werte."""
    x = (x or "").strip()
    return None if x in ("", "-") else x


def score(x):
    """Score als Dezimalzahl ohne Exponent, gerundet auf 9 Stellen (passt in NUMBER(12, 9))."""
    x = val(x)
    if x is None:
        return None
    try:
        d = round(Decimal(x), 9)
    except InvalidOperation:
        warnings.append(f"Score {x!r} ist keine Zahl, wird NULL")
        return None
    text = format(d, "f").rstrip("0").rstrip(".")
    return "0" if text in ("", "-0") else text


def split(x):
    x = val(x)
    return [] if x is None else [p for p in x.split("|") if p and p != "-"]


def add_gene(entrez, tax, symbol=None):
    """Legt ein Gen an oder ergänzt das Symbol (frühere Quelle gewinnt)."""
    entrez, tax = int(entrez), int(tax)
    g = genes.get(entrez)
    if g is None:
        genes[entrez] = {"tax": tax, "symbol": symbol}
        return
    if g["tax"] != tax:
        warnings.append(f"Gen {entrez}: Organismus {g['tax']} vs. {tax}, behalte {g['tax']}")
    if g["symbol"] is None and symbol is not None:
        g["symbol"] = symbol


def add_id(entrez, id_type, value):
    if value is not None:
        identifiers.add((int(entrez), id_type, value))


def add_publication(pmid, author=None, year=None):
    pmid = int(pmid)
    old = publications.get(pmid)
    if old is None or (old[0] is None and author is not None):
        publications[pmid] = (author, year)
    return pmid


def parse_author(text):
    text = val(text)
    if text is None:
        return None, None
    text = text.strip('"')
    m = AUTHOR_RE.match(text)
    return (m.group(1), int(m.group(2))) if m else (text, None)


# ---------------------------------------------------------------- BioGRID tab3 (5.0.263)
def read_tab3():
    path = DATA / "synlethality" / TAB3
    skipped = 0
    with gzip.open(path, "rt", newline="", encoding="utf-8") as f:
        reader = csv.reader(f, delimiter="\t", quoting=csv.QUOTE_NONE)
        next(reader)
        for c in reader:
            tax_a, tax_b = int(c[15]), int(c[16])
            if tax_a not in ORGANISMS or tax_b not in ORGANISMS:
                skipped += 1
                continue
            for i, tax in ((0, tax_a), (1, tax_b)):
                entrez = int(c[1 + i])
                add_gene(entrez, tax, val(c[7 + i]))
                add_id(entrez, "BIOGRID", val(c[3 + i]))
                add_id(entrez, "SYSTEMATIC_NAME", val(c[5 + i]))
                for s in split(c[9 + i]):
                    add_id(entrez, "SYNONYM", s)

            pmid = None
            src = val(c[14])
            if src and src.upper().startswith("PUBMED:"):
                author, year = parse_author(c[13])
                pmid = add_publication(src.split(":", 1)[1], author, year)
            iid = int(c[0])
            interactions[iid] = {
                "interaction_id": iid, "gene_a_id": int(c[1]), "gene_b_id": int(c[2]),
                "system_id": SL_SYSTEM, "pubmed_id": pmid, "source_id": 1,
                "throughput": val(c[17]), "score": score(c[18]),
                "qualifications": val(c[20]), "source_database": val(c[22]),
            }
    print(f"tab3: {len(interactions)} SL-Interaktionen übernommen, {skipped} anderer Organismen übersprungen")


# ---------------------------------------------------------------- BioGRID MITAB (4.4.225)
def mitab_entrez(field):
    v = val(field)
    if v and v.startswith("entrez gene/locuslink:"):
        tail = v.split(":", 1)[1]
        return int(tail) if tail.isdigit() else None
    return None


def mitab_alt_ids(field):
    """BioGRID-ID und offizielles Symbol aus der Alt-IDs-Spalte."""
    biogrid = symbol = None
    for part in split(field):
        db, _, ident = part.partition(":")
        if db == "biogrid" and ident.isdigit():
            biogrid = ident
        elif db == "entrez gene/locuslink" and symbol is None:
            symbol = ident
    return biogrid, symbol


def mitab_system(field):
    """PSI-MI-Code aus Spalte 12, z. B. psi-mi:"MI:2370"(synthetic lethality (sensu biogrid))."""
    for code in GI_SYSTEMS:
        if f'"{code}"' in field:
            return code
    return None


def read_mitab(source_id, filename):
    path = DATA / "synlethality" / filename
    new = {code: 0 for code in GI_SYSTEMS}
    rows = 0
    with gzip.open(path, "rt", newline="", encoding="utf-8") as f:
        reader = csv.reader(f, delimiter="\t", quoting=csv.QUOTE_NONE)
        next(reader)
        for c in reader:
            rows += 1
            taxes = []
            for i in (0, 1):
                tax = val(c[9 + i])
                taxes.append(int(tax.split(":", 1)[1]) if tax and tax.startswith("taxid:") else None)
            entrez = [mitab_entrez(c[0]), mitab_entrez(c[1])]
            # Geninfos aller Interaktoren unserer Organismen (liefert Symbole für Orthologe)
            for i in (0, 1):
                if entrez[i] is None or taxes[i] not in ORGANISMS:
                    continue
                biogrid, symbol = mitab_alt_ids(c[2 + i])
                add_gene(entrez[i], taxes[i], symbol)
                add_id(entrez[i], "BIOGRID", biogrid)

            code = mitab_system(c[11])
            if code is None or None in entrez or not all(t in ORGANISMS for t in taxes):
                continue
            iid_field = val(c[13]) or ""
            if not iid_field.startswith("biogrid:"):
                continue
            iid = int(iid_field.split(":", 1)[1])
            if iid in interactions:          # tab3 bzw. eine frühere MITAB-Datei hat Vorrang
                continue
            pmid = None
            for pub in split(c[8]):
                if pub.startswith("pubmed:") and pub[7:].isdigit():
                    author, year = parse_author(c[7])
                    pmid = add_publication(pub[7:], author, year)
                    break
            conf = val(c[14])
            sc = score(conf[6:]) if conf and conf.startswith("score:") else None
            interactions[iid] = {
                "interaction_id": iid, "gene_a_id": entrez[0], "gene_b_id": entrez[1],
                "system_id": GI_SYSTEMS[code], "pubmed_id": pmid, "source_id": source_id,
                "throughput": None, "score": sc, "qualifications": None,
                "source_database": "BIOGRID",
            }
            new[code] += 1
    added = ", ".join(f"{k} {v}" for k, v in new.items())
    print(f"MITAB {filename}: {rows} Zeilen gelesen, neu übernommen: {added}")


# ---------------------------------------------------------------- OMA (nur Entrez-Spalten)
def read_oma(filename, model_tax):
    path = DATA / "orthology" / filename
    n = skipped = 0
    with open(path, newline="", encoding="utf-8") as f:
        for r in csv.DictReader(f):
            n += 1
            human, model = r["EntrezGene_1"].strip(), r["EntrezGene_2"].strip()
            if not human or not model:   # ohne Entrez-ID auf einer Seite nicht verknüpfbar
                skipped += 1
                continue
            add_gene(human, HUMAN)
            add_gene(model, model_tax)
            orthology.add((int(human), int(model)))   # mehrere Isoformen -> ein Genpaar
    print(f"OMA {filename}: {n} Paare gelesen, {skipped} ohne Entrez-ID übersprungen")


# ---------------------------------------------------------------- SNAP Essentiality
def read_essentiality():
    path = DATA / "essentiality" / ESS_FILE
    with open(path, newline="", encoding="utf-8") as f:
        reader = csv.reader(f, delimiter="\t")
        next(reader)
        for c in reader:
            if not c or not c[0].strip().isdigit():
                continue
            entrez = int(c[0])
            add_gene(entrez, HUMAN)
            essentiality[entrez] = c[1].strip().lower() == "essential"
            for src in c[2].split(","):
                src = src.strip()
                if src.upper().startswith("PMID:") and src[5:].isdigit():
                    evidence.add((entrez, add_publication(src[5:])))
    print(f"SNAP: {len(essentiality)} Gene, davon {sum(essentiality.values())} essentiell")


# ---------------------------------------------------------------- CSV-Ausgabe
def write(name, header, rows):
    OUT.mkdir(exist_ok=True)
    with open(OUT / f"{name}.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(header)
        count = 0
        for row in rows:
            w.writerow(["" if v is None else v for v in row])
            count += 1
    print(f"  build/{name}.csv: {count} Zeilen")


def main():
    read_tab3()
    for sid, filename in MITAB.items():
        read_mitab(sid, filename)
    for filename, tax in OMA_FILES.items():
        read_oma(filename, tax)
    read_essentiality()

    # eigener Schlüssel gene_id: fortlaufend, nach Entrez-ID sortiert
    gid = {entrez: i for i, entrez in enumerate(sorted(genes), start=1)}
    for entrez, g in genes.items():
        add_id(entrez, "SYMBOL", g["symbol"])

    print("Schreibe CSVs:")
    write("gene", ["gene_id", "entrez_id", "tax_id"], ((gid[e], e, g["tax"]) for e, g in sorted(genes.items())))
    write("gene_identifier", ["gene_id", "id_type", "id_value"],
          sorted((gid[e], t, v) for e, t, v in identifiers))
    write("publication", ["pubmed_id", "first_author", "pub_year"],
          ((p, a, y) for p, (a, y) in sorted(publications.items())))
    cols = ["interaction_id", "gene_a_id", "gene_b_id", "system_id", "pubmed_id", "source_id",
            "throughput", "score", "qualifications", "source_database"]
    rows = []
    for _, r in sorted(interactions.items()):
        r = dict(r, gene_a_id=gid[r["gene_a_id"]], gene_b_id=gid[r["gene_b_id"]])
        rows.append([r[k] for k in cols])
    write("interaction", cols, rows)
    write("orthology", ["human_gene_id", "model_gene_id"],
          sorted((gid[h], gid[m]) for h, m in orthology))
    write("essentiality", ["gene_id", "is_essential"],
          ((gid[e], 1 if v else 0) for e, v in sorted(essentiality.items())))
    write("essentiality_evidence", ["gene_id", "pubmed_id"], sorted((gid[e], p) for e, p in evidence))

    if warnings:
        print(f"{len(warnings)} Warnungen, z. B.:", *warnings[:5], sep="\n  ")
    return 0


if __name__ == "__main__":
    sys.exit(main())
