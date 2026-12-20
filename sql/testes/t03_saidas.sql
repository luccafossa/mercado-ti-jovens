-- Testes das saídas (sql/03). Falham com error() se uma regra do projeto for violada.
-- Rodar: duckdb -no-agent dados/caged.duckdb -c ".read sql/testes/t03_saidas.sql"

SELECT CASE WHEN count(*) = 0 THEN 'ok: por_uf respeita n mínimo de 30'
            ELSE error('UF com menos de 30 admissões fora de "Outros"') END
FROM por_uf WHERE admissoes < 30 AND sigla <> 'Outros';

SELECT CASE WHEN count(*) = 0 THEN 'ok: por_ocupacao respeita n mínimo de 30'
            ELSE error('ocupação com menos de 30 admissões fora de "Outros"') END
FROM por_ocupacao WHERE admissoes < 30 AND ocupacao <> 'Outros';

SELECT CASE WHEN count(*) = 0 THEN 'ok: mediana salarial só com n_salario >= 30'
            ELSE error('mediana calculada com menos de 30 salários') END
FROM (SELECT n_salario, mediana FROM por_uf UNION ALL SELECT n_salario, mediana FROM por_ocupacao)
WHERE mediana IS NOT NULL AND n_salario < 30;

SELECT CASE WHEN count(*) = 0 THEN 'ok: P25 <= mediana <= P75'
            ELSE error('quartis fora de ordem') END
FROM (SELECT p25, mediana, p75 FROM por_uf UNION ALL SELECT p25, mediana, p75 FROM por_ocupacao)
WHERE mediana IS NOT NULL AND NOT (p25 <= mediana AND mediana <= p75);

SELECT CASE WHEN min(salario) >= 759 AND bool_and(movimento = 'Admissão')
                 AND bool_and(intermitente = 0 AND parcial = 0)
            THEN 'ok: base de salário só com admissões válidas (>= R$ 759, sem intermitente/parcial)'
            ELSE error('base de salário contém linhas que deveriam ter sido cortadas') END
FROM fato_ti_jovens WHERE salario_valido;

SELECT CASE WHEN count(*) FILTER (sigla IS NULL OR ocupacao IS NULL OR grau_instrucao IS NULL OR sexo_desc IS NULL) = 0
            THEN 'ok: todos os rótulos preenchidos'
            ELSE error('há códigos sem rótulo no fato') END
FROM fato_ti_jovens;

SELECT CASE WHEN min(idade) >= 14 AND max(idade) <= 29 AND count(DISTINCT lista) = 2
            THEN 'ok: só jovens de 14 a 29 anos, listas estrita e ampla'
            ELSE error('faixa etária ou listas incorretas no fato') END
FROM fato_ti_jovens;
