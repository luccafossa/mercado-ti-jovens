# Baixa e descompacta os microdados do Novo CAGED de 2025 (servidor oficial do MTE/PDET).
# Uso (na pasta do projeto):  powershell -ExecutionPolicy Bypass -File scripts\baixar_dados.ps1
# Requer apenas o que já vem no Windows 11: curl.exe e tar.exe (bsdtar, que abre .7z).

$ErrorActionPreference = 'Stop'
$base   = 'ftp://ftp.mtps.gov.br/pdet/microdados/NOVO%20CAGED/2025'
$brutos = Join-Path $PSScriptRoot '..\dados\brutos'
New-Item -ItemType Directory -Force $brutos | Out-Null

foreach ($m in 1..12) {
    $comp = '2025{0:D2}' -f $m
    # MOV = movimentações no prazo | FOR = declaradas fora do prazo | EXC = exclusões
    foreach ($tipo in 'MOV', 'FOR', 'EXC') {
        $nome = "CAGED$tipo$comp"
        $txt  = Join-Path $brutos "$nome.txt"
        if (Test-Path $txt) { Write-Host "ok (já existe) $nome"; continue }
        $arq7z = Join-Path $brutos "$nome.7z"
        Write-Host "baixando $nome ..."
        & curl.exe -s --retry 5 --retry-delay 10 --max-time 1800 -o $arq7z "$base/$comp/$nome.7z"
        if ($LASTEXITCODE -ne 0) { throw "falha ao baixar $nome (curl $LASTEXITCODE)" }
        & "$env:SystemRoot\System32\tar.exe" -xf $arq7z -C $brutos
        if ($LASTEXITCODE -ne 0) { throw "falha ao descompactar $nome" }
        Remove-Item $arq7z
    }
}
Write-Host 'Download concluído.'
