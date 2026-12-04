-- SQL*Loader: lädt build/gene_identifier.csv (von scripts/prepare_import.py) in die Tabelle gene_identifier.
-- Aufruf aus dem Repo-Ordner, siehe scripts/load_oracle.sh
OPTIONS (SKIP=1, ERRORS=0, ROWS=5000, BINDSIZE=4000000, READSIZE=4000000)
LOAD DATA
CHARACTERSET AL32UTF8
INFILE 'build/gene_identifier.csv'
APPEND
INTO TABLE gene_identifier
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
    (entrez_id, id_type, id_value)
