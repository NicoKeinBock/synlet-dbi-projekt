---
title: "Spickzettel: ERD erklären"
subtitle: "SynLet – DBI-Projekt"
lang: de
---

# Der Satz zum Einstieg

> In der Mitte steht **GENE** mit einem eigenen Schlüssel. Alle drei Datenquellen werden über die **Entrez-ID** demselben Gen zugeordnet: BioGRID sagt, *welche Gene sich gegenseitig ersetzen* (synthetisch letal oder schwächer), OMA sagt, *welches Gen in Maus und Hefe welchem menschlichen Gen entspricht*, SNAP sagt, *welche menschlichen Gene essentiell sind*.

![](erd.svg)

# Zahlen zum Merken

| | |
|---|---|
| Interaktionen gesamt | 480.739 |
| davon Synthetic Lethality | 20.084 (Hefe 17.777, Mensch 2.255, Maus 38) |
| davon Synthetic Growth Defect | 29.490 |
| davon Negative Genetic | 431.165 (fast alles Hefe) |
| Gene | 45.348 |
| Orthologie-Genpaare | 20.274 (Maus 17.462, Hefe 2.812) |
| Gene mit Essentiality-Angabe | 18.528, davon 1.511 essentiell |
| Tabellen | 10 |
| DBMS | Oracle, Funktionen im PL/SQL-Package `synlet` |

# So liest man das Diagramm

| Zeichen | Bedeutung |
|---|---|
| `||` | genau einer |
| `o|` | keiner oder einer |
| `o<` | keiner bis viele |
| Pfeil / Linie | Der FK steht immer auf der **n-Seite** |
| Zwischentabelle mit zwei PK/FK | löst eine **n:m-Beziehung** auf |

Beispiel: `ORGANISM → GENE` heißt „ein Organismus hat viele Gene“, deshalb steht `tax_id` als FK in GENE.

# Die vier Bereiche (in dieser Reihenfolge erklären)

**1. Gemeinsame Basis (grau)**

- `ORGANISM`: Mensch, Maus, Hefe. PK ist die NCBI-Taxonomy-ID.
- `GENE`: eigener PK `gene_id`, dazu die `entrez_id` (eindeutig, verbindet die drei Quellen). Jedes Gen gehört zu genau einem Organismus (1 : n).
- `GENE_IDENTIFIER`: alle weiteren IDs eines Gens, eine Zeile pro ID. `id_type` sagt, welche: `SYMBOL` (z. B. BRCA1), `BIOGRID`, `SYSTEMATIC_NAME` (Hefe-ORF) oder `SYNONYM`. Synonyme stehen in BioGRID mehrfach in einem Feld (getrennt mit `|`), deshalb **1. Normalform**.

**2. BioGRID (blau): die genetischen Interaktionen**

- `INTERACTION`: eine Zeile pro gemessenem Genpaar. **Zwei FKs auf GENE** (`gene_a_id`, `gene_b_id`), deshalb zwei Linien.
- `EXPERIMENTAL_SYSTEM`: der Typ der Interaktion, drei Zeilen, mit Stärke `evidence_level`. 1 Synthetic Lethality (Zelle stirbt), 2 Negative Genetic (schlechter als erwartet), 3 Synthetic Growth Defect (wächst schlecht).
- Weitere Nachschlagetabellen: `PUBLICATION` (welche Studie), `DATA_SOURCE` (welche Datei und Version).

**3. OMA (grün): die Orthologe**

- `ORTHOLOGY`: verbindet zwei Gene. `human_gene_id` ist der Mensch, `model_gene_id` Maus oder Hefe. Wieder **zwei FKs auf GENE**. Beim Import werden die OMA-Paare über die Entrez-ID den Genen zugeordnet.
- Die OMA-IDs speichern wir nicht: OMA liefert zu jedem Paar auch die Entrez-IDs. Paare ohne Entrez-ID auf einer Seite lassen wir weg.

**4. SNAP (orange): essentiell oder nicht**

- `ESSENTIALITY`: **1 : 0..1** zu GENE, weil nur menschliche Gene einen Eintrag haben, jedes höchstens einen.
- `ESSENTIALITY_EVIDENCE`: Zwischentabelle zu `PUBLICATION` (welche Studien es belegen).

# Durchspielen: BRCA1 → PARP1

| Schritt | Tabelle | Was passiert |
|---|---|---|
| 1 | `GENE_IDENTIFIER` → `GENE` | BRCA1 über das Symbol suchen (oder direkt in `GENE` über die Entrez-ID 672) |
| 2 | `INTERACTION` | BRCA1–PARP1 ist SL im Menschen (direkter Beleg) |
| 3 | `ORTHOLOGY` | BRCA1 entspricht in der Maus *Brca1* |
| 4 | `INTERACTION` | *Brca1*–*Parp1* ist SL in der Maus |
| 5 | `ORTHOLOGY` | *Parp1* entspricht beim Menschen PARP1 (zweiter Beleg) |
| 6 | `ESSENTIALITY` | PARP1 ist nicht essentiell, also ein gutes Medikamentenziel |

Genau diesen Weg geht die Funktion `synlet.sl_candidates('BRCA1')`. PARP1 steht an erster Stelle, weil es als einziges Gen SL ist (stärkster Typ). Das ist das bekannte Paar hinter den PARP-Hemmern (z. B. Olaparib) bei Brust- und Eierstockkrebs. Danach kommen 24 schwächere Kandidaten mit Negative Genetic oder Synthetic Growth Defect.

# Wahrscheinliche Fragen

**Warum verbindet die Entrez-ID die Quellen?**
Sie ist die einzige ID, die alle drei Quellen haben. SNAP liefert sogar nur diese. Außerdem ist sie über alle Arten hinweg eindeutig. Jedes Gen hat genau eine, deshalb steht sie direkt in GENE (eindeutig).

**Warum zwei Fremdschlüssel auf dieselbe Tabelle?**
Eine Interaktion besteht immer aus zwei Genen. Die können sogar aus verschiedenen Arten stammen (es gibt Mensch–Hefe-Paare).

**Warum keine OMA-Tabelle mehr?**
Eine Tabelle mit OMA-Protein-IDs wäre nur ein ID-Mapping. Die Orthologie hängt jetzt direkt an der Entrez-ID wie alles andere.

**Warum GENE_IDENTIFIER statt Spalten in GENE?**
Ein Gen hat beliebig viele weitere IDs und Namen (Symbol, BioGRID, Synonyme). Eine Spalte pro ID-Art wäre starr und oft leer; eine Tabelle mit `id_type` nimmt jede Art auf.

**Warum ein eigener Schlüssel und trotzdem die Entrez-ID in GENE?**
Die Entrez-ID ist eine ID von außen. Mit einem eigenen Schlüssel hängt das Modell nicht an einer Quelle. Die Entrez-ID bleibt in GENE, weil jedes Gen genau eine hat und sie die drei Quellen verbindet; die anderen IDs können mehrfach vorkommen und stehen in GENE_IDENTIFIER.

**Wo ist der Orthologie-Typ (1:1, 1:n, …)?**
Nicht gespeichert. Keine Abfrage braucht ihn; wir nutzen alle Orthologe.

**Warum NUMBER(1) statt BOOLEAN?**
Oracle kennt BOOLEAN als Spaltentyp erst ab Version 23. `NUMBER(1)` mit `CHECK (is_essential IN (0, 1))` funktioniert überall.

**Warum ist ESSENTIALITY keine Spalte in GENE?**
Sie gilt nur für menschliche Gene. Bei rund 24.000 Maus- und Hefe-Genen stünde sonst NULL.

**Warum keine Accessions und Phänotypen?**
Keine unserer Abfragen braucht UniProt-/RefSeq-Nummern oder Phänotyp-Begriffe. Wir speichern nur, was die Frage beantwortet.

**Warum drei Interaktionstypen in einer Tabelle?**
Alle drei haben dieselben Spalten (zwei Gene, Studie, Quelle). Der Typ ist nur ein FK auf `EXPERIMENTAL_SYSTEM`. Ein neuer Typ wäre eine neue Zeile, keine neue Tabelle.

**Verdrängen die vielen Negative-Genetic-Paare nicht die SL-Paare?**
Nein. `synlet.sl_candidates` sortiert zuerst nach Stärke (SL vor Negative Genetic vor Growth Defect). Mit `synlet.sl_candidates('X', 1)` bekommt man nur SL.

**Wie wird der Rang berechnet?**
Erstens nach dem Typ (SL vor Negative Genetic vor Growth Defect). Zweitens kommen Gene, die direkt im Menschen gemessen wurden, vor Genen nur aus Maus oder Hefe. Drittens zählt, wie oft das Genpaar vorkommt: Mehrere SL-Treffer sind besser als einer. Viertens nicht essentiell vor essentiell.

**Wozu DATA_SOURCE?**
Wir nutzen zwei BioGRID-Versionen (5.0.263 und 4.4.225). So ist bei jeder Interaktion nachvollziehbar, woher sie kommt.

**Warum hat die Maus so wenige Daten?**
BioGRID enthält nur 38 SL-Paare für die Maus, aber 17.777 für die Hefe. Hefe lässt sich viel leichter im Labor testen.
