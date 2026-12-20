-- =============================================================================
-- 01_dimensoes.sql — Tabelas de códigos (dimensões)
-- Fonte: dicionário oficial do Novo CAGED (dados/layout_novo_caged.xlsx, MTE/PDET).
-- Os microdados só trazem códigos (ex.: uf = 35). Estas tabelas traduzem os
-- códigos em nomes legíveis para o painel.
-- Rodar: duckdb -no-agent dados/caged.duckdb -c ".read sql/01_dimensoes.sql"
-- =============================================================================
INSTALL excel;
LOAD excel;

-- Lê uma aba do dicionário (todas têm as colunas "Código" e "Descrição").
CREATE OR REPLACE MACRO aba(nome) AS TABLE
    SELECT TRY_CAST("Código" AS INTEGER) AS codigo, trim("Descrição") AS descricao
    FROM read_xlsx('dados/layout_novo_caged.xlsx', sheet = nome, all_varchar = true)
    WHERE TRY_CAST("Código" AS INTEGER) IS NOT NULL;

-- Estados: nome + sigla (o mapa do Power BI reconhece melhor a sigla) + região.
-- A região sai do 1º dígito do código IBGE da UF.
CREATE OR REPLACE TABLE dim_uf AS
SELECT
    a.codigo AS uf,
    a.descricao AS nome_uf,
    s.sigla,
    CASE a.codigo // 10
        WHEN 1 THEN 'Norte' WHEN 2 THEN 'Nordeste' WHEN 3 THEN 'Sudeste'
        WHEN 4 THEN 'Sul'   WHEN 5 THEN 'Centro-Oeste' ELSE 'Não identificado'
    END AS regiao
FROM aba('uf') a
LEFT JOIN (VALUES
    (11,'RO'),(12,'AC'),(13,'AM'),(14,'RR'),(15,'PA'),(16,'AP'),(17,'TO'),
    (21,'MA'),(22,'PI'),(23,'CE'),(24,'RN'),(25,'PB'),(26,'PE'),(27,'AL'),(28,'SE'),(29,'BA'),
    (31,'MG'),(32,'ES'),(33,'RJ'),(35,'SP'),
    (41,'PR'),(42,'SC'),(43,'RS'),
    (50,'MS'),(51,'MT'),(52,'GO'),(53,'DF')
) s(uf, sigla) ON s.uf = a.codigo;

CREATE OR REPLACE TABLE dim_cbo      AS SELECT codigo AS cbo,       descricao AS ocupacao FROM aba('cbo2002ocupação');
CREATE OR REPLACE TABLE dim_instrucao AS SELECT codigo AS instrucao, descricao AS grau_instrucao FROM aba('graudeinstrução');
CREATE OR REPLACE TABLE dim_sexo     AS SELECT codigo AS sexo,      descricao AS sexo_desc FROM aba('sexo');
CREATE OR REPLACE TABLE dim_racacor  AS SELECT codigo AS racacor,   descricao AS racacor_desc FROM aba('raçacor');
CREATE OR REPLACE TABLE dim_municipio AS SELECT codigo AS municipio, descricao AS nome_municipio FROM aba('município');

-- -----------------------------------------------------------------------------
-- O que conta como "TI"? (decisão documentada no README)
-- A CBO não tem um grupo único de TI, então definimos duas listas:
--   ESTRITA: quem desenvolve, administra ou analisa sistemas
--     2122 Engenheiros em computação
--     2123 Administradores de TI (banco de dados, redes, segurança)
--     2124 Analistas de TI (desenvolvimento, suporte, testes, arquitetura)
--     317105 / 317110 / 317120 Programadores (internet, sistemas, multimídia)
--     (317115 fica fora: é programador de máquina CNC, indústria, não TI)
--   AMPLA: estrita + funções de apoio e gestão
--     317205 Operador de computador | 317210 Helpdesk | 313305 Técnico de comunicação de dados
--     1425 Gerentes de TI | 2112 Estatísticos (não existe CBO de "cientista de dados")
-- Comparar as duas listas mostra se as conclusões dependem dessa escolha.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE dim_cbo_ti AS
SELECT
    c.cbo,
    c.ocupacao,
    c.cbo // 100 AS familia,
    CASE
        WHEN c.cbo // 100 IN (2122, 2123, 2124) OR c.cbo IN (317105, 317110, 317120) THEN 'estrita'
        ELSE 'ampla'
    END AS lista
FROM dim_cbo c
WHERE c.cbo // 100 IN (2122, 2123, 2124, 1425, 2112)
   OR c.cbo IN (317105, 317110, 317120, 317205, 317210, 313305);
