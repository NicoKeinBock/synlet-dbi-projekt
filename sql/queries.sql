-- SynLet – Abfragen (Oracle, ab Version 19c)
-- Voraussetzung: schema.sql, der Import (scripts/load_oracle.sh) und procedures.sql.
-- Interaktionstypen nach Stärke (experimental_system.evidence_level):
--   1 Synthetic Lethality, 2 Negative Genetic, 3 Synthetic Growth Defect
-- Gen X ist in Abschnitt 1 'BRCA1', in Abschnitt 2 'SMARCA4' und in Abschnitt 3 'FEN1': dort ändern.

-- ==================================================================
-- Abschnitt 1: BRCA1
-- ==================================================================

-- 1.1 Kernfrage: Liste der Gene, die zu Gen X passen (Rang, Gen, Interaktionstyp)
SELECT * FROM TABLE(synlet.sl_candidates('BRCA1'));

-- 1.2 Nur geeignete Ziele: dieselbe Liste ohne essentielle Gene
SELECT c.rang, c.gen, c.typ
FROM TABLE(synlet.sl_candidates('BRCA1')) c
WHERE EXISTS (SELECT 1
              FROM v_gene g
              JOIN essentiality e ON e.gene_id = g.gene_id
              WHERE g.official_symbol = c.gen AND g.tax_id = 9606 AND e.is_essential = 0)
ORDER BY c.rang;

-- 1.3 Detail: jede Evidenz einzeln (Interaktionstyp, direkt oder über welches Orthologenpaar)
SELECT * FROM TABLE(synlet.sl_partners('BRCA1'));

-- 1.4 Nur Synthetic Lethality: Kandidaten für Gen X mit der stärksten Evidenz
--     (zweiter Parameter = höchstes evidence_level: 1 = nur SL, 2 = SL + Negative Genetic)
SELECT * FROM TABLE(synlet.sl_candidates('BRCA1', 1));

-- ==================================================================
-- Abschnitt 2: SMARCA4
-- ==================================================================

-- 2.1 Kernfrage: Liste der Gene, die zu Gen X passen (Rang, Gen, Interaktionstyp)
SELECT * FROM TABLE(synlet.sl_candidates('SMARCA4'));

-- 2.2 Nur geeignete Ziele: dieselbe Liste ohne essentielle Gene
SELECT c.rang, c.gen, c.typ
FROM TABLE(synlet.sl_candidates('SMARCA4')) c
WHERE EXISTS (SELECT 1
              FROM v_gene g
              JOIN essentiality e ON e.gene_id = g.gene_id
              WHERE g.official_symbol = c.gen AND g.tax_id = 9606 AND e.is_essential = 0)
ORDER BY c.rang;

-- 2.3 Detail: jede Evidenz einzeln (Interaktionstyp, direkt oder über welches Orthologenpaar)
SELECT * FROM TABLE(synlet.sl_partners('SMARCA4'));

-- 2.4 Nur Synthetic Lethality: Kandidaten für Gen X mit der stärksten Evidenz
--     (zweiter Parameter = höchstes evidence_level: 1 = nur SL, 2 = SL + Negative Genetic)
SELECT * FROM TABLE(synlet.sl_candidates('SMARCA4', 1));

-- ==================================================================
-- Abschnitt 3: FEN1 (viele Lethalitys, gut um das Ranking zu zeigen)
-- ==================================================================

-- 3.1 Kernfrage: Liste der Gene, die zu Gen X passen (Rang, Gen, Interaktionstyp)
SELECT * FROM TABLE(synlet.sl_candidates('FEN1'));

-- 3.2 Ranking erklärt: nur Synthetic Lethality. Zuerst kommen die Gene, die direkt im
--     Menschen gemessen wurden, danach gilt: mehr Treffer = besserer Rang.
SELECT c.rang, c.gen, c.typ, t.im_menschen, t.treffer
FROM TABLE(synlet.sl_candidates('FEN1')) c
JOIN (SELECT partner_symbol,
             MAX(CASE evidence_organism WHEN 'Homo sapiens' THEN 'ja' ELSE ' ' END) AS im_menschen,
             SUM(n_interactions) AS treffer
      FROM TABLE(synlet.sl_partners('FEN1', 1))
      GROUP BY partner_symbol) t ON t.partner_symbol = c.gen
ORDER BY c.rang;
