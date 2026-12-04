-- SQL*Loader: lädt build/gene.csv (von scripts/prepare_import.py) in die Tabelle gene.
-- Aufruf aus dem Repo-Ordner, siehe scripts/load_oracle.sh
OPTIONS (SKIP=1, ERRORS=0, ROWS=5000, BINDSIZE=4000000, READSIZE=4000000)
LOAD DATA
CHARACTERSET AL32UTF8
INFILE 'build/gene.csv'
APPEND
INTO TABLE gene
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
    (entrez_id, tax_id, official_symbol)
