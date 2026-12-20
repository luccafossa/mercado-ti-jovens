-- Testes da carga (sql/01 e sql/02). Cada linha falha com error() se a regra for violada.
-- Rodar: duckdb -no-agent dados/caged.duckdb -c ".read sql/testes/t02_carga.sql"

SELECT CASE WHEN count(*) FILTER (lista = 'estrita') = 16 AND count(*) = 29
            THEN 'ok: lista de CBOs de TI (16 estrita / 29 total)'
            ELSE error('dim_cbo_ti com contagem inesperada') END FROM dim_cbo_ti;

SELECT CASE WHEN count(DISTINCT competencia) = 12 AND min(competencia) = 202501 AND max(competencia) = 202512
            THEN 'ok: 12 competências de 2025, nenhuma fora do ano'
            ELSE error('competências faltando ou fora de 2025: ' || count(DISTINCT competencia)) END FROM mov;

SELECT CASE WHEN count(*) FILTER (salario IS NULL) < 0.01 * count(*)
            THEN 'ok: salário convertido (nulos < 1%)'
            ELSE error('muitos salários nulos — conferir vírgula decimal') END FROM mov;

SELECT CASE WHEN sum(saldo) = count(*) FILTER (saldo = 1) - count(*) FILTER (saldo = -1)
             AND count(*) FILTER (saldo NOT IN (1, -1)) = 0
            THEN 'ok: saldo = admissões - desligamentos'
            ELSE error('saldo com valores diferentes de +1/-1') END FROM mov;

SELECT CASE WHEN (SELECT removidas_exc FROM log_carga) BETWEEN 0 AND (SELECT linhas_exc FROM log_carga)
            THEN 'ok: exclusões removidas ≤ linhas do EXC'
            ELSE error('remoção de exclusões inconsistente') END;
