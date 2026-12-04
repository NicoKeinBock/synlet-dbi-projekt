# ER-Diagramm

Interaktive Version (Whiteboard, zum gemeinsamen Bearbeiten): https://claude.ai/artifact/PZif19EJMd9ke5vmfKWYuL

Die Grafik mit allen Details liegt in `erd.svg` (Quelle: `erd.dot`). Die Mermaid-Version unten wird von GitHub direkt als Diagramm angezeigt. Datentypen sind Oracle-Typen, wie in `sql/schema.sql`.

```mermaid
erDiagram
    ORGANISM ||--o{ GENE : "hat"
    GENE ||--o{ GENE_IDENTIFIER : "hat"
    GENE ||--o{ INTERACTION : "Gen A"
    GENE ||--o{ INTERACTION : "Gen B"
    GENE ||--o{ ORTHOLOGY : "Mensch"
    GENE ||--o{ ORTHOLOGY : "Maus/Hefe"
    GENE ||--o| ESSENTIALITY : "hat"
    EXPERIMENTAL_SYSTEM ||--o{ INTERACTION : "klassifiziert"
    PUBLICATION |o--o{ INTERACTION : "belegt"
    DATA_SOURCE ||--o{ INTERACTION : "stammt aus"
    ESSENTIALITY ||--o{ ESSENTIALITY_EVIDENCE : "belegt durch"
    PUBLICATION ||--o{ ESSENTIALITY_EVIDENCE : "belegt"

    ORGANISM {
        NUMBER(7) tax_id PK
        VARCHAR2(100) scientific_name
        VARCHAR2(50) common_name
    }
    GENE {
        NUMBER(10) gene_id PK "eigener Schlüssel"
        NUMBER(10) entrez_id UK "NCBI Entrez Gene ID"
        NUMBER(7) tax_id FK
    }
    GENE_IDENTIFIER {
        NUMBER(10) gene_id PK, FK
        VARCHAR2(20) id_type PK "SYMBOL, BIOGRID, SYSTEMATIC_NAME, SYNONYM"
        VARCHAR2(150) id_value PK
    }
    INTERACTION {
        NUMBER(10) interaction_id PK
        NUMBER(10) gene_a_id FK
        NUMBER(10) gene_b_id FK
        NUMBER(3) system_id FK
        NUMBER(9) pubmed_id FK
        NUMBER(3) source_id FK
        VARCHAR2(40) throughput
        NUMBER score "NUMBER(12,9)"
        VARCHAR2(1000) qualifications
        VARCHAR2(20) source_database
    }
    EXPERIMENTAL_SYSTEM {
        NUMBER(3) system_id PK
        VARCHAR2(50) name
        VARCHAR2(20) system_type
        VARCHAR2(10) psi_mi_code UK
        NUMBER(1) evidence_level "1 = stärkste Evidenz"
    }
    PUBLICATION {
        NUMBER(9) pubmed_id PK
        VARCHAR2(100) first_author
        NUMBER(4) pub_year
    }
    DATA_SOURCE {
        NUMBER(3) source_id PK
        VARCHAR2(30) name
        VARCHAR2(20) release
        VARCHAR2(150) file_name
        DATE download_date
    }
    ORTHOLOGY {
        NUMBER(10) human_gene_id PK, FK "Mensch"
        NUMBER(10) model_gene_id PK, FK "Maus oder Hefe"
    }
    ESSENTIALITY {
        NUMBER(10) gene_id PK, FK
        NUMBER(1) is_essential "0 oder 1"
    }
    ESSENTIALITY_EVIDENCE {
        NUMBER(10) gene_id PK, FK
        NUMBER(9) pubmed_id PK, FK
    }
```

`EXPERIMENTAL_SYSTEM` enthält drei Zeilen, nach Stärke der Evidenz:

| system_id | name | psi_mi_code | evidence_level |
|---:|---|---|---:|
| 1 | Synthetic Lethality | MI:2370 | 1 |
| 2 | Synthetic Growth Defect | MI:2369 | 2 |
| 3 | Negative Genetic | MI:2373 | 3 |

## Entscheidungen

| Entscheidung | Begründung |
|---|---|
| Eigener Schlüssel `gene_id` in `GENE` | Alle Beziehungen zwischen Genen laufen über `gene_id`. Daneben steht in `GENE` nur die Entrez-ID (eindeutig, Pflichtfeld) und der Organismus |
| Entrez-ID bleibt in `GENE` | Sie ist die eine ID, die alle drei Quellen haben, und verbindet beim Import BioGRID, OMA und SNAP. Jedes Gen hat genau eine |
| Weitere IDs in `GENE_IDENTIFIER` | Symbol, BioGRID-ID, Systematic Name und Synonyme stehen dort, eine Zeile pro ID mit `id_type`. Ein eindeutiger Index sichert höchstens ein Symbol pro Gen |
| `ORTHOLOGY` direkt mit zwei FKs auf `GENE` | OMA liefert zu jedem Paar die Entrez-IDs, über `GENE.entrez_id` wird daraus beim Import die `gene_id`. Eine eigene Tabelle für OMA-Proteine wäre nur ein ID-Mapping. Paare ohne Entrez-ID auf einer Seite fallen weg, mehrere Isoformen werden zu einem Genpaar. Den OMA-Orthologie-Typ (1:1, 1:n, …) speichern wir nicht |
| Zwei FKs `gene_a_id` / `gene_b_id` in `INTERACTION` | Eine Interaktion verbindet immer zwei Gene; beide können aus verschiedenen Organismen stammen (z. B. Mensch–Hefe) |
| `EXPERIMENTAL_SYSTEM` mit `evidence_level` | Alle drei Interaktionstypen liegen in derselben Tabelle `INTERACTION`; der Typ ist ein FK, seine Stärke steht als Spalte daneben |
| `ESSENTIALITY` getrennt von `GENE` | Nur für menschliche Gene vorhanden (1 : 0..1) |
| `DATA_SOURCE` | Unterscheidet BioGRID 5.0.263 (tab3) und 4.4.225 (MITAB) |
| Oracle-Datentypen ohne `TEXT` und `BOOLEAN` | Längen nach den tatsächlichen Daten gewählt; Wahrheitswerte als `NUMBER(1)` mit `CHECK (… IN (0, 1))` |
| Nicht übernommen: Accessions, Phänotypen, OMA-IDs, Orthologie-Typ | Keine Abfrage braucht UniProt-/RefSeq-Nummern, Phänotyp-Begriffe, OMA-Protein-IDs oder den Orthologie-Typ |

## Annahmen

Diese Punkte gibt die Angabe nicht eindeutig vor. Begründungen in `docs/Dokumentation.md`, Abschnitt 8.

| Frage | Entscheidung |
|---|---|
| Welche genetischen Interaktionen? | Synthetic Lethality (`MI:2370`), Synthetic Growth Defect (`MI:2369`) und Negative Genetic (`MI:2373`), nach Stärke sortiert |
| Speichern wir Patient:innen und die Mutation von Gen X? | Nein, Gen X ist nur Abfrage-Parameter (Datenschutz, nicht nötig) |
| Welches DBMS? | Oracle (ab 19c) |
| Nur 1:1-Orthologe oder alle? | Alle Orthologie-Paare; der Typ wird nicht gespeichert (bei der Hefe wären nur 36 % der Paare 1:1) |
