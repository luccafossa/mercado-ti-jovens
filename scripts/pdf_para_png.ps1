# Converte cada página de um PDF em PNG usando o leitor de PDF do próprio Windows (Windows.Data.Pdf).
# Uso: powershell -ExecutionPolicy Bypass -File scripts\pdf_para_png.ps1 -Pdf powerbi\mercado_ti_jovens.pdf -Saida imagens -Escala 2
param(
    [Parameter(Mandatory)] [string]$Pdf,
    [Parameter(Mandatory)] [string]$Saida,
    [double]$Escala = 2.0,
    [string]$Prefixo = 'pagina'
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
$null = [Windows.Data.Pdf.PdfDocument, Windows.Data.Pdf, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.InMemoryRandomAccessStream, Windows.Storage.Streams, ContentType = WindowsRuntime]

# Converte as operações assíncronas do WinRT em chamadas que esperam o resultado
$asTaskGen = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
    $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
$asTaskAction = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
    $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction' } | Select-Object -First 1
function Esperar($op, [Type]$tipo) {
    $t = $asTaskGen.MakeGenericMethod($tipo).Invoke($null, @($op)); $t.Wait(); $t.Result
}
function EsperarAcao($op) { $t = $asTaskAction.Invoke($null, @($op)); $t.Wait() }

$caminhoPdf = (Resolve-Path $Pdf).Path
New-Item -ItemType Directory -Force $Saida | Out-Null
$pastaSaida = (Resolve-Path $Saida).Path

$arquivo = Esperar ([Windows.Storage.StorageFile]::GetFileFromPathAsync($caminhoPdf)) ([Windows.Storage.StorageFile])
$doc = Esperar ([Windows.Data.Pdf.PdfDocument]::LoadFromFileAsync($arquivo)) ([Windows.Data.Pdf.PdfDocument])

for ($i = 0; $i -lt $doc.PageCount; $i++) {
    $pagina = $doc.GetPage($i)
    $opcoes = New-Object Windows.Data.Pdf.PdfPageRenderOptions
    $opcoes.DestinationWidth  = [uint32]($pagina.Size.Width  * $Escala)
    $opcoes.DestinationHeight = [uint32]($pagina.Size.Height * $Escala)
    $stream = New-Object Windows.Storage.Streams.InMemoryRandomAccessStream
    EsperarAcao ($pagina.RenderToStreamAsync($stream, $opcoes))   # padrão: PNG

    $destino = Join-Path $pastaSaida ("{0}{1}.png" -f $Prefixo, ($i + 1))
    $leitor = [System.IO.WindowsRuntimeStreamExtensions]::AsStreamForRead($stream.GetInputStreamAt(0))
    $fs = [System.IO.File]::Create($destino)
    $leitor.CopyTo($fs); $fs.Close(); $leitor.Dispose(); $stream.Dispose(); $pagina.Dispose()
    Write-Host "gerado: $destino"
}
