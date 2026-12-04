-- SynLet – Abfragen (PostgreSQL)
-- Voraussetzung: schema.sql, import.sql und procedures.sql wurden ausgeführt.
-- Interaktionstypen nach Stärke (evidence_level in v_gi_system):
--   1 Synthetic Lethality, 2 Synthetic Growth Defect, 3 Negative Genetic
-- Gen X für die Abfragen 1–4 und 13 hier ändern:
\set gen_x 'BRCA1'

-- 1. Kernfrage: Kandidaten für Gen X aus allen drei Interaktionstypen, nach Eignung sortiert
SELECT * FROM sl_candidates(:'gen_x');

-- 2. Nur geeignete Ziele: nicht essentiell, stärkste Evidenz zuerst
SELECT partner_symbol, strongest_evidence, organisms, n_interactions, n_publications
FROM sl_candidates(:'gen_x')
WHERE is_essential IS FALSE;

-- 3. Detail: jede Evidenz einzeln (Interaktionstyp, direkt oder über welches Orthologenpaar)
SELECT * FROM sl_partners(:'gen_x');

-- 4. Orthologe von Gen X in Maus und Hefe
SELECT * FROM orthologs_of(:'gen_x');

-- 5. Anzahl Interaktionen pro Typ und Organismus(-paar)
SELECT s.name AS interaction_type, oa.scientific_name AS organism_a, ob.scientific_name AS organism_b,
       count(*) AS interaktionen
FROM interaction i
JOIN v_gi_system s ON s.system_id = i.system_id
JOIN gene ga ON ga.entrez_id = i.gene_a_id
JOIN gene gb ON gb.entrez_id = i.gene_b_id
JOIN organism oa ON oa.tax_id = ga.tax_id
JOIN organism ob ON ob.tax_id = gb.tax_id
GROUP BY s.evidence_level, s.name, oa.scientific_name, ob.scientific_name
ORDER BY s.evidence_level, interaktionen DESC;

-- 6. Gene mit den meisten SL-Partnern pro Organismus (Top 5, nur Synthetic Lethality)
SELECT organism, symbol, partner
FROM (
    SELECT o.scientific_name AS organism, g.official_symbol AS symbol,
           count(DISTINCT p.partner_id) AS partner,
           rank() OVER (PARTITION BY o.scientific_name ORDER BY count(DISTINCT p.partner_id) DESC) AS rang
    FROM v_gi_pair p
    JOIN v_gi_system s ON s.system_id = p.system_id AND s.evidence_level = 1
    JOIN gene g     ON g.entrez_id = p.gene_id
    JOIN organism o ON o.tax_id = g.tax_id
    GROUP BY o.scientific_name, g.official_symbol
) t
WHERE rang <= 5
ORDER BY organism, partner DESC;

-- 7. Konservierte Paare: interagieren im Menschen UND ihre Orthologe in Maus oder Hefe,
--    mit dem Interaktionstyp auf beiden Seiten (SL in beiden = stärkster Beleg)
WITH human AS MATERIALIZED (       -- menschliche Paare mit den Orthologen des ersten Gens
    SELECT DISTINCT p.gene_id AS h1, p.partner_id AS h2, p.system_id, o1.model_id AS m1, o1.model_tax
    FROM v_gi_pair p
    JOIN gene g1 ON g1.entrez_id = p.gene_id    AND g1.tax_id = 9606
    JOIN gene g2 ON g2.entrez_id = p.partner_id AND g2.tax_id = 9606
    JOIN v_human_ortholog o1 ON o1.human_id = p.gene_id
    WHERE g1.official_symbol < g2.official_symbol
),
mapped AS MATERIALIZED (           -- ... und den Orthologen des zweiten Gens im selben Organismus
    SELECT DISTINCT h.h1, h.h2, h.system_id, h.m1, o2.model_id AS m2, h.model_tax
    FROM human h
    JOIN v_human_ortholog o2 ON o2.human_id = h.h2 AND o2.model_tax = h.model_tax
)
SELECT DISTINCT gh1.official_symbol AS gen_1, gh2.official_symbol AS gen_2, sh.name AS typ_mensch,
       org.scientific_name AS bestaetigt_in, gm1.official_symbol AS ortholog_1,
       gm2.official_symbol AS ortholog_2, sm.name AS typ_modell,
       sh.evidence_level + sm.evidence_level AS staerke
FROM mapped m
JOIN v_gi_pair mp ON mp.gene_id = m.m1 AND mp.partner_id = m.m2
JOIN v_gi_system sh ON sh.system_id = m.system_id
JOIN v_gi_system sm ON sm.system_id = mp.system_id
JOIN gene gh1 ON gh1.entrez_id = m.h1
JOIN gene gh2 ON gh2.entrez_id = m.h2
JOIN gene gm1 ON gm1.entrez_id = m.m1
JOIN gene gm2 ON gm2.entrez_id = m.m2
JOIN organism org ON org.tax_id = m.model_tax
ORDER BY staerke, gen_1, gen_2, bestaetigt_in;

-- 8. Wie viele Gene aus Maus/Hefe lassen sich auf den Menschen übertragen? (pro Typ)
SELECT o.scientific_name, s.name AS interaction_type,
       count(DISTINCT g.entrez_id) AS gene,
       count(DISTINCT g.entrez_id) FILTER (WHERE v.human_id IS NOT NULL) AS mit_menschlichem_ortholog
FROM gene g
JOIN organism o ON o.tax_id = g.tax_id
JOIN (SELECT DISTINCT gene_id, system_id FROM v_gi_pair) p ON p.gene_id = g.entrez_id
JOIN v_gi_system s ON s.system_id = p.system_id
LEFT JOIN v_human_ortholog v ON v.model_id = g.entrez_id
WHERE g.tax_id <> 9606
GROUP BY o.scientific_name, s.evidence_level, s.name
ORDER BY o.scientific_name, s.evidence_level;

-- 9. Anteil essentieller Gene unter den menschlichen Genen je Interaktionstyp
SELECT s.name AS interaction_type,
       CASE e.is_essential WHEN TRUE THEN 'essentiell' WHEN FALSE THEN 'nicht essentiell'
            ELSE 'unbekannt' END AS essentiality,
       count(DISTINCT g.entrez_id) AS gene
FROM gene g
JOIN (SELECT DISTINCT gene_id, system_id FROM v_gi_pair) p ON p.gene_id = g.entrez_id
JOIN v_gi_system s ON s.system_id = p.system_id
LEFT JOIN essentiality e ON e.entrez_id = g.entrez_id
WHERE g.tax_id = 9606
GROUP BY s.evidence_level, s.name, 2
ORDER BY s.evidence_level, gene DESC;

-- 10. Verteilung der Orthologie-Typen pro Modellorganismus
SELECT o.scientific_name, v.rel_type, count(*) AS paare
FROM v_human_ortholog v
JOIN organism o ON o.tax_id = v.model_tax
GROUP BY o.scientific_name, v.rel_type
ORDER BY o.scientific_name, v.rel_type;

-- 11. Häufigste Phänotypen (nur SL-Interaktionen aus tab3 haben Phänotypen)
SELECT t.term_id, t.name, count(*) AS interaktionen
FROM interaction_phenotype ip
JOIN ontology_term t ON t.term_id = ip.term_id
GROUP BY t.term_id, t.name
ORDER BY interaktionen DESC
LIMIT 10;

-- 12. Publikationen mit den meisten Interaktionen, mit den enthaltenen Typen
SELECT p.pubmed_id, p.first_author, p.pub_year, count(*) AS interaktionen,
       string_agg(DISTINCT s.name, ', ') AS typen
FROM interaction i
JOIN publication p ON p.pubmed_id = i.pubmed_id
JOIN experimental_system s ON s.system_id = i.system_id
GROUP BY p.pubmed_id, p.first_author, p.pub_year
ORDER BY interaktionen DESC
LIMIT 10;

-- 13. Nur Synthetic Lethality: Kandidaten für Gen X mit der stärksten Evidenz
--     (zweiter Parameter = höchstes evidence_level: 1 = nur SL, 2 = SL + Growth Defect)
SELECT * FROM sl_candidates(:'gen_x', 1);
