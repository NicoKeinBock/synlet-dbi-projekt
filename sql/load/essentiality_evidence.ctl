-- SQL*Loader: lädt build/essentiality_evidence.csv (von scripts/prepare_import.py) in die Tabelle essentiality_evidence.
-- Aufruf aus dem Repo-Ordner, siehe scripts/load_oracle.sh
OPTIONS (SKIP=1, ERRORS=0, ROWS=5000, BINDSIZE=4000000, READSIZE=4000000)
LOAD DATA
CHARACTERSET AL32UTF8
INFILE 'build/essentiality_evidence.csv'
APPEND
INTO TABLE essentiality_evidence
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
    (entrez_id, pubmed_id)
