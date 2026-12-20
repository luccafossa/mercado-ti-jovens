# Roda o pipeline completo: dimensões → carga → testes → recorte TI-jovens → testes.
# Uso (na pasta do projeto, depois de scripts\baixar_dados.ps1):
#   powershell -ExecutionPolicy Bypass -File scripts\rodar_pipeline.ps1
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')

$duck = (Get-Command duckdb -ErrorAction SilentlyContinue).Source
if (-not $duck) {
    $duck = Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages" -Recurse -Filter duckdb.exe |
            Select-Object -First 1 -ExpandProperty FullName
}
if (-not $duck) { throw 'DuckDB não encontrado. Instale com: winget install DuckDB.cli' }

New-Item -ItemType Directory -Force 'dados\parquet', 'saidas' | Out-Null
foreach ($passo in 'sql/01_dimensoes.sql', 'sql/02_carga.sql', 'sql/testes/t02_carga.sql',
                   'sql/03_ti_jovens.sql', 'sql/testes/t03_saidas.sql') {
    Write-Host "== $passo"
    & $duck -no-agent -list 'dados/caged.duckdb' -c ".read $passo"
    if ($LASTEXITCODE -ne 0) { throw "falhou em $passo" }
}
Write-Host 'Pipeline concluído. Resultados em saidas\'
