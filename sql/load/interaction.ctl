-- SQL*Loader: lädt build/interaction.csv (von scripts/prepare_import.py) in die Tabelle interaction.
-- Aufruf aus dem Repo-Ordner, siehe scripts/load_oracle.sh
OPTIONS (SKIP=1, ERRORS=0, ROWS=5000, BINDSIZE=4000000, READSIZE=4000000)
LOAD DATA
CHARACTERSET AL32UTF8
INFILE 'build/interaction.csv'
APPEND
INTO TABLE interaction
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
    (interaction_id, gene_a_id, gene_b_id, system_id, pubmed_id, source_id, throughput,
     score "TO_NUMBER(:score, '99999D999999999', 'NLS_NUMERIC_CHARACTERS=''.,''')",
     qualifications CHAR(1000), source_database)
