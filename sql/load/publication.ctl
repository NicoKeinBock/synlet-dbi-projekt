-- SQL*Loader: lädt build/publication.csv (von scripts/prepare_import.py) in die Tabelle publication.
-- Aufruf aus dem Repo-Ordner, siehe scripts/load_oracle.sh
OPTIONS (SKIP=1, ERRORS=0, ROWS=5000, BINDSIZE=4000000, READSIZE=4000000)
LOAD DATA
CHARACTERSET AL32UTF8
INFILE 'build/publication.csv'
APPEND
INTO TABLE publication
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
    (pubmed_id, first_author, pub_year)
