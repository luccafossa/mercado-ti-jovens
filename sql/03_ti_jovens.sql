-- =============================================================================
-- 03_ti_jovens.sql — Recorte "jovens em TI" e saídas para o Power BI
-- Entrada: tabela mov (sql/02) + dimensões (sql/01)
-- Saídas em saidas/:
--   fato_ti_jovens.parquet  → base linha a linha para o Power BI (já com rótulos)
--   resumo_mensal.csv       → TI × total de jovens, mês a mês
--   por_uf.csv, por_ocupacao.csv, perfil.csv, sensibilidade.csv, cortes_salario.csv
-- Rodar: duckdb -no-agent dados/caged.duckdb -c ".read sql/03_ti_jovens.sql"
--
-- Regras do projeto (ver README):
--   jovem            = 14 a 29 anos
--   salário mínimo   = R$ 1.518 (2025); corte inferior = 0,5 SM = R$ 759
--   corte superior   = percentil 99 dos salários de admissão do recorte
--   salário só de ADMISSÕES, sem contrato intermitente ou parcial
--   n mínimo         = 30 admissões para aparecer em ranking
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1) Base: jovens (14–29) em ocupações de TI, já com os nomes no lugar dos códigos
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE base AS
SELECT
    m.competencia,
    -- competência 202501 → data 2025-01-01 (o Power BI precisa de uma data de verdade)
    CAST(SUBSTRING(CAST(m.competencia AS VARCHAR), 1, 4) || '-' ||
         SUBSTRING(CAST(m.competencia AS VARCHAR), 5, 2) || '-01' AS DATE) AS mes,
    CASE WHEN m.saldo = 1 THEN 'Admissão' ELSE 'Desligamento' END AS movimento,
    m.saldo,
    t.lista,
    m.cbo,
    t.ocupacao,
    t.familia,
    m.uf,
    COALESCE(u.sigla, 'NI') AS sigla,
    u.nome_uf,
    u.regiao,
    m.idade,
    CASE WHEN m.idade <= 17 THEN '14-17'
         WHEN m.idade <= 24 THEN '18-24'
         ELSE '25-29' END   AS faixa_etaria,
    i.grau_instrucao,
    s.sexo_desc,
    r.racacor_desc,
    CASE WHEN m.aprendiz = 1 THEN 'Sim' ELSE 'Não' END AS aprendiz,
    m.intermitente,
    m.parcial,
    m.salario,
    m.horas_contratuais,
    m.origem
FROM mov m
INNER JOIN dim_cbo_ti    t ON t.cbo       = m.cbo        -- só ocupações de TI
LEFT  JOIN dim_uf        u ON u.uf        = m.uf
LEFT  JOIN dim_instrucao i ON i.instrucao = m.instrucao
LEFT  JOIN dim_sexo      s ON s.sexo      = m.sexo
LEFT  JOIN dim_racacor   r ON r.racacor   = m.racacor
WHERE m.idade BETWEEN 14 AND 29;

-- -----------------------------------------------------------------------------
-- 2) Limpeza do salário
-- Primeiro calculamos o percentil 99 (só 1% das admissões ganha mais que isso);
-- depois marcamos cada linha com salario_valido = verdadeiro/falso.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE limite_salario AS
SELECT PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY salario) AS p99
FROM base
WHERE movimento = 'Admissão'
  AND intermitente = 0
  AND parcial = 0
  AND salario >= 759;

CREATE OR REPLACE TABLE fato_ti_jovens AS
SELECT
    b.*,
    (b.movimento = 'Admissão'
     AND b.intermitente = 0
     AND b.parcial = 0
     AND b.salario >= 759
     AND b.salario <= l.p99) AS salario_valido
FROM base b
CROSS JOIN limite_salario l;   -- limite_salario tem 1 linha só: repete o p99 em todas

-- Quantas admissões cada regra cortou (transparência: vai para o README)
CREATE OR REPLACE TABLE cortes_salario AS
SELECT 'Admissões (lista estrita)' AS regra,
       COUNT(*) AS linhas
FROM fato_ti_jovens WHERE movimento = 'Admissão' AND lista = 'estrita'
UNION ALL
SELECT 'Corte: intermitente ou parcial',
       SUM(CASE WHEN intermitente = 1 OR parcial = 1 THEN 1 ELSE 0 END)
FROM fato_ti_jovens WHERE movimento = 'Admissão' AND lista = 'estrita'
UNION ALL
SELECT 'Corte: salário < R$ 759 (0,5 SM)',
       SUM(CASE WHEN intermitente = 0 AND parcial = 0 AND salario < 759 THEN 1 ELSE 0 END)
FROM fato_ti_jovens WHERE movimento = 'Admissão' AND lista = 'estrita'
UNION ALL
SELECT 'Corte: salário > P99 (R$ ' || CAST(ROUND(l.p99) AS VARCHAR) || ')',
       SUM(CASE WHEN f.intermitente = 0 AND f.parcial = 0 AND f.salario > l.p99 THEN 1 ELSE 0 END)
FROM fato_ti_jovens f CROSS JOIN limite_salario l
WHERE f.movimento = 'Admissão' AND f.lista = 'estrita'
GROUP BY l.p99
UNION ALL
SELECT 'Base final de salário',
       SUM(CASE WHEN salario_valido THEN 1 ELSE 0 END)
FROM fato_ti_jovens WHERE movimento = 'Admissão' AND lista = 'estrita';

-- -----------------------------------------------------------------------------
-- 3) Ranking por estado (lista estrita)
-- Passo a: quantas admissões cada UF teve
-- Passo b: UFs com menos de 30 admissões viram "Outros"
-- Passo c: volume, saldo e salário (P25, mediana, P75) por UF já rotulada
-- Passo d: só mostra salário se houver pelo menos 30 salários válidos
-- Truque usado: CASE WHEN salario_valido THEN salario END devolve NULL para as
-- linhas inválidas, e funções de agregação ignoram NULL.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE por_uf AS
WITH adm_por_uf AS (                                             -- passo a
    SELECT sigla,
           SUM(CASE WHEN movimento = 'Admissão' THEN 1 ELSE 0 END) AS admissoes
    FROM fato_ti_jovens
    WHERE lista = 'estrita'
    GROUP BY sigla
),
uf_rotulada AS (                                                 -- passo b
    SELECT f.*,
           CASE WHEN a.admissoes >= 30 THEN f.sigla   ELSE 'Outros' END AS sigla_final,
           CASE WHEN a.admissoes >= 30 THEN f.nome_uf ELSE 'Outros' END AS nome_uf_final,
           CASE WHEN a.admissoes >= 30 THEN f.regiao  ELSE 'Outros' END AS regiao_final
    FROM fato_ti_jovens f
    INNER JOIN adm_por_uf a ON a.sigla = f.sigla
    WHERE f.lista = 'estrita'
),
agregado AS (                                                    -- passo c
    SELECT sigla_final   AS sigla,
           nome_uf_final AS nome_uf,
           regiao_final  AS regiao,
           SUM(CASE WHEN movimento = 'Admissão' THEN 1 ELSE 0 END) AS admissoes,
           SUM(saldo)                                              AS saldo,
           SUM(CASE WHEN salario_valido THEN 1 ELSE 0 END)         AS n_salario,
           PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY CASE WHEN salario_valido THEN salario END) AS p25,
           PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY CASE WHEN salario_valido THEN salario END) AS mediana,
           PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY CASE WHEN salario_valido THEN salario END) AS p75
    FROM uf_rotulada
    GROUP BY sigla_final, nome_uf_final, regiao_final
)
SELECT sigla, nome_uf, regiao, admissoes, saldo, n_salario,      -- passo d
       CASE WHEN n_salario >= 30 THEN ROUND(p25, 2)     END AS p25,
       CASE WHEN n_salario >= 30 THEN ROUND(mediana, 2) END AS mediana,
       CASE WHEN n_salario >= 30 THEN ROUND(p75, 2)     END AS p75
FROM agregado
ORDER BY admissoes DESC;

-- -----------------------------------------------------------------------------
-- 4) Ranking por ocupação (lista estrita) — mesma lógica do ranking por estado
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE por_ocupacao AS
WITH adm_por_cbo AS (
    SELECT cbo,
           SUM(CASE WHEN movimento = 'Admissão' THEN 1 ELSE 0 END) AS admissoes
    FROM fato_ti_jovens
    WHERE lista = 'estrita'
    GROUP BY cbo
),
cbo_rotulada AS (
    SELECT f.*,
           CASE WHEN a.admissoes >= 30 THEN f.ocupacao ELSE 'Outros' END AS ocupacao_final
    FROM fato_ti_jovens f
    INNER JOIN adm_por_cbo a ON a.cbo = f.cbo
    WHERE f.lista = 'estrita'
),
agregado AS (
    SELECT ocupacao_final AS ocupacao,
           SUM(CASE WHEN movimento = 'Admissão' THEN 1 ELSE 0 END)                      AS admissoes,
           SUM(saldo)                                                                   AS saldo,
           SUM(CASE WHEN movimento = 'Admissão' AND aprendiz = 'Sim' THEN 1 ELSE 0 END) AS admissoes_aprendiz,
           SUM(CASE WHEN salario_valido THEN 1 ELSE 0 END)                              AS n_salario,
           PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY CASE WHEN salario_valido THEN salario END) AS p25,
           PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY CASE WHEN salario_valido THEN salario END) AS mediana,
           PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY CASE WHEN salario_valido THEN salario END) AS p75
    FROM cbo_rotulada
    GROUP BY ocupacao_final
)
SELECT ocupacao, admissoes, saldo, admissoes_aprendiz, n_salario,
       CASE WHEN n_salario >= 30 THEN ROUND(p25, 2)     END AS p25,
       CASE WHEN n_salario >= 30 THEN ROUND(mediana, 2) END AS mediana,
       CASE WHEN n_salario >= 30 THEN ROUND(p75, 2)     END AS p75
FROM agregado
ORDER BY admissoes DESC;

-- -----------------------------------------------------------------------------
-- 5) Perfil de quem é admitido (lista estrita), em formato "longo":
--    uma coluna diz qual é a dimensão (Sexo, Escolaridade...) e outra a categoria.
--    O percentual é calculado dentro de cada dimensão com uma função de janela.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE perfil AS
WITH admitidos AS (
    SELECT * FROM fato_ti_jovens
    WHERE movimento = 'Admissão' AND lista = 'estrita'
),
contagens AS (
    SELECT 'Escolaridade' AS dimensao, grau_instrucao AS categoria, COUNT(*) AS admissoes
    FROM admitidos GROUP BY grau_instrucao
    UNION ALL
    SELECT 'Sexo', sexo_desc, COUNT(*) FROM admitidos GROUP BY sexo_desc
    UNION ALL
    SELECT 'Raça/cor', racacor_desc, COUNT(*) FROM admitidos GROUP BY racacor_desc
    UNION ALL
    SELECT 'Faixa etária', faixa_etaria, COUNT(*) FROM admitidos GROUP BY faixa_etaria
    UNION ALL
    SELECT 'Jovem Aprendiz', aprendiz, COUNT(*) FROM admitidos GROUP BY aprendiz
)
SELECT dimensao,
       categoria,
       admissoes,
       ROUND(100.0 * admissoes / SUM(admissoes) OVER (PARTITION BY dimensao), 1) AS pct
FROM contagens
ORDER BY dimensao, admissoes DESC;

-- -----------------------------------------------------------------------------
-- 6) Comparação mês a mês: jovens em TI × jovens em todas as ocupações
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE resumo_mensal AS
WITH total_jovens AS (
    SELECT competencia,
           SUM(CASE WHEN saldo = 1 THEN 1 ELSE 0 END) AS adm_jovens_total,
           SUM(saldo)                                 AS saldo_jovens_total
    FROM mov
    WHERE idade BETWEEN 14 AND 29
    GROUP BY competencia
),
ti AS (
    SELECT competencia,
           mes,
           SUM(CASE WHEN movimento = 'Admissão'     THEN 1 ELSE 0 END) AS adm_ti,
           SUM(CASE WHEN movimento = 'Desligamento' THEN 1 ELSE 0 END) AS desl_ti,
           SUM(saldo)                                                  AS saldo_ti
    FROM fato_ti_jovens
    WHERE lista = 'estrita'
    GROUP BY competencia, mes
)
SELECT ti.competencia, ti.mes, ti.adm_ti, ti.desl_ti, ti.saldo_ti,
       t.adm_jovens_total, t.saldo_jovens_total,
       ROUND(100.0 * ti.adm_ti / t.adm_jovens_total, 2) AS pct_ti_nas_admissoes
FROM ti
INNER JOIN total_jovens t ON t.competencia = ti.competencia
ORDER BY ti.competencia;

-- -----------------------------------------------------------------------------
-- 7) Sensibilidade: as conclusões mudam se usarmos a lista ampla de TI?
--    A lista ampla = todas as linhas do fato (estrita + ocupações extras).
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE sensibilidade AS
WITH recortes AS (
    SELECT 'estrita' AS recorte, * FROM fato_ti_jovens WHERE lista = 'estrita'
    UNION ALL
    SELECT 'ampla (estrita + apoio/gestão)', * FROM fato_ti_jovens
)
SELECT recorte,
       SUM(CASE WHEN movimento = 'Admissão' THEN 1 ELSE 0 END) AS admissoes,
       SUM(saldo) AS saldo,
       ROUND(PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY CASE WHEN salario_valido THEN salario END), 2)
           AS mediana_salario,
       ROUND(100.0 * SUM(CASE WHEN movimento = 'Admissão' AND sigla = 'SP' THEN 1 ELSE 0 END)
                   / SUM(CASE WHEN movimento = 'Admissão' THEN 1 ELSE 0 END), 1) AS pct_admissoes_sp,
       ROUND(100.0 * SUM(CASE WHEN movimento = 'Admissão' AND sexo_desc = 'Mulher' THEN 1 ELSE 0 END)
                   / SUM(CASE WHEN movimento = 'Admissão' THEN 1 ELSE 0 END), 1) AS pct_mulheres
FROM recortes
GROUP BY recorte
ORDER BY admissoes;

-- -----------------------------------------------------------------------------
-- 8) Exportação
--   Parquet → para o Power BI (guarda o tipo de cada coluna; evita confusão
--             entre ponto e vírgula decimal num Power BI em português)
--   CSV     → para ler direto no GitHub / Excel
-- -----------------------------------------------------------------------------
COPY (
    SELECT competencia, mes, movimento, saldo, lista, cbo, ocupacao, familia,
           uf, sigla, nome_uf, regiao, idade, faixa_etaria,
           grau_instrucao, sexo_desc, racacor_desc, aprendiz,
           salario, horas_contratuais, origem, salario_valido,
           intermitente = 1 AS intermitente,
           parcial = 1      AS parcial
    FROM fato_ti_jovens
) TO 'saidas/fato_ti_jovens.parquet' (FORMAT parquet, COMPRESSION zstd);
COPY resumo_mensal  TO 'saidas/resumo_mensal.parquet' (FORMAT parquet);
COPY resumo_mensal  TO 'saidas/resumo_mensal.csv'  (HEADER);
COPY por_uf         TO 'saidas/por_uf.csv'         (HEADER);
COPY por_ocupacao   TO 'saidas/por_ocupacao.csv'   (HEADER);
COPY perfil         TO 'saidas/perfil.csv'         (HEADER);
COPY sensibilidade  TO 'saidas/sensibilidade.csv'  (HEADER);
COPY cortes_salario TO 'saidas/cortes_salario.csv' (HEADER);

-- Tabelas intermediárias não são mais necessárias
DROP TABLE base;
DROP TABLE limite_salario;
