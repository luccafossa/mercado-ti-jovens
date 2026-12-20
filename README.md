# Mercado formal de TI para jovens no Brasil — 2025

**Onde, em quais cargos e com que salário o mercado formal contratou jovens (14–29 anos) em TI no Brasil em 2025?**

Análise dos microdados oficiais do **Novo CAGED** (Ministério do Trabalho), com **51,9 milhões de
movimentações** tratadas em **SQL (DuckDB)** e painel interativo em **Power BI**.

![Visão geral](imagens/pagina1.png)
![Detalhes](imagens/pagina2.png)

📄 [Painel completo em PDF](powerbi/mercado_ti_jovens.pdf) · 📊 [Arquivo do Power BI](powerbi/mercado_ti_jovens.pbix)

---

## Principais descobertas

**1. TI paga quase o dobro para o jovem que está entrando.**
A mediana salarial de admissão de jovens em TI foi **R$ 3.500**, contra **R$ 1.797** no total de
jovens admitidos em todas as ocupações (**1,9×**).
*Limitação:* a ocupação é declarada pela empresa, e "analista" até 29 anos inclui níveis de senioridade diferentes.

**2. As vagas estão muito mais concentradas que o emprego jovem em geral.**
**São Paulo** recebeu **48,0%** das admissões de jovens em TI, mas só **30,9%** das admissões
de jovens em geral. Sul + Sudeste somam **83,8%** em TI, contra **70,5%** no geral. A mediana salarial
em SP (R$ 4.050) é mais que o dobro da do Maranhão (R$ 1.945).
*Limitação:* a UF é a do estabelecimento contratante. Trabalho remoto é contado onde a empresa está.

**3. Estudante de graduação é contratado com carteira em TI, e o diploma ainda pesa no salário.**
**31,4%** dos jovens admitidos em TI tinham **superior incompleto** (contra **5,4%** no geral).
Mediana por escolaridade: médio completo R$ 2.378 → superior incompleto R$ 3.199 → superior completo **R$ 5.000** (+56% sobre o incompleto).
*Limitação:* escolaridade e idade andam juntas (quem tem diploma tende a ser mais velho e experiente).

**4. A mediana geral esconde a diferença de gênero.**
Mulheres foram **21,2%** das admissões de jovens em TI (contra **44,0%** no total de jovens). Olhando o
conjunto, a mediana é igual (R$ 3.500 para ambos), mas **dentro da mesma ocupação** elas ganham menos:
Analista de Desenvolvimento **R$ 4.900 × R$ 5.200 (−5,8%)**, Programador **R$ 2.880 × R$ 3.130 (−8,0%)**.
Na faixa de 25–29 anos, a diferença chega a **R$ 4.473 × R$ 5.000 (−10,5%)**. A mediana geral fica igual
porque as mulheres admitidas têm um pouco mais de diploma (44,0% × 41,7%) e aparecem menos nos cargos de
programador, que pagam menos (14% de mulheres, contra 19–30% nos cargos de analista).
*Limitação:* não há controle de experiência, empresa ou jornada exata.

**5. Jovem Aprendiz quase não é porta de entrada em TI.**
Só **2,1%** das admissões de jovens em TI foram de aprendizes, e **66%** delas numa única ocupação
(Programador de Sistemas de Informação).
*Limitação:* o CAGED **não registra estágio**, que é a principal porta de entrada de estudantes em TI.

---

## Por que não há "estágio" aqui?
Estágio não é vínculo CLT (Lei 11.788/2008) e **não aparece no CAGED**. O dicionário oficial só traz
categorias de empregado, incluindo o aprendiz. Por isso o recorte é **entrada formal (CLT/aprendiz)**.

## Dados
- **Fonte:** Novo CAGED, microdados não identificados, competências **jan–dez/2025**
  (`ftp.mtps.gov.br/pdet/microdados/NOVO CAGED/`), baixados em 20/12/2026.
- **Validação:** o saldo nacional calculado para jan/2025 (**+137.303**) bate com o número oficial divulgado pelo MTE.
- **Carga:** movimentações no prazo + fora do prazo − exclusões. Declarações atrasadas de 2025 que só chegaram em arquivos de 2026 ficam de fora (afeta sobretudo dezembro).

| Etapa | Linhas |
|---|---|
| Declaradas em 2025 (no prazo + fora do prazo) | 51.973.285 |
| … das quais fora do prazo | 587.168 |
| Removidas por exclusão (EXC) | 53.229 |
| **Base final** | **51.920.056** |

## O que conta como "TI"
A Classificação Brasileira de Ocupações (CBO) não tem um grupo único de TI, então usei duas listas:

- **Estrita (análise principal, 16 ocupações):** famílias 2122 (engenheiros de computação),
  2123 (administradores de TI: banco de dados, redes, segurança), 2124 (analistas: desenvolvimento,
  suporte, testes, arquitetura) e programadores 317105, 317110, 317120.
  O 317115 fica fora porque é programador de máquina CNC.
- **Ampla (29 ocupações):** estrita + helpdesk, operador de computador, técnico de comunicação de dados,
  gerentes de TI (1425) e estatísticos (2112). Não existe CBO de "cientista de dados".

**Sensibilidade:** as conclusões se mantêm com a lista ampla.

| Recorte | Admissões | Saldo | Mediana salarial | % em SP | % mulheres |
|---|---|---|---|---|---|
| Estrita | 98.145 | 22.370 | R$ 3.500 | 48,0% | 21,2% |
| Ampla | 137.661 | 31.401 | R$ 2.752 | 43,1% | 22,2% |

## Regras de limpeza
- **Jovem** = 14 a 29 anos.
- **Salário** = mediana (e P25–P75), **nunca média**, calculada **só sobre admissões**.
  Saem do cálculo os contratos intermitentes ou parciais, salários < R$ 759 (0,5 salário mínimo de 2025)
  e salários acima do percentil 99 (R$ 18.000).

  | Admissões (lista estrita) | Intermitente/parcial | < R$ 759 | > P99 | Base de salário |
  |---|---|---|---|---|
  | 98.145 | 1.030 | 798 | 1.017 | **90.711** |
- **Admissões × saldo:** volume de contratações (admissões) e crescimento (admissões − desligamentos)
  aparecem sempre separados.
- **n mínimo:** UF ou ocupação com menos de 30 admissões vira "Outros". A mediana só é exibida com 30+ salários.

## Como reproduzir
Requisitos: Windows 11 (curl e tar já vêm no sistema), [DuckDB CLI](https://duckdb.org) (`winget install DuckDB.cli`) e Power BI Desktop.

```powershell
powershell -ExecutionPolicy Bypass -File scripts\baixar_dados.ps1   # ~700 MB, baixa e descompacta
powershell -ExecutionPolicy Bypass -File scripts\rodar_pipeline.ps1  # SQL + testes automáticos
```
Depois abra `powerbi/mercado_ti_jovens.pbix`.

## Estrutura
```
scripts/   baixar_dados.ps1, rodar_pipeline.ps1, pdf_para_png.ps1
sql/       01_dimensoes.sql   → tabelas de códigos + listas de TI
           02_carga.sql       → (MOV + FOR) − EXC, tipagem, Parquet
           03_ti_jovens.sql   → recorte, limpeza de salário, agregações
           testes/            → regras do projeto verificadas a cada execução
saidas/    fato_ti_jovens.parquet (base do Power BI) + CSVs agregados
powerbi/   painel (.pbix) e versão em PDF
```

## Ferramentas
SQL (DuckDB) · Power BI (DAX) · PowerShell · Git

O código SQL foi escrito com apoio de IA e revisado por mim; o painel no Power BI foi montado por mim.
