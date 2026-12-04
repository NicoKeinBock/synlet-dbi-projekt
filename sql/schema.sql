-- SynLet – Datenbankschema (Oracle, ab Version 19c)
-- Entspricht docs/datenmodell/ERD.md. Jedes Gen hat einen eigenen Schlüssel gene_id; alle IDs
-- aus den Quellen (Entrez-ID, Symbol, BioGRID-ID, ...) stehen in gene_identifier.
-- Keine TEXT- oder BOOLEAN-Spalten: Wahrheitswerte sind NUMBER(1) mit 0/1.

-- Alte Tabellen entfernen (auch die aus früheren Versionen des Modells)
BEGIN
    FOR t IN (SELECT table_name FROM user_tables
              WHERE table_name IN ('ESSENTIALITY_EVIDENCE', 'ESSENTIALITY', 'ORTHOLOGY', 'INTERACTION',
                                   'DATA_SOURCE', 'PUBLICATION', 'EXPERIMENTAL_SYSTEM', 'GENE_IDENTIFIER',
                                   'GENE', 'ORGANISM', 'OMA_PROTEIN', 'GENE_ACCESSION', 'GENE_SYNONYM',
                                   'INTERACTION_PHENOTYPE', 'ONTOLOGY_TERM'))
    LOOP
        EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
    END LOOP;
END;
/

CREATE TABLE organism (
    tax_id          NUMBER(7)     CONSTRAINT organism_pk PRIMARY KEY,   -- NCBI Taxonomy: 9606, 10090, 559292
    scientific_name VARCHAR2(100) NOT NULL,
    common_name     VARCHAR2(50)
);

CREATE TABLE gene (
    gene_id NUMBER(10) CONSTRAINT gene_pk PRIMARY KEY,                  -- eigener Schlüssel
    tax_id  NUMBER(7)  NOT NULL CONSTRAINT gene_organism_fk REFERENCES organism (tax_id)
);

-- Alle IDs eines Gens: ENTREZ (NCBI Entrez Gene ID, verbindet die Quellen), SYMBOL (z. B. BRCA1),
-- BIOGRID, SYSTEMATIC_NAME (Hefe-ORF) und SYNONYM
CREATE TABLE gene_identifier (
    gene_id  NUMBER(10)    NOT NULL CONSTRAINT gene_identifier_gene_fk REFERENCES gene (gene_id) ON DELETE CASCADE,
    id_type  VARCHAR2(20)  NOT NULL CONSTRAINT gene_identifier_type_ck
                                    CHECK (id_type IN ('ENTREZ', 'SYMBOL', 'BIOGRID', 'SYSTEMATIC_NAME', 'SYNONYM')),
    id_value VARCHAR2(150) NOT NULL,
    CONSTRAINT gene_identifier_pk PRIMARY KEY (gene_id, id_type, id_value)
);

-- Interaktionstyp mit Stärke der Evidenz (1 = stärkste)
CREATE TABLE experimental_system (
    system_id      NUMBER(3)    CONSTRAINT experimental_system_pk PRIMARY KEY,
    name           VARCHAR2(50) NOT NULL,
    system_type    VARCHAR2(20) NOT NULL,                                -- genetic / physical
    psi_mi_code    VARCHAR2(10) CONSTRAINT experimental_system_psi_uk UNIQUE,
    evidence_level NUMBER(1)    NOT NULL CONSTRAINT experimental_system_level_ck CHECK (evidence_level BETWEEN 1 AND 9)
);

CREATE TABLE publication (
    pubmed_id    NUMBER(9)     CONSTRAINT publication_pk PRIMARY KEY,
    first_author VARCHAR2(100),
    pub_year     NUMBER(4)
);

CREATE TABLE data_source (
    source_id     NUMBER(3)     CONSTRAINT data_source_pk PRIMARY KEY,
    name          VARCHAR2(30)  NOT NULL,                                -- BioGRID, OMA, SNAP BioData
    release       VARCHAR2(20)  NOT NULL,                                -- 5.0.263 / 4.4.225 / Datum
    file_name     VARCHAR2(150) NOT NULL,
    download_date DATE
);

CREATE TABLE interaction (
    interaction_id  NUMBER(10)     CONSTRAINT interaction_pk PRIMARY KEY,   -- BioGRID Interaction ID
    gene_a_id       NUMBER(10)     NOT NULL CONSTRAINT interaction_gene_a_fk REFERENCES gene (gene_id),
    gene_b_id       NUMBER(10)     NOT NULL CONSTRAINT interaction_gene_b_fk REFERENCES gene (gene_id),
    system_id       NUMBER(3)      NOT NULL CONSTRAINT interaction_system_fk REFERENCES experimental_system (system_id),
    pubmed_id       NUMBER(9)      CONSTRAINT interaction_publication_fk REFERENCES publication (pubmed_id),
    source_id       NUMBER(3)      NOT NULL CONSTRAINT interaction_source_fk REFERENCES data_source (source_id),
    throughput      VARCHAR2(40),                                        -- High/Low Throughput
    score           NUMBER(12, 9),
    qualifications  VARCHAR2(1000),
    source_database VARCHAR2(20)                                         -- BIOGRID / POMBASE
);

-- Orthologe Genpaare (Quelle: OMA, über die Entrez-IDs zugeordnet)
CREATE TABLE orthology (
    human_gene_id NUMBER(10) NOT NULL CONSTRAINT orthology_human_fk REFERENCES gene (gene_id),
    model_gene_id NUMBER(10) NOT NULL CONSTRAINT orthology_model_fk REFERENCES gene (gene_id),   -- Maus oder Hefe
    CONSTRAINT orthology_pk PRIMARY KEY (human_gene_id, model_gene_id)
);

CREATE TABLE essentiality (
    gene_id      NUMBER(10) CONSTRAINT essentiality_pk PRIMARY KEY
                            CONSTRAINT essentiality_gene_fk REFERENCES gene (gene_id),
    is_essential NUMBER(1)  NOT NULL CONSTRAINT essentiality_flag_ck CHECK (is_essential IN (0, 1))   -- 1 = essentiell
);

CREATE TABLE essentiality_evidence (
    gene_id   NUMBER(10) NOT NULL CONSTRAINT ess_evidence_ess_fk REFERENCES essentiality (gene_id) ON DELETE CASCADE,
    pubmed_id NUMBER(9)  NOT NULL CONSTRAINT ess_evidence_publication_fk REFERENCES publication (pubmed_id),
    CONSTRAINT essentiality_evidence_pk PRIMARY KEY (gene_id, pubmed_id)
);

CREATE INDEX interaction_gene_a_ix   ON interaction (gene_a_id);
CREATE INDEX interaction_gene_b_ix   ON interaction (gene_b_id);
CREATE INDEX orthology_model_ix      ON orthology (model_gene_id);
CREATE INDEX gene_identifier_val_ix  ON gene_identifier (id_type, UPPER(id_value));
-- Eine Entrez-ID gehört zu genau einem Gen; jedes Gen hat höchstens eine Entrez-ID und ein Symbol
CREATE UNIQUE INDEX gene_identifier_entrez_uk ON gene_identifier (CASE WHEN id_type = 'ENTREZ' THEN id_value END);
CREATE UNIQUE INDEX gene_identifier_single_uk ON gene_identifier (
    CASE WHEN id_type IN ('ENTREZ', 'SYMBOL') THEN gene_id END,
    CASE WHEN id_type IN ('ENTREZ', 'SYMBOL') THEN id_type END);

-- ------------------------------------------------------------------ Stammdaten

INSERT INTO organism (tax_id, scientific_name, common_name) VALUES (9606,   'Homo sapiens',                   'Mensch');
INSERT INTO organism (tax_id, scientific_name, common_name) VALUES (10090,  'Mus musculus',                   'Hausmaus');
INSERT INTO organism (tax_id, scientific_name, common_name) VALUES (559292, 'Saccharomyces cerevisiae S288c', 'Bierhefe');

INSERT INTO experimental_system VALUES (1, 'Synthetic Lethality',     'genetic', 'MI:2370', 1);
INSERT INTO experimental_system VALUES (2, 'Synthetic Growth Defect', 'genetic', 'MI:2369', 2);
INSERT INTO experimental_system VALUES (3, 'Negative Genetic',        'genetic', 'MI:2373', 3);

INSERT INTO data_source VALUES (1, 'BioGRID', '5.0.263', 'BIOGRID-SYSTEM-Synthetic_Lethality-5.0.263.tab3.txt', DATE '2026-11-27');
INSERT INTO data_source VALUES (2, 'BioGRID', '4.4.225', 'BIOGRID-ORGANISM-Homo_sapiens-4.4.225.mitab.txt', DATE '2026-11-27');
INSERT INTO data_source VALUES (3, 'BioGRID', '4.4.225', 'BIOGRID-ORGANISM-Mus_musculus-4.4.225.mitab.txt', DATE '2026-11-27');
INSERT INTO data_source VALUES (4, 'BioGRID', '4.4.225', 'BIOGRID-ORGANISM-Saccharomyces_cerevisiae_S288c-4.4.225.mitab.txt', DATE '2026-11-27');
INSERT INTO data_source VALUES (5, 'OMA', '2026-11-27', 'OMA-Pairs_HUMAN-MOUSE_EntrezGene.csv', DATE '2026-11-27');
INSERT INTO data_source VALUES (6, 'OMA', '2026-11-27', 'OMA-Pairs_HUMAN-YEAST_EntrezGene.csv', DATE '2026-11-27');
INSERT INTO data_source VALUES (7, 'SNAP BioData', '2026-11-27', 'G-HumanEssential.tsv', DATE '2026-11-27');

COMMIT;
