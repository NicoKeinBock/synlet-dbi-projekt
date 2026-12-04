-- SQL*Loader: lädt build/orthology.csv (von scripts/prepare_import.py) in die Tabelle orthology.
-- Aufruf aus dem Repo-Ordner, siehe scripts/load_oracle.sh
OPTIONS (SKIP=1, ERRORS=0, ROWS=5000, BINDSIZE=4000000, READSIZE=4000000)
LOAD DATA
CHARACTERSET AL32UTF8
INFILE 'build/orthology.csv'
APPEND
INTO TABLE orthology
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
    (human_entrez_id, model_entrez_id, rel_type)
