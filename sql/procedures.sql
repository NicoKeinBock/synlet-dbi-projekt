-- SynLet – Views und PL/SQL-Package (Oracle, ab Version 19c)
-- Kernfrage der Wissenschaftlerin: Eine Patientin hat ein mutiertes Gen X.
-- Welche menschlichen Gene sind mit X synthetisch letal? Wenn man diese Partner
-- hemmt, sterben nur die Krebszellen (X defekt), gesunde Zellen (X intakt) überleben.
--
-- Evidenz kommt aus zwei Wegen:
--   1. direkt:  Paar X–P im Menschen (BioGRID)
--   2. über Orthologe:  X ~ X' (Maus/Hefe),  X'–P' interagiert im Modellorganismus,
--      P' ~ P (Mensch)  =>  P ist ein Kandidat für den Menschen
-- und aus drei genetischen Interaktionstypen, nach Stärke (experimental_system.evidence_level):
--   1 Synthetic Lethality      beide Gene aus  -> Zelle stirbt
--   2 Synthetic Growth Defect  beide Gene aus  -> Zelle wächst deutlich schlechter
--   3 Negative Genetic         beide Gene aus  -> schlechter als aus den Einzeleffekten erwartet
-- Essentielle Partner (SNAP) sind schlechte Ziele, weil ihre Hemmung auch gesunde
-- Zellen tötet.
--
-- Aufruf, z. B.:
--   SELECT * FROM TABLE(synlet.sl_candidates('BRCA1'));       -- alle drei Typen
--   SELECT * FROM TABLE(synlet.sl_candidates('BRCA1', 1));    -- nur Synthetic Lethality

-- ------------------------------------------------------------------ Views

-- Gen mit seinem Symbol (steht in gene_identifier).
CREATE OR REPLACE VIEW v_gene AS
SELECT g.gene_id,
       g.entrez_id,
       g.tax_id,
       s.id_value AS official_symbol
FROM gene g
LEFT JOIN gene_identifier s ON s.gene_id = g.gene_id AND s.id_type = 'SYMBOL';

-- Jedes Genpaar in beide Richtungen, damit man nur nach gene_id filtern muss.
CREATE OR REPLACE VIEW v_gi_pair AS
SELECT i.interaction_id, i.gene_a_id AS gene_id, i.gene_b_id AS partner_id,
       i.system_id, i.pubmed_id, i.source_id
FROM interaction i
UNION ALL
SELECT i.interaction_id, i.gene_b_id, i.gene_a_id,
       i.system_id, i.pubmed_id, i.source_id
FROM interaction i
WHERE i.gene_a_id <> i.gene_b_id;

-- Orthologie mit dem Organismus des Modell-Gens.
CREATE OR REPLACE VIEW v_human_ortholog AS
SELECT o.human_gene_id AS human_id,
       o.model_gene_id AS model_id,
       g.tax_id        AS model_tax
FROM orthology o
JOIN gene g ON g.gene_id = o.model_gene_id;

-- Lesbare Liste aller Interaktionen mit Typ, Symbolen und Organismus.
CREATE OR REPLACE VIEW v_gi_pair_readable AS
SELECT i.interaction_id,
       s.name AS interaction_type,
       oa.scientific_name AS organism_a, ga.official_symbol AS gene_a,
       ob.scientific_name AS organism_b, gb.official_symbol AS gene_b,
       i.throughput, i.pubmed_id, p.first_author, p.pub_year
FROM interaction i
JOIN experimental_system s ON s.system_id = i.system_id
JOIN v_gene ga ON ga.gene_id = i.gene_a_id
JOIN v_gene gb ON gb.gene_id = i.gene_b_id
JOIN organism oa ON oa.tax_id = ga.tax_id
JOIN organism ob ON ob.tax_id = gb.tax_id
LEFT JOIN publication p ON p.pubmed_id = i.pubmed_id;

-- ------------------------------------------------------------------ Package

CREATE OR REPLACE PACKAGE synlet AS

    -- Eine Zeile pro Partner, Interaktionstyp und Evidenzweg
    TYPE partner_rec IS RECORD (
        partner_entrez    NUMBER(10),
        partner_symbol    VARCHAR2(50),
        interaction_type  VARCHAR2(50),
        evidence_level    NUMBER(1),
        evidence_organism VARCHAR2(100),
        model_gene_x      VARCHAR2(50),
        model_partner     VARCHAR2(50),
        n_interactions    NUMBER(10),
        n_publications    NUMBER(10),
        is_essential      NUMBER(1)
    );
    TYPE partner_tab IS TABLE OF partner_rec;

    -- Eine Zeile pro Partner mit Bewertung als Medikamentenziel
    TYPE candidate_rec IS RECORD (
        partner_entrez     NUMBER(10),
        partner_symbol     VARCHAR2(50),
        strongest_evidence VARCHAR2(50),
        interaction_types  VARCHAR2(200),
        n_organisms        NUMBER(1),
        organisms          VARCHAR2(400),
        n_interactions     NUMBER(10),
        n_publications     NUMBER(10),
        is_essential       NUMBER(1),
        bewertung          VARCHAR2(100)
    );
    TYPE candidate_tab IS TABLE OF candidate_rec;

    TYPE ortholog_rec IS RECORD (
        organism     VARCHAR2(100),
        model_entrez NUMBER(10),
        model_symbol VARCHAR2(50)
    );
    TYPE ortholog_tab IS TABLE OF ortholog_rec;

    -- Sucht ein menschliches Gen über Entrez-ID, Symbol oder Synonym und liefert seine gene_id.
    FUNCTION find_human_gene (p_gene VARCHAR2) RETURN NUMBER;

    -- Alle Partner von Gen X mit Evidenz. p_max_level: 1 = nur Synthetic Lethality,
    -- 2 = dazu Synthetic Growth Defect, 3 = alle drei Typen (Standard).
    FUNCTION sl_partners (p_gene VARCHAR2, p_max_level NUMBER DEFAULT 3) RETURN partner_tab PIPELINED;

    -- Zusammenfassung pro Partner, sortiert nach Eignung: zuerst nach Stärke der Evidenz,
    -- dann nach Anzahl Organismen, dann nicht essentiell vor essentiell.
    FUNCTION sl_candidates (p_gene VARCHAR2, p_max_level NUMBER DEFAULT 3) RETURN candidate_tab PIPELINED;

    -- Orthologe eines menschlichen Gens in Maus und Hefe.
    FUNCTION orthologs_of (p_gene VARCHAR2) RETURN ortholog_tab PIPELINED;

END synlet;
/

CREATE OR REPLACE PACKAGE BODY synlet AS

    FUNCTION find_human_gene (p_gene VARCHAR2) RETURN NUMBER IS
        v_id gene.gene_id%TYPE;
    BEGIN
        -- zuerst als Entrez-ID
        IF REGEXP_LIKE(p_gene, '^[0-9]+$') THEN
            SELECT MIN(gene_id) INTO v_id FROM gene
            WHERE entrez_id = TO_NUMBER(p_gene) AND tax_id = 9606;
            IF v_id IS NOT NULL THEN
                RETURN v_id;
            END IF;
        END IF;

        -- dann als offizielles Symbol, zuletzt als Synonym
        FOR v_type IN (SELECT 'SYMBOL' AS t FROM dual UNION ALL SELECT 'SYNONYM' FROM dual) LOOP
            SELECT MIN(gi.gene_id) INTO v_id
            FROM gene_identifier gi
            JOIN gene g ON g.gene_id = gi.gene_id
            WHERE g.tax_id = 9606
              AND gi.id_type = v_type.t
              AND UPPER(gi.id_value) = UPPER(p_gene);
            EXIT WHEN v_id IS NOT NULL;
        END LOOP;

        IF v_id IS NULL THEN
            RAISE NO_DATA_FOUND;
        END IF;
        RETURN v_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20001, 'Menschliches Gen "' || p_gene || '" nicht gefunden');
    END find_human_gene;


    FUNCTION sl_partners (p_gene VARCHAR2, p_max_level NUMBER DEFAULT 3) RETURN partner_tab PIPELINED IS
        v_x   gene.gene_id%TYPE := find_human_gene(p_gene);
        v_row partner_rec;
    BEGIN
        FOR r IN (
            WITH pair AS (                    -- nur die gewünschten Interaktionstypen
                SELECT p.*, s.evidence_level
                FROM v_gi_pair p
                JOIN experimental_system s ON s.system_id = p.system_id
                WHERE s.evidence_level <= p_max_level
            ),
            direct AS (                       -- Weg 1: Paar direkt im Menschen
                SELECT p.partner_id AS human_partner, 9606 AS tax,
                       CAST(NULL AS NUMBER) AS model_x, CAST(NULL AS NUMBER) AS model_p,
                       p.system_id, p.evidence_level, p.interaction_id, p.pubmed_id
                FROM pair p
                JOIN gene g ON g.gene_id = p.partner_id AND g.tax_id = 9606
                WHERE p.gene_id = v_x AND p.partner_id <> v_x
            ),
            via AS (                          -- Weg 2: über Orthologe in Maus/Hefe
                SELECT hp.human_id, ox.model_tax, ox.model_id, p.partner_id,
                       p.system_id, p.evidence_level, p.interaction_id, p.pubmed_id
                FROM v_human_ortholog ox
                JOIN pair p              ON p.gene_id = ox.model_id
                JOIN gene gp             ON gp.gene_id = p.partner_id AND gp.tax_id = ox.model_tax
                JOIN v_human_ortholog hp ON hp.model_id = p.partner_id AND hp.model_tax = ox.model_tax
                WHERE ox.human_id = v_x AND hp.human_id <> v_x
            ),
            evidence AS (
                SELECT * FROM direct
                UNION ALL
                SELECT * FROM via
            )
            SELECT gh.entrez_id AS human_partner, gh.official_symbol AS partner_symbol, s.name AS interaction_type,
                   e.evidence_level, o.scientific_name AS evidence_organism,
                   gx.official_symbol AS model_gene_x, gp.official_symbol AS model_partner,
                   COUNT(DISTINCT e.interaction_id) AS n_interactions,
                   COUNT(DISTINCT e.pubmed_id) AS n_publications,
                   es.is_essential
            FROM evidence e
            JOIN v_gene gh             ON gh.gene_id = e.human_partner
            JOIN organism o            ON o.tax_id = e.tax
            JOIN experimental_system s ON s.system_id = e.system_id
            LEFT JOIN v_gene gx        ON gx.gene_id = e.model_x
            LEFT JOIN v_gene gp        ON gp.gene_id = e.model_p
            LEFT JOIN essentiality es  ON es.gene_id = e.human_partner
            GROUP BY gh.entrez_id, gh.official_symbol, s.name, e.evidence_level, o.scientific_name,
                     gx.official_symbol, gp.official_symbol, es.is_essential
            ORDER BY gh.official_symbol, e.evidence_level, o.scientific_name
        ) LOOP
            v_row.partner_entrez    := r.human_partner;
            v_row.partner_symbol    := r.partner_symbol;
            v_row.interaction_type  := r.interaction_type;
            v_row.evidence_level    := r.evidence_level;
            v_row.evidence_organism := r.evidence_organism;
            v_row.model_gene_x      := r.model_gene_x;
            v_row.model_partner     := r.model_partner;
            v_row.n_interactions    := r.n_interactions;
            v_row.n_publications    := r.n_publications;
            v_row.is_essential      := r.is_essential;
            PIPE ROW (v_row);
        END LOOP;
        RETURN;
    END sl_partners;


    FUNCTION sl_candidates (p_gene VARCHAR2, p_max_level NUMBER DEFAULT 3) RETURN candidate_tab PIPELINED IS
        v_row candidate_rec;
    BEGIN
        FOR r IN (
            WITH s AS (
                SELECT * FROM TABLE(synlet.sl_partners(p_gene, p_max_level))
            ),
            types AS (                        -- Typen pro Partner, nach Stärke geordnet
                SELECT t.partner_entrez,
                       MIN(t.evidence_level) AS best_level,
                       LISTAGG(t.interaction_type, ', ') WITHIN GROUP (ORDER BY t.evidence_level) AS type_list
                FROM (SELECT DISTINCT partner_entrez, interaction_type, evidence_level FROM s) t
                GROUP BY t.partner_entrez
            )
            SELECT s.partner_entrez, s.partner_symbol,
                   (SELECT x.name FROM experimental_system x WHERE x.evidence_level = t.best_level) AS strongest,
                   t.type_list,
                   COUNT(DISTINCT s.evidence_organism) AS n_organisms,
                   LISTAGG(DISTINCT s.evidence_organism, ', ') WITHIN GROUP (ORDER BY s.evidence_organism) AS organisms,
                   SUM(s.n_interactions) AS n_interactions,
                   SUM(s.n_publications) AS n_publications,
                   s.is_essential
            FROM s
            JOIN types t ON t.partner_entrez = s.partner_entrez
            GROUP BY s.partner_entrez, s.partner_symbol, s.is_essential, t.best_level, t.type_list
            ORDER BY t.best_level,
                     COUNT(DISTINCT s.evidence_organism) DESC,
                     CASE s.is_essential WHEN 0 THEN 0 ELSE 1 END,
                     SUM(s.n_interactions) DESC,
                     s.partner_symbol
        ) LOOP
            v_row.partner_entrez     := r.partner_entrez;
            v_row.partner_symbol     := r.partner_symbol;
            v_row.strongest_evidence := r.strongest;
            v_row.interaction_types  := r.type_list;
            v_row.n_organisms        := r.n_organisms;
            v_row.organisms          := r.organisms;
            v_row.n_interactions     := r.n_interactions;
            v_row.n_publications     := r.n_publications;
            v_row.is_essential       := r.is_essential;
            v_row.bewertung := CASE r.is_essential
                                   WHEN 0 THEN 'Kandidat (nicht essentiell)'
                                   WHEN 1 THEN 'Vorsicht: essentiell, Hemmung schadet auch gesunden Zellen'
                                   ELSE 'Essentiality unbekannt'
                               END;
            PIPE ROW (v_row);
        END LOOP;
        RETURN;
    END sl_candidates;


    FUNCTION orthologs_of (p_gene VARCHAR2) RETURN ortholog_tab PIPELINED IS
        v_x   gene.gene_id%TYPE := find_human_gene(p_gene);
        v_row ortholog_rec;
    BEGIN
        FOR r IN (
            SELECT o.scientific_name, g.entrez_id, g.official_symbol
            FROM v_human_ortholog v
            JOIN v_gene g   ON g.gene_id = v.model_id
            JOIN organism o ON o.tax_id = v.model_tax
            WHERE v.human_id = v_x
            ORDER BY o.scientific_name, g.official_symbol
        ) LOOP
            v_row.organism     := r.scientific_name;
            v_row.model_entrez := r.entrez_id;
            v_row.model_symbol := r.official_symbol;
            PIPE ROW (v_row);
        END LOOP;
        RETURN;
    END orthologs_of;

END synlet;
/
