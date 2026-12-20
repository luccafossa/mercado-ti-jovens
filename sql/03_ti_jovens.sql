-- =============================================================================
-- 03_ti_jovens.sql — Recorte "jovens em TI" e saídas para o Power BI
-- Entrada: tabela mov (sql/02) + dimensões (sql/01)
-- Saídas em saidas/:
--   fato_ti_jovens.parquet  → base linha a linha para o Power BI (já com rótulos)
--   resumo_mensal.csv       → TI × total de jovens, mês a mês
--   por_uf.csv, por_ocupacao.csv, perfil.csv, sensibilidade.csv, cortes_salario.csv
-- Rodar: duckdb -no-agent dados/caged.duckdb -c ".read sql/03_ti_jovens.sql"
-- =============================================================================

-- Regras do projeto (ver README):
--   jovem            = 14 a 29 anos
--   salário mínimo   = R$ 1.518 (2025); corte inferior = 0,5 SM = R$ 759
--   corte superior   = percentil 99 dos salários de admissão do recorte
--   salário só de ADMISSÕES, sem contrato intermitente ou parcial
--   n mínimo         = 30 admissões para aparecer em ranking
CREATE OR REPLACE MACRO faixa_etaria(i) AS
    CASE WHEN i <= 17 THEN '14-17' WHEN i <= 24 THEN '18-24' ELSE '25-29' END;

-- -----------------------------------------------------------------------------
-- 1) Base: jovens em ocupações de TI (lista estrita e ampla), com rótulos
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TEMP TABLE base AS
SELECT
    m.competencia,
    make_date(m.competencia // 100, m.competencia % 100, 1)   AS mes,
    CASE WHEN m.saldo = 1 THEN 'Admissão' ELSE 'Desligamento' END AS movimento,
    m.saldo,
    t.lista,
    m.cbo, t.ocupacao, t.familia,
    m.uf, coalesce(u.sigla, 'NI') AS sigla, u.nome_uf, u.regiao,
    m.idade, faixa_etaria(m.idade) AS faixa_etaria,
    i.grau_instrucao, s.sexo_desc, r.racacor_desc,
    CASE m.aprendiz WHEN 1 THEN 'Sim' ELSE 'Não' END AS aprendiz,
    m.intermitente, m.parcial,
    m.salario, m.horas_contratuais, m.origem
FROM mov m
JOIN dim_cbo_ti t      USING (cbo)
LEFT JOIN dim_uf u     USING (uf)
LEFT JOIN dim_instrucao i USING (instrucao)
LEFT JOIN dim_sexo s   USING (sexo)
LEFT JOIN dim_racacor r USING (racacor)
WHERE m.idade BETWEEN 14 AND 29;

-- -----------------------------------------------------------------------------
-- 2) Limpeza do salário: marca quais linhas entram no cálculo
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TEMP TABLE limite AS
SELECT quantile_cont(salario, 0.99) AS p99
FROM base
WHERE movimento = 'Admissão' AND intermitente = 0 AND parcial = 0 AND salario >= 759;

CREATE OR REPLACE TABLE fato_ti_jovens AS
SELECT b.*,
       (b.movimento = 'Admissão' AND b.intermitente = 0 AND b.parcial = 0
        AND b.salario >= 759 AND b.salario <= l.p99) AS salario_valido
FROM base b, limite l;

-- Quantas admissões cada regra cortou (transparência: vai para o README)
CREATE OR REPLACE TABLE cortes_salario AS
WITH adm AS (SELECT * FROM fato_ti_jovens WHERE movimento = 'Admissão' AND lista = 'estrita')
SELECT 'Admissões (lista estrita)'           AS regra, count(*) AS linhas FROM adm
UNION ALL SELECT 'Corte: intermitente ou parcial', count(*) FROM adm WHERE intermitente = 1 OR parcial = 1
UNION ALL SELECT 'Corte: salário < R$ 759 (0,5 SM)', count(*) FROM adm WHERE intermitente = 0 AND parcial = 0 AND salario < 759
UNION ALL SELECT 'Corte: salário > P99 (R$ ' || (SELECT round(p99) FROM limite)::VARCHAR || ')', count(*)
          FROM adm WHERE intermitente = 0 AND parcial = 0 AND salario > (SELECT p99 FROM limite)
UNION ALL SELECT 'Base final de salário', count(*) FROM adm WHERE salario_valido;

-- -----------------------------------------------------------------------------
-- 3) Rankings (lista estrita), com n mínimo de 30
-- -----------------------------------------------------------------------------
-- Macro de agregação comum: volume, saldo e salário (mediana e quartis).
-- A mediana só é exibida se houver ao menos 30 salários válidos.
CREATE OR REPLACE MACRO agrega_salario(sal, valido) AS
    struct_pack(
        n := count(*) FILTER (valido),
        p25 := quantile_cont(sal, 0.25) FILTER (valido),
        med := quantile_cont(sal, 0.50) FILTER (valido),
        p75 := quantile_cont(sal, 0.75) FILTER (valido)
    );

CREATE OR REPLACE TABLE por_uf AS
WITH bruto AS (
    SELECT sigla, nome_uf, regiao,
           count(*) FILTER (movimento = 'Admissão') AS admissoes,
           sum(saldo) AS saldo
    FROM fato_ti_jovens WHERE lista = 'estrita' GROUP BY ALL
), rotulo AS (  -- UFs com menos de 30 admissões viram "Outros"
    SELECT sigla AS sigla_orig,
           CASE WHEN admissoes >= 30 THEN sigla   ELSE 'Outros' END AS sigla,
           CASE WHEN admissoes >= 30 THEN nome_uf ELSE 'Outros' END AS nome_uf,
           CASE WHEN admissoes >= 30 THEN regiao  ELSE 'Outros' END AS regiao
    FROM bruto
)
SELECT r.sigla, r.nome_uf, r.regiao,
       count(*) FILTER (f.movimento = 'Admissão') AS admissoes,
       sum(f.saldo) AS saldo,
       agrega_salario(f.salario, f.salario_valido) AS s
FROM fato_ti_jovens f JOIN rotulo r ON r.sigla_orig = f.sigla
WHERE f.lista = 'estrita'
GROUP BY ALL;

CREATE OR REPLACE TABLE por_uf AS
SELECT sigla, nome_uf, regiao, admissoes, saldo,
       s.n AS n_salario,
       CASE WHEN s.n >= 30 THEN round(s.p25, 2) END AS p25,
       CASE WHEN s.n >= 30 THEN round(s.med, 2) END AS mediana,
       CASE WHEN s.n >= 30 THEN round(s.p75, 2) END AS p75
FROM por_uf ORDER BY admissoes DESC;

CREATE OR REPLACE TABLE por_ocupacao AS
WITH bruto AS (
    SELECT cbo, count(*) FILTER (movimento = 'Admissão') AS admissoes
    FROM fato_ti_jovens WHERE lista = 'estrita' GROUP BY cbo
), agg AS (
    SELECT CASE WHEN b.admissoes >= 30 THEN f.ocupacao ELSE 'Outros' END AS ocupacao,
           count(*) FILTER (f.movimento = 'Admissão') AS admissoes,
           sum(f.saldo) AS saldo,
           count(*) FILTER (f.movimento = 'Admissão' AND f.aprendiz = 'Sim') AS admissoes_aprendiz,
           agrega_salario(f.salario, f.salario_valido) AS s
    FROM fato_ti_jovens f JOIN bruto b USING (cbo)
    WHERE f.lista = 'estrita'
    GROUP BY ALL
)
SELECT ocupacao, admissoes, saldo, admissoes_aprendiz,
       s.n AS n_salario,
       CASE WHEN s.n >= 30 THEN round(s.p25, 2) END AS p25,
       CASE WHEN s.n >= 30 THEN round(s.med, 2) END AS mediana,
       CASE WHEN s.n >= 30 THEN round(s.p75, 2) END AS p75
FROM agg ORDER BY admissoes DESC;

-- -----------------------------------------------------------------------------
-- 4) Perfil de quem é admitido (lista estrita), formato longo para o Power BI
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE perfil AS
WITH adm AS (SELECT * FROM fato_ti_jovens WHERE movimento = 'Admissão' AND lista = 'estrita')
SELECT 'Escolaridade' AS dimensao, grau_instrucao AS categoria, count(*) AS admissoes FROM adm GROUP BY ALL
UNION ALL SELECT 'Sexo', sexo_desc, count(*) FROM adm GROUP BY ALL
UNION ALL SELECT 'Raça/cor', racacor_desc, count(*) FROM adm GROUP BY ALL
UNION ALL SELECT 'Faixa etária', faixa_etaria, count(*) FROM adm GROUP BY ALL
UNION ALL SELECT 'Jovem Aprendiz', aprendiz, count(*) FROM adm GROUP BY ALL;

CREATE OR REPLACE TABLE perfil AS
SELECT *, round(100.0 * admissoes / sum(admissoes) OVER (PARTITION BY dimensao), 1) AS pct
FROM perfil ORDER BY dimensao, admissoes DESC;

-- -----------------------------------------------------------------------------
-- 5) Comparação com o total de jovens (todas as ocupações), mês a mês
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE resumo_mensal AS
WITH total AS (
    SELECT competencia,
           count(*) FILTER (saldo = 1) AS adm_jovens_total,
           sum(saldo)                  AS saldo_jovens_total
    FROM mov WHERE idade BETWEEN 14 AND 29 GROUP BY competencia
), ti AS (
    SELECT competencia, mes,
           count(*) FILTER (movimento = 'Admissão')     AS adm_ti,
           count(*) FILTER (movimento = 'Desligamento') AS desl_ti,
           sum(saldo)                                   AS saldo_ti
    FROM fato_ti_jovens WHERE lista = 'estrita' GROUP BY ALL
)
SELECT ti.*, total.adm_jovens_total, total.saldo_jovens_total,
       round(100.0 * ti.adm_ti / total.adm_jovens_total, 2) AS pct_ti_nas_admissoes
FROM ti JOIN total USING (competencia) ORDER BY competencia;

-- -----------------------------------------------------------------------------
-- 6) Sensibilidade: as conclusões mudam se usarmos a lista ampla de TI?
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE sensibilidade AS
WITH listas AS (
    SELECT 'estrita' AS recorte, * FROM fato_ti_jovens WHERE lista = 'estrita'
    UNION ALL
    SELECT 'ampla (estrita + apoio/gestão)', * FROM fato_ti_jovens   -- ampla inclui a estrita
)
SELECT recorte,
       count(*) FILTER (movimento = 'Admissão') AS admissoes,
       sum(saldo) AS saldo,
       round(quantile_cont(salario, 0.5) FILTER (salario_valido), 2) AS mediana_salario,
       round(100.0 * count(*) FILTER (movimento = 'Admissão' AND sigla = 'SP')
             / count(*) FILTER (movimento = 'Admissão'), 1) AS pct_admissoes_sp,
       round(100.0 * count(*) FILTER (movimento = 'Admissão' AND sexo_desc = 'Mulher')
             / count(*) FILTER (movimento = 'Admissão'), 1) AS pct_mulheres
FROM listas GROUP BY recorte ORDER BY admissoes;

-- -----------------------------------------------------------------------------
-- 7) Exportação
--   Parquet → para o Power BI (tipos preservados; evita o problema de ponto x
--             vírgula decimal ao importar CSV num Power BI em português)
--   CSV     → para ler direto no GitHub / Excel (ponto decimal, separador vírgula)
-- -----------------------------------------------------------------------------
COPY (SELECT * EXCLUDE (intermitente, parcial), intermitente = 1 AS intermitente, parcial = 1 AS parcial
      FROM fato_ti_jovens) TO 'saidas/fato_ti_jovens.parquet' (FORMAT parquet, COMPRESSION zstd);
COPY resumo_mensal  TO 'saidas/resumo_mensal.parquet' (FORMAT parquet);
COPY resumo_mensal  TO 'saidas/resumo_mensal.csv'  (HEADER);
COPY por_uf         TO 'saidas/por_uf.csv'         (HEADER);
COPY por_ocupacao   TO 'saidas/por_ocupacao.csv'   (HEADER);
COPY perfil         TO 'saidas/perfil.csv'         (HEADER);
COPY sensibilidade  TO 'saidas/sensibilidade.csv'  (HEADER);
COPY cortes_salario TO 'saidas/cortes_salario.csv' (HEADER);
