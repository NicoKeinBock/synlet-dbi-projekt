-- SynLet – Abfragen (Oracle, ab Version 19c)
-- Voraussetzung: schema.sql, der Import (scripts/load_oracle.sh) und procedures.sql.
-- Interaktionstypen nach Stärke (experimental_system.evidence_level):
--   1 Synthetic Lethality, 2 Synthetic Growth Defect, 3 Negative Genetic
-- Gen X steht in den Abfragen 1–4 und 12 als 'BRCA1': dort ändern.

-- 1. Kernfrage: Kandidaten für Gen X aus allen drei Interaktionstypen, nach Eignung sortiert
SELECT * FROM TABLE(synlet.sl_candidates('BRCA1'));

-- 2. Nur geeignete Ziele: nicht essentiell, stärkste Evidenz zuerst
SELECT partner_symbol, strongest_evidence, organisms, n_interactions, n_publications
FROM TABLE(synlet.sl_candidates('BRCA1'))
WHERE is_essential = 0;

-- 3. Detail: jede Evidenz einzeln (Interaktionstyp, direkt oder über welches Orthologenpaar)
SELECT * FROM TABLE(synlet.sl_partners('BRCA1'));

-- 4. Orthologe von Gen X in Maus und Hefe
SELECT * FROM TABLE(synlet.orthologs_of('BRCA1'));

-- 5. Anzahl Interaktionen pro Typ und Organismus(-paar)
SELECT s.name AS interaction_type, oa.scientific_name AS organism_a, ob.scientific_name AS organism_b,
       COUNT(*) AS interaktionen
FROM interaction i
JOIN experimental_system s ON s.system_id = i.system_id
JOIN v_gene ga ON ga.gene_id = i.gene_a_id
JOIN v_gene gb ON gb.gene_id = i.gene_b_id
JOIN organism oa ON oa.tax_id = ga.tax_id
JOIN organism ob ON ob.tax_id = gb.tax_id
GROUP BY s.evidence_level, s.name, oa.scientific_name, ob.scientific_name
ORDER BY s.evidence_level, interaktionen DESC;

-- 6. Gene mit den meisten SL-Partnern pro Organismus (Top 5, nur Synthetic Lethality)
SELECT organism, symbol, partner
FROM (
    SELECT o.scientific_name AS organism, g.official_symbol AS symbol,
           COUNT(DISTINCT p.partner_id) AS partner,
           RANK() OVER (PARTITION BY o.scientific_name ORDER BY COUNT(DISTINCT p.partner_id) DESC) AS rang
    FROM v_gi_pair p
    JOIN experimental_system s ON s.system_id = p.system_id AND s.evidence_level = 1
    JOIN v_gene g     ON g.gene_id = p.gene_id
    JOIN organism o ON o.tax_id = g.tax_id
    GROUP BY o.scientific_name, g.official_symbol
)
WHERE rang <= 5
ORDER BY organism, partner DESC;

-- 7. Konservierte Paare: interagieren im Menschen UND ihre Orthologe in Maus oder Hefe,
--    mit dem Interaktionstyp auf beiden Seiten (SL in beiden = stärkster Beleg)
WITH human AS (                    -- menschliche Paare mit den Orthologen des ersten Gens
    SELECT /*+ MATERIALIZE */ DISTINCT p.gene_id AS h1, p.partner_id AS h2, p.system_id,
           o1.model_id AS m1, o1.model_tax
    FROM v_gi_pair p
    JOIN v_gene g1 ON g1.gene_id = p.gene_id    AND g1.tax_id = 9606
    JOIN v_gene g2 ON g2.gene_id = p.partner_id AND g2.tax_id = 9606
    JOIN v_human_ortholog o1 ON o1.human_id = p.gene_id
    WHERE g1.official_symbol < g2.official_symbol
),
mapped AS (                        -- ... und den Orthologen des zweiten Gens im selben Organismus
    SELECT /*+ MATERIALIZE */ DISTINCT h.h1, h.h2, h.system_id, h.m1, o2.model_id AS m2, h.model_tax
    FROM human h
    JOIN v_human_ortholog o2 ON o2.human_id = h.h2 AND o2.model_tax = h.model_tax
)
SELECT DISTINCT gh1.official_symbol AS gen_1, gh2.official_symbol AS gen_2, sh.name AS typ_mensch,
       org.scientific_name AS bestaetigt_in, gm1.official_symbol AS ortholog_1,
       gm2.official_symbol AS ortholog_2, sm.name AS typ_modell,
       sh.evidence_level + sm.evidence_level AS staerke
FROM mapped m
JOIN v_gi_pair mp ON mp.gene_id = m.m1 AND mp.partner_id = m.m2
JOIN experimental_system sh ON sh.system_id = m.system_id
JOIN experimental_system sm ON sm.system_id = mp.system_id
JOIN v_gene gh1 ON gh1.gene_id = m.h1
JOIN v_gene gh2 ON gh2.gene_id = m.h2
JOIN v_gene gm1 ON gm1.gene_id = m.m1
JOIN v_gene gm2 ON gm2.gene_id = m.m2
JOIN organism org ON org.tax_id = m.model_tax
ORDER BY staerke, gen_1, gen_2, bestaetigt_in;

-- 8. Wie viele Gene aus Maus/Hefe lassen sich auf den Menschen übertragen? (pro Typ)
SELECT o.scientific_name, s.name AS interaction_type,
       COUNT(DISTINCT g.gene_id) AS gene,
       COUNT(DISTINCT CASE WHEN v.human_id IS NOT NULL THEN g.gene_id END) AS mit_menschlichem_ortholog
FROM gene g
JOIN organism o ON o.tax_id = g.tax_id
JOIN (SELECT DISTINCT gene_id, system_id FROM v_gi_pair) p ON p.gene_id = g.gene_id
JOIN experimental_system s ON s.system_id = p.system_id
LEFT JOIN v_human_ortholog v ON v.model_id = g.gene_id
WHERE g.tax_id <> 9606
GROUP BY o.scientific_name, s.evidence_level, s.name
ORDER BY o.scientific_name, s.evidence_level;

-- 9. Anteil essentieller Gene unter den menschlichen Genen je Interaktionstyp
SELECT s.name AS interaction_type,
       CASE e.is_essential WHEN 1 THEN 'essentiell' WHEN 0 THEN 'nicht essentiell'
            ELSE 'unbekannt' END AS essentiality,
       COUNT(DISTINCT g.gene_id) AS gene
FROM gene g
JOIN (SELECT DISTINCT gene_id, system_id FROM v_gi_pair) p ON p.gene_id = g.gene_id
JOIN experimental_system s ON s.system_id = p.system_id
LEFT JOIN essentiality e ON e.gene_id = g.gene_id
WHERE g.tax_id = 9606
GROUP BY s.evidence_level, s.name, e.is_essential
ORDER BY s.evidence_level, gene DESC;

-- 10. Orthologie-Paare pro Modellorganismus, mit Anzahl beteiligter Gene
SELECT o.scientific_name, COUNT(*) AS paare,
       COUNT(DISTINCT v.human_id) AS menschliche_gene,
       COUNT(DISTINCT v.model_id) AS modell_gene
FROM v_human_ortholog v
JOIN organism o ON o.tax_id = v.model_tax
GROUP BY o.scientific_name
ORDER BY o.scientific_name;

-- 11. Publikationen mit den meisten Interaktionen, mit den enthaltenen Typen
SELECT p.pubmed_id, p.first_author, p.pub_year, COUNT(*) AS interaktionen,
       LISTAGG(DISTINCT s.name, ', ') WITHIN GROUP (ORDER BY s.name) AS typen
FROM interaction i
JOIN publication p ON p.pubmed_id = i.pubmed_id
JOIN experimental_system s ON s.system_id = i.system_id
GROUP BY p.pubmed_id, p.first_author, p.pub_year
ORDER BY interaktionen DESC
FETCH FIRST 10 ROWS ONLY;

-- 12. Nur Synthetic Lethality: Kandidaten für Gen X mit der stärksten Evidenz
--     (zweiter Parameter = höchstes evidence_level: 1 = nur SL, 2 = SL + Growth Defect)
SELECT * FROM TABLE(synlet.sl_candidates('BRCA1', 1));
