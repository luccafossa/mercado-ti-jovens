-- =============================================================================
-- 02_carga.sql — Carga das movimentações de 2025
-- Entrada: dados/brutos/CAGED{MOV,FOR,EXC}2025MM.txt (UTF-8, separador ';', vírgula decimal)
-- Saída:   tabela mov + dados/parquet/mov_2025.parquet
--
-- Como o CAGED funciona:
--   MOV = movimentações declaradas no prazo (o grosso dos dados)
--   FOR = declaradas fora do prazo (podem ser de meses anteriores)
--   EXC = registros declarados antes e depois cancelados pelas empresas
-- Base correta = (MOV + FOR) − EXC, mantendo só competências de 2025.
-- Limitação: declarações atrasadas de 2025 que só chegaram em arquivos de 2026 ficam de fora.
-- Rodar: duckdb -no-agent dados/caged.duckdb -c ".read sql/02_carga.sql"
-- =============================================================================

-- Colunas presentes nos três tipos de arquivo. Lemos tudo como texto para que a
-- comparação com o EXC seja exata, campo a campo.
CREATE OR REPLACE MACRO colunas_comuns(arquivos) AS TABLE
    SELECT
        "competênciamov", "região", uf, "município", "seção", subclasse,
        "saldomovimentação", "cbo2002ocupação", categoria, "graudeinstrução", idade,
        horascontratuais, "raçacor", sexo, tipoempregador, tipoestabelecimento,
        "tipomovimentação", "tipodedeficiência", indtrabintermitente, indtrabparcial,
        "salário", tamestabjan, indicadoraprendiz, "origemdainformação",
        "competênciadec", indicadordeforadoprazo, "unidadesaláriocódigo", "valorsaláriofixo",
        CASE WHEN filename LIKE '%CAGEDFOR%' THEN 'FOR' ELSE 'MOV' END AS origem
    FROM read_csv(arquivos, delim = ';', header = true, all_varchar = true,
                  filename = true, union_by_name = true)
    WHERE "competênciamov" LIKE '2025%';

-- 1) Tudo o que foi declarado (no prazo + fora do prazo)
CREATE OR REPLACE TEMP TABLE declarado AS
SELECT * FROM colunas_comuns(['dados/brutos/CAGEDMOV2025*.txt', 'dados/brutos/CAGEDFOR2025*.txt']);

-- 2) O que foi cancelado depois (a coluna "origem" não existe no EXC, então
--    comparamos sem ela e recolocamos depois)
CREATE OR REPLACE TEMP TABLE excluido AS
SELECT * EXCLUDE (origem) FROM colunas_comuns('dados/brutos/CAGEDEXC2025*.txt');

-- 3) EXCEPT ALL remove UMA linha declarada para cada linha de exclusão idêntica
--    (se uma empresa declarou 2 admissões iguais e cancelou 1, sobra 1).
CREATE OR REPLACE TEMP TABLE valido AS
SELECT * EXCLUDE (origem) FROM declarado
EXCEPT ALL
SELECT * FROM excluido;

-- 4) Tipagem final com nomes simples. Salário: '1518,00' -> 1518.00
CREATE OR REPLACE TABLE mov AS
SELECT
    CAST("competênciamov" AS INTEGER)       AS competencia,
    CAST(uf AS INTEGER)                     AS uf,
    CAST("município" AS INTEGER)            AS municipio,
    "seção"                                 AS secao,
    CAST("cbo2002ocupação" AS INTEGER)      AS cbo,
    CAST(categoria AS INTEGER)              AS categoria,
    CAST(idade AS INTEGER)                  AS idade,
    CAST(sexo AS INTEGER)                   AS sexo,
    CAST("graudeinstrução" AS INTEGER)      AS instrucao,
    CAST("raçacor" AS INTEGER)              AS racacor,
    CAST(indicadoraprendiz AS INTEGER)      AS aprendiz,
    CAST(indtrabintermitente AS INTEGER)    AS intermitente,
    CAST(indtrabparcial AS INTEGER)         AS parcial,
    CAST("saldomovimentação" AS INTEGER)    AS saldo,
    CAST("tipomovimentação" AS INTEGER)     AS tipo_movimentacao,
    TRY_CAST(replace(nullif(trim("salário"), ''), ',', '.') AS DECIMAL(14, 2))          AS salario,
    TRY_CAST(replace(nullif(trim(horascontratuais), ''), ',', '.') AS DECIMAL(6, 2))    AS horas_contratuais,
    CASE WHEN indicadordeforadoprazo = '1' THEN 'FOR' ELSE 'MOV' END                    AS origem
FROM valido;

-- 5) Registro de quantas linhas entraram/saíram (vai para o README)
CREATE OR REPLACE TABLE log_carga AS
SELECT
    (SELECT count(*) FROM declarado)                       AS linhas_declaradas,
    (SELECT count(*) FROM declarado WHERE origem = 'FOR')  AS linhas_fora_do_prazo,
    (SELECT count(*) FROM excluido)                        AS linhas_exc,
    (SELECT count(*) FROM declarado) - (SELECT count(*) FROM mov) AS removidas_exc,
    (SELECT count(*) FROM mov)                             AS linhas_finais;

COPY mov TO 'dados/parquet/mov_2025.parquet' (FORMAT parquet);
SELECT * FROM log_carga;
