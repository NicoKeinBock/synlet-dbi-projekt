---
title: "SynLet – Synthetisch letale Genpaare"
subtitle: "DBI-Projekt, HTL Leonding"
lang: de
---

# 1 Projektübersicht

| | |
|---|---|
| **Gruppe** | Klug, Kranebitter, Scheuringer, Ungerhofer |
| **Organismen** | *Mus musculus* (Hausmaus), *Saccharomyces cerevisiae* (Bierhefe), *Homo sapiens* (Mensch) |
| **DBMS** | Oracle ab 19c (getestet mit Oracle Database 23ai Free) |
| **Repository** | <https://github.com/NicoKeinBock/synlet-dbi-projekt> |

**Auftrag:** Eine Wissenschaftlerin aus der Krebsforschung hat eine Patientin mit einem mutierten Gen X. Sie möchte wissen, welche Gene mit X *synthetisch letal* sind. Wenn man ein solches Partnergen medikamentös hemmt, sterben nur die Krebszellen (dort ist X bereits defekt). Gesunde Zellen haben ein intaktes X und überleben.

Unsere Datenbank führt dafür drei Datenquellen zusammen und beantwortet die Frage mit einer einzigen Funktion: `synlet.sl_candidates('X')`. Neben Synthetic Lethality nutzt sie zwei schwächere genetische Interaktionstypen, Synthetic Growth Defect und Negative Genetic. Die Ergebnisse sind nach Stärke der Evidenz sortiert.

# 2 Fachlicher Hintergrund

- **Synthetische Letalität (SL):** Zwei Gene sind synthetisch letal, wenn die Zelle den Ausfall von jeweils einem der beiden überlebt, den gleichzeitigen Ausfall beider aber nicht. Die Gene können sich also gegenseitig ersetzen.
- **Schwächere genetische Interaktionen:** Bei *Synthetic Growth Defect* überlebt die Zelle den Ausfall beider Gene, wächst aber deutlich schlechter. Bei *Negative Genetic* ist der gemeinsame Effekt schlechter, als man aus den beiden Einzelausfällen erwarten würde. Beide zeigen dasselbe Prinzip wie SL, nur schwächer. Sie sind deshalb Hinweise auf mögliche SL-Partner, aber keine Belege.
- **Orthologe Gene:** Gene in verschiedenen Arten, die von einem gemeinsamen Vorfahren-Gen abstammen und meist eine ähnliche Funktion haben. Ist ein Genpaar in der Hefe SL, sind die menschlichen Orthologe möglicherweise auch SL.
- **Essentielle Gene:** Gene, ohne die eine Zelle nicht überlebt. Ein essentielles Gen ist ein schlechtes Medikamentenziel, weil seine Hemmung auch gesunde Zellen tötet.
- **Modellorganismen:** Maus und Hefe lassen sich im Labor leicht genetisch verändern. Deshalb gibt es für die Hefe sehr viele gemessene SL-Paare.

# 3 Datenquellen

| Bereich | Datei | Quelle | Version / Stand |
|---|---|---|---|
| Synthetic Lethality | `BIOGRID-SYSTEM-Synthetic_Lethality-5.0.263.tab3.txt` | BioGRID Latest Release | 5.0.263 |
| Interaktionen je Organismus (Synthetic Growth Defect, Negative Genetic, Gensymbole) | `BIOGRID-ORGANISM-{Homo_sapiens, Mus_musculus, Saccharomyces_cerevisiae_S288c}-4.4.225.mitab.txt` | BioGRID Release-Archiv | 4.4.225 |
| Orthologie | `OMA-Pairs_HUMAN-MOUSE_EntrezGene.csv`, `OMA-Pairs_HUMAN-YEAST_EntrezGene.csv` | OMA Browser, Genome Pair View | 27.11.2026 |
| Essentiality | `G-HumanEssential.tsv` | SNAP BioData (Stanford) | 27.11.2026 |

Die großen BioGRID-Dateien liegen gzip-komprimiert im Repository, weil GitHub Dateien über 100 MB ablehnt. Die OMA-Paare haben wir über die API hinter dem Formular geladen: `https://omabrowser.org/api/pairs/HUMAN/MOUSE/?format=csv&xrefs=EntrezGene&per_page=200000`.

# 4 Datenanalyse und ID-Mapping

## 4.1 Welche ID verbindet die Quellen?

| Quelle | Verfügbare Gen-IDs |
|---|---|
| BioGRID tab3 | Entrez Gene, BioGRID-ID, Systematic Name, Official Symbol, SWISS-PROT, TrEMBL, RefSeq |
| BioGRID MITAB | `entrez gene/locuslink:<id>`, dazu BioGRID-ID, Symbol, UniProt, RefSeq |
| SNAP | nur Entrez Gene (`Gene ID`) |
| OMA | frei wählbar, u. a. Entrez Gene, UniProt, Ensembl, RefSeq |

**Entscheidung:** Wir verwenden **NCBI Entrez Gene IDs** als gemeinsamen Schlüssel. SNAP liefert nur diese ID, BioGRID hat sie in jeder Zeile, und OMA kann sie direkt exportieren. Bei OMA haben wir deshalb „Entrez Gene IDs“ als Preferred ID gewählt. Von OMA übernehmen wir nur die beiden Entrez-Spalten, keine OMA-Protein-IDs und keinen Orthologie-Typ: Die Orthologie verbindet direkt zwei Gene.

In der Datenbank hat jedes Gen einen eigenen Schlüssel `gene_id` und daneben seine Entrez-ID. Beim Import ordnet die Entrez-ID die Daten der drei Quellen demselben Gen zu.

## 4.2 Abdeckung

| Prüfung | Ergebnis |
|---|---|
| Menschliche SL-Gene mit Essentiality-Eintrag | 1.831 von 1.956 |
| Maus-SL-Gene mit menschlichem Ortholog | 44 von 50 |
| Hefe-SL-Gene mit menschlichem Ortholog | 1.315 von 3.661 |
| OMA Mensch–Maus-Paare ohne Entrez-ID (Mensch / Maus) | 3.271 / 2.593 von 22.292 |
| OMA Mensch–Hefe-Paare ohne Entrez-ID (Mensch / Hefe) | 238 / 1 von 3.124 |
| Übernommene Orthologie-Genpaare (Mensch–Maus / Mensch–Hefe) | 17.462 / 2.812 |

Nachprüfbar mit Abfrage 8 in `sql/queries.sql` (Zeilen „Synthetic Lethality“). Gezählt werden nur Orthologe, die auf beiden Seiten eine Entrez-ID haben; nur diese kommen in die Datenbank. Mehrere OMA-Paare können auf dasselbe Genpaar fallen (verschiedene Isoformen eines Gens), daher sind es weniger Genpaare als OMA-Zeilen. `scripts/check_coverage.py` zählt auch Paare ohne menschliche Entrez-ID und kommt daher auf 46 von 50 (Maus) bzw. 1.387 von 3.661 (Hefe).

## 4.3 Beobachtungen in den Rohdaten

- **Sehr wenige Maus-Daten:** BioGRID 5.0.263 enthält 17.777 SL-Paare in der Hefe, 2.255 im Menschen, aber nur 38 in der Maus (+3 Mensch–Maus, +11 Mensch–Hefe).
- **MITAB bringt keine zusätzlichen SL-Paare:** Alle SL-Zeilen der drei MITAB-Dateien 4.4.225 (z. B. 17.459 in der Hefe, 38 in der Maus) sind auch im neueren tab3-File 5.0.263 enthalten (gleiche BioGRID Interaction ID). Aus MITAB stammen dafür alle Synthetic-Growth-Defect- und Negative-Genetic-Paare sowie Gensymbole und BioGRID-IDs für Gene, die in keinem Paar vorkommen, z. B. die menschlichen Orthologe.
- **Interaktionstyp in MITAB erkennen:** In Spalte 7 (Detection Method) steht bei allen genetischen Interaktionen `MI:0254 (genetic interference)`. Den Typ erkennt man nur an Spalte 12: `MI:2370` (synthetic lethality), `MI:2369` (synthetic growth defect), `MI:2373` (negative genetic interaction).
- **Negative Genetic dominiert:** 421.308 der Hefe-Zeilen sind Negative Genetic, 29.127 Synthetic Growth Defect und 17.459 Synthetic Lethality. Die meisten Negative-Genetic-Paare stammen aus wenigen Hochdurchsatz-Studien, allein 279.599 aus Costanzo et al. 2016.
- **Mehrwertige Felder:** Synonyme sind durch `|` getrennt und werden beim Import auf einzelne Zeilen in `gene_identifier` aufgeteilt. Accessions (UniProt, RefSeq) und Ontology Terms (Phänotypen) übernehmen wir nicht, weil keine Abfrage sie braucht.
- **Leere Spalten:** In tab3 sind `Modification` und `Tags` immer `-`. `Throughput` kann `High Throughput|Low Throughput` sein.

# 5 Datenmodell

![ER-Diagramm (Crow's-Foot-Notation)](datenmodell/erd.svg)

Eine bearbeitbare Version liegt am Whiteboard (Link im README), eine Mermaid-Version in `docs/datenmodell/ERD.md`.

## 5.1 Tabellen

| Tabelle | Inhalt | Zeilen |
|---|---|---:|
| `organism` | Mensch, Maus, Hefe (NCBI Taxonomy-ID als PK) | 3 |
| `gene` | Alle Gene aus BioGRID, OMA und SNAP: eigener Schlüssel `gene_id`, Entrez-ID und Organismus | 45.348 |
| `gene_identifier` | Weitere IDs eines Gens: Symbol (37.656), BioGRID-ID (37.656), Synonym (13.207), Systematic Name (4.231) | 92.750 |
| `interaction` | Genetische Interaktionen (Gen A, Gen B, Typ, Publikation, Quelle): 20.084 SL, 29.490 Synthetic Growth Defect, 431.165 Negative Genetic | 480.739 |
| `experimental_system` | Interaktionstyp mit Stärke (`evidence_level`): Synthetic Lethality (`MI:2370`), Synthetic Growth Defect (`MI:2369`), Negative Genetic (`MI:2373`) | 3 |
| `publication` | PubMed-Artikel (aus BioGRID und SNAP) | 4.541 |
| `data_source` | Herkunft jeder Datei inkl. Version | 7 |
| `orthology` | Orthologe Genpaare Mensch ↔ Maus/Hefe (aus OMA, über die Entrez-ID zugeordnet) | 20.274 |
| `essentiality`, `essentiality_evidence` | Essentiality menschlicher Gene mit Belegen | 18.528 / 56.338 |

## 5.2 Modellierungsentscheidungen

| Entscheidung | Begründung |
|---|---|
| Eigener Schlüssel `gene_id` in `gene` | Alle Beziehungen laufen über `gene_id`. Daneben enthält `gene` nur die Entrez-ID (eindeutig, Pflichtfeld) und den Organismus |
| Entrez-ID bleibt in `gene` | Sie ist die eine ID, die alle drei Quellen haben, und jedes Gen hat genau eine |
| Zwei FKs `gene_a_id`, `gene_b_id` in `interaction` | Jede Interaktion verbindet zwei Gene. Beide können aus verschiedenen Organismen stammen (es gibt Mensch–Hefe-Paare) |
| `orthology` mit zwei FKs auf `gene` | Die Orthologie verbindet zwei Gene: `human_gene_id` (Mensch) und `model_gene_id` (Maus oder Hefe). Eine Tabelle für OMA-Proteine wäre nur ein ID-Mapping und entfällt. Den Orthologie-Typ (1:1, 1:n, …) speichern wir nicht, weil keine Abfrage ihn braucht |
| Weitere IDs in `gene_identifier` | Symbol, BioGRID-ID, Systematic Name und Synonyme sind weitere Namen desselben Gens: eine Tabelle mit `id_type`, eine Zeile pro ID (1. Normalform). Ein eindeutiger Index sichert höchstens ein Symbol pro Gen |
| Keine Accessions, Phänotypen, OMA-IDs und Orthologie-Typen | Keine Abfrage braucht sie. Das Modell bleibt dadurch auf das Nötige beschränkt |
| Oracle-Datentypen ohne `TEXT` und `BOOLEAN` | Längen nach den tatsächlichen Daten gewählt (z. B. `qualifications` höchstens 661 Zeichen → `VARCHAR2(1000)`). Wahrheitswerte als `NUMBER(1)` mit `CHECK (… IN (0, 1))` |
| `essentiality` getrennt von `gene` | Nur für menschliche Gene vorhanden (Beziehung 1 : 0..1) |
| `data_source` | Unterscheidet BioGRID 5.0.263 (tab3) und 4.4.225 (MITAB) und dokumentiert die Herkunft |
| Interaktionstyp als FK auf `experimental_system` | Alle drei Typen liegen in derselben Tabelle `interaction`. Ein neuer Typ ist eine neue Zeile in `experimental_system`, keine Schemaänderung. Die Stärke der Evidenz (1–3) steht in der Spalte `evidence_level` |
| Nur unsere drei Organismen importiert | Das tab3-File enthält auch Spalthefe, Fruchtfliege usw. (1.687 Zeilen). Diese werden übersprungen |

# 6 Import

Der Import läuft in zwei Schritten, damit keine Programmiersprache mit Datenbanktreiber nötig ist:

1. `scripts/prepare_import.py` (nur Python-Standardbibliothek) liest die Rohdaten und schreibt pro Tabelle eine bereinigte CSV-Datei nach `build/`.
2. `scripts/load_oracle.sh` lädt diese CSVs mit SQL*Loader. Die Steuerdateien liegen in `sql/load/`, eine pro Tabelle. Stammdaten (`organism`, `experimental_system`, `data_source`) legt `sql/schema.sql` selbst an.

**Regeln beim Aufbereiten:**

- Fehlende Werte (`-`) werden zu `NULL`.
- Es werden nur Interaktionen übernommen, bei denen beide Gene aus Mensch, Maus oder Hefe stammen.
- Übernommen werden drei Interaktionstypen: Synthetic Lethality (`MI:2370`), Synthetic Growth Defect (`MI:2369`) und Negative Genetic (`MI:2373`). Andere genetische Typen (z. B. Synthetic Rescue) werden übersprungen.
- tab3 (5.0.263) hat Vorrang vor MITAB (4.4.225). Aus MITAB kommen nur Zeilen mit einer neuen Interaction ID dazu. Kommt eine Interaktion in zwei MITAB-Dateien vor (z. B. Mensch–Hefe), wird sie einmal übernommen.
- Jedes Gen bekommt eine fortlaufende `gene_id` (nach Entrez-ID sortiert); die Entrez-ID steht daneben in `gene`. Das Symbol kommt als Zeile mit `id_type = 'SYMBOL'` nach `gene_identifier`. Alle anderen Tabellen verweisen auf die `gene_id`.
- Gene aus OMA und SNAP, die nicht in BioGRID vorkommen, werden mit ihrem Organismus angelegt, damit alle Fremdschlüssel gültig sind.
- Von OMA werden nur Paare übernommen, die auf beiden Seiten eine Entrez-ID haben. Mehrere Paare desselben Genpaars (Isoformen) werden zu einem zusammengefasst.
- Scores in wissenschaftlicher Schreibweise (z. B. `4.75e-06`) werden in Dezimalzahlen mit höchstens 9 Nachkommastellen umgewandelt, passend zu `NUMBER(12, 9)`.
- Autor und Jahr werden aus Einträgen wie `Goehring AS (2003)` getrennt.

## Setup

```bash
python3 scripts/prepare_import.py                  # Rohdaten -> build/*.csv
sqlplus BENUTZER@//HOST:1521/SERVICE @sql/schema.sql
scripts/load_oracle.sh BENUTZER@//HOST:1521/SERVICE
sqlplus BENUTZER@//HOST:1521/SERVICE @sql/procedures.sql
```

`schema.sql`, `procedures.sql` und `queries.sql` lassen sich genauso in DataGrip oder SQL Developer ausführen. Ohne SQL*Loader kann man die CSVs aus `build/` auch mit dem CSV-Import von DataGrip laden, in der Reihenfolge von `scripts/load_oracle.sh`.

Aufbereiten dauert etwa 20 Sekunden, das Laden mit SQL*Loader etwa 5 Sekunden. Die Daten belegen in Oracle rund 80 MB.

# 7 Abfragen und Funktionen

## 7.1 Algorithmus

Für ein menschliches Gen X sammelt die Funktion Evidenz über zwei Wege:

1. **Direkt:** Es gibt ein Paar X–P im Menschen.
2. **Über Orthologe:** X hat ein Ortholog X′ in Maus oder Hefe. X′ interagiert dort mit P′, und P′ hat ein menschliches Ortholog P. Dann ist P ein Kandidat.

Jede Evidenz hat einen Interaktionstyp mit einer Stärke (`evidence_level`):

| Stärke | Typ | Bedeutung |
|---:|---|---|
| 1 | Synthetic Lethality | Zelle stirbt |
| 2 | Synthetic Growth Defect | Zelle wächst deutlich schlechter |
| 3 | Negative Genetic | Effekt schlechter als erwartet |

Anschließend wird jeder Partner mit der Essentiality verknüpft. Sortiert wird zuerst nach dem stärksten Interaktionstyp des Partners, dann nach der Anzahl der Organismen, die das Paar stützen, dann nach Essentiality (nicht essentiell zuerst), dann nach Anzahl der Interaktionen. Mit dem zweiten Parameter lassen sich schwächere Typen ausblenden: `synlet.sl_candidates('X', 1)` liefert nur SL-Partner, `synlet.sl_candidates('X', 2)` zusätzlich Synthetic Growth Defect.

## 7.2 Objekte in `sql/procedures.sql`

| Objekt | Zweck |
|---|---|
| `v_gi_pair` | View: jedes Genpaar in beide Richtungen, damit man nur nach einem Gen filtern muss |
| `v_human_ortholog` | View: Orthologie mit dem Organismus des Modell-Gens |
| `v_gi_pair_readable` | View: alle Interaktionen mit Typ, Symbolen, Organismen und Publikation |
| `synlet.find_human_gene(gen)` | Findet ein menschliches Gen über Entrez-ID, Symbol oder Synonym, sonst Fehler `ORA-20001` |
| `synlet.sl_partners(gen, level)` | Pipelined Function: alle Partner, eine Zeile pro Partner, Interaktionstyp und Evidenzweg |
| `synlet.sl_candidates(gen, level)` | Pipelined Function: Zusammenfassung pro Partner mit stärkstem Typ und Bewertung als Medikamentenziel |
| `synlet.orthologs_of(gen)` | Pipelined Function: Orthologe eines menschlichen Gens |

Die Funktionen liegen im PL/SQL-Package `synlet` und werden mit `TABLE(...)` wie eine Tabelle abgefragt.

## 7.3 Beispiel: BRCA1

`SELECT * FROM TABLE(synlet.sl_candidates('BRCA1'));` liefert 25 Partner. Die ersten fünf:

| partner_symbol | strongest_evidence | interaction_types | organisms | is_essential |
|---|---|---|---|---|
| PARP1 | Synthetic Lethality | Synthetic Lethality, Negative Genetic | Homo sapiens, Mus musculus | 0 |
| SETX | Synthetic Growth Defect | Synthetic Growth Defect | Homo sapiens | 0 |
| TCEA2 | Synthetic Growth Defect | Synthetic Growth Defect | Homo sapiens | 0 |
| TCEANC | Synthetic Growth Defect | Synthetic Growth Defect | Homo sapiens | 0 |
| TONSL | Synthetic Growth Defect | Synthetic Growth Defect | Homo sapiens | 1 |

PARP1 steht an erster Stelle. Das ist das bekannteste Beispiel für synthetische Letalität in der Krebsforschung. PARP-Hemmer wie Olaparib werden bei Brust- und Eierstockkrebs mit BRCA-Mutation eingesetzt. Unsere Datenbank findet das Paar direkt im Menschen, zusätzlich über die Maus-Orthologe *Brca1*–*Parp1* und als Negative-Genetic-Paar im Menschen. Danach folgen 6 Partner mit Synthetic Growth Defect und 18 mit Negative Genetic. Das sind schwächere Hinweise, die man im Labor prüfen müsste.

Mit `synlet.sl_candidates('BRCA1', 1)` bleibt nur PARP1 übrig. `is_essential` ist 1 für essentiell und 0 für nicht essentiell.

## 7.4 Weitere Abfragen in `sql/queries.sql`

1. Kandidaten für Gen X aus allen drei Interaktionstypen
2. Nur nicht-essentielle Kandidaten
3. Jede Evidenz einzeln
4. Orthologe von Gen X
5. Interaktionen pro Typ und Organismus(-paar)
6. Gene mit den meisten SL-Partnern pro Organismus
7. Konservierte Paare im Menschen und in Maus oder Hefe, mit dem Typ auf beiden Seiten. 7 Paare sind auf beiden Seiten SL, z. B. BRCA1–PARP1 und FEN1–MRE11A
8. Übertragbarkeit der Modellorganismus-Gene auf den Menschen, pro Typ
9. Anteil essentieller Gene unter den menschlichen Genen pro Typ (bei SL 433 von 1.956)
10. Orthologie-Paare pro Modellorganismus
11. Publikationen mit den meisten Interaktionen
12. Nur SL-Kandidaten für Gen X (`synlet.sl_candidates('X', 1)`)

# 8 Annahmen

Diese Punkte gibt die Angabe nicht eindeutig vor. Wir haben sie wie folgt entschieden:

| Frage | Entscheidung | Begründung |
|---|---|---|
| Welche genetischen Interaktionen? | Synthetic Lethality, Synthetic Growth Defect und Negative Genetic | Die beiden schwächeren Typen zeigen dasselbe Prinzip wie SL und liefern Kandidaten, wo SL-Daten fehlen. Damit sie die SL-Partner nicht verdrängen, sortiert `synlet.sl_candidates` nach Stärke der Evidenz, und mit `synlet.sl_candidates('X', 1)` erhält man nur SL. Andere Typen wie Synthetic Rescue (die Zelle überlebt besser) passen nicht zur Frage und werden nicht importiert. |
| Werden Patient:innen bzw. die Mutation von Gen X gespeichert? | Nein, Gen X ist nur ein Parameter der Abfrage | Für die Frage reicht das Gen. Patientendaten sind Gesundheitsdaten und nach DSGVO besonders geschützt. Was man nicht speichert, muss man nicht schützen. |
| Welches DBMS? | Oracle ab 19c | Wird im Unterricht verwendet. Die Funktionen sind ein PL/SQL-Package; der Import nutzt SQL*Loader. `LISTAGG(DISTINCT …)` setzt Version 19c voraus. |
| Nur 1:1-Orthologe oder alle? | Alle, ohne Typ | Bei der Hefe wären nur 1.007 von 2.812 Genpaaren 1:1 (36 %), bei der Maus 14.552 von 17.462 (83 %). Mit nur 1:1 ginge der Großteil der Hefe-Evidenz verloren. Den Typ speichern wir nicht, weil keine Abfrage danach filtert. |
| Ist Gen X ein menschliches Gen? | Ja | Die Patientin ist ein Mensch. Die Funktionen suchen Gen X deshalb nur unter den menschlichen Genen. |

# 9 Einschränkungen

- **Maus:** Mit 38 SL-Paaren (dazu 10 Synthetic Growth Defect und 242 Negative Genetic) trägt die Maus kaum zu den Ergebnissen bei. Für 6.260 Maus-Gene, die nur über OMA in die Datenbank kommen, ist kein Gensymbol vorhanden.
- **Lücken bei Entrez-IDs:** 4.371 OMA-Paare haben auf einer Seite keine Entrez-ID. Sie lassen sich nicht mit BioGRID oder SNAP verknüpfen und werden nicht importiert.
- **Zwei BioGRID-Versionen:** Die Angabe gibt tab3 aus 5.0.263 und MITAB aus 4.4.225 vor. Synthetic Growth Defect und Negative Genetic stammen nur aus MITAB 4.4.225 und haben daher keine Angabe zum Throughput.
- **Speicherplatz:** Die Datenbank belegt in Oracle rund 80 MB, fast alles für `interaction`. Auf einem Schul-Account mit kleinem Speicherlimit kann das zu viel sein.
- **Schwächere Evidenz überwiegt:** 90 % der Interaktionen sind Negative Genetic, fast alle aus Hochdurchsatz-Studien in der Hefe. Ein solches Paar ist nur ein Hinweis, kein SL-Beleg.
- **Orthologie ist keine Garantie:** Ein in der Hefe gefundenes SL-Paar ist für den Menschen nur eine Hypothese, die im Labor bestätigt werden muss.
- **Essentiality ist zellabhängig:** SNAP fasst mehrere Studien zusammen. In bestimmten Geweben kann sich die Essentiality unterscheiden.

# 10 Verantwortlichkeiten

| Arbeitspaket | Verantwortlich |
|---|---|
| Datenbeschaffung (BioGRID, OMA, SNAP) und Datenanalyse | Kranebitter |
| ID-Mapping und Abdeckungsprüfung (`check_coverage.py`) | Ungerhofer |
| ER-Diagramm und Datenmodell | Klug |
| Schema (`schema.sql`) | Klug |
| Import (`prepare_import.py`, `load_oracle.sh`) | Kranebitter |
| Funktionen und Views (`procedures.sql`) | Scheuringer |
| Analyse-Abfragen (`queries.sql`) | Scheuringer |
| Dokumentation | Ungerhofer |
| Präsentation | alle |

# 11 Quellen

- BioGRID: Stark C et al. *BioGRID: a general repository for interaction datasets.* Nucleic Acids Res. 2006;34:D535-9. <https://thebiogrid.org>
- BioGRID Curation Guide, genetische Experimentalsysteme: <https://wiki.thebiogrid.org/doku.php/curation_guide:genetic_experimental_systems>
- OMA Browser: <https://omabrowser.org>
- SNAP BioData, Human Essential Genes: <https://snap.stanford.edu/biodata/datasets/10033/10033-G-HumanEssential.html>
