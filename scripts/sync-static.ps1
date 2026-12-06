<#
.SYNOPSIS
  Sincroniza o frontend-fonte (html/, css/, js/, images/) com backend/priv/static, que é o que o Phoenix serve.

.DESCRIPTION
  - html/*.html  -> backend/priv/static/*.html   (o Endpoint serve as páginas da RAIZ de priv/static)
  - css/**       -> backend/priv/static/css/**
  - js/**        -> backend/priv/static/js/**
  Arquivos de css/ e js/ que não existem mais na fonte são removidos do destino (espelho).
  js/data.js (fixtures legados) nunca é publicado. O espelho antigo backend/priv/static/html/
  (que o Phoenix não serve) é removido. uploads/, favicon.ico e robots.txt não são tocados.

.PARAMETER Check
  Não altera nada: lista diferenças e termina com código 1 se o destino estiver desatualizado
  (útil em CI ou antes de um commit).

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts/sync-static.ps1
  powershell -ExecutionPolicy Bypass -File scripts/sync-static.ps1 -Check
#>
param([switch]$Check)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$staticRoot = Join-Path $root 'backend/priv/static'
$excludedNames = @('data.js')
$differences = New-Object System.Collections.Generic.List[string]

function Get-FileHashText($path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash }

function Sync-File($source, $destination) {
    $isNew = -not (Test-Path -LiteralPath $destination)
    if ($isNew -or (Get-FileHashText $source) -ne (Get-FileHashText $destination)) {
        $differences.Add($destination.Substring($staticRoot.Length + 1)) | Out-Null
        if (-not $Check) {
            New-Item -ItemType Directory -Path (Split-Path -Parent $destination) -Force | Out-Null
            Copy-Item -LiteralPath $source -Destination $destination -Force
        }
    }
}

# 1) Páginas HTML -> raiz de priv/static
$htmlRoot = Join-Path $root 'html'
$pages = Get-ChildItem -LiteralPath $htmlRoot -Filter '*.html' -File
foreach ($page in $pages) {
    Sync-File $page.FullName (Join-Path $staticRoot $page.Name)
}

# 2) css/ e js/ -> espelho com remoção de arquivos obsoletos
foreach ($folder in @('css', 'js', 'images')) {
    $sourceRoot = Join-Path $root $folder
    $destinationRoot = Join-Path $staticRoot $folder
    $expected = @{}

    Get-ChildItem -LiteralPath $sourceRoot -File -Recurse |
        Where-Object { $excludedNames -notcontains $_.Name } |
        ForEach-Object {
            $relativePath = $_.FullName.Substring($sourceRoot.Length + 1)
            $expected[$relativePath.ToLowerInvariant()] = $true
            Sync-File $_.FullName (Join-Path $destinationRoot $relativePath)
        }

    if (Test-Path -LiteralPath $destinationRoot) {
        Get-ChildItem -LiteralPath $destinationRoot -File -Recurse | ForEach-Object {
            $relativePath = $_.FullName.Substring($destinationRoot.Length + 1)
            if (-not $expected.ContainsKey($relativePath.ToLowerInvariant())) {
                $differences.Add("$folder/$relativePath (obsoleto)") | Out-Null
                if (-not $Check) { Remove-Item -LiteralPath $_.FullName -Force }
            }
        }
    }
}

# 3) Espelho antigo html/ dentro de priv/static (nunca servido pelo Phoenix)
$legacyHtml = Join-Path $staticRoot 'html'
if (Test-Path -LiteralPath $legacyHtml) {
    $differences.Add('html/ (espelho antigo)') | Out-Null
    if (-not $Check) { Remove-Item -LiteralPath $legacyHtml -Recurse -Force }
}

# 4) Verificações de integridade das páginas fonte
$problems = New-Object System.Collections.Generic.List[string]
$endpointFile = Join-Path $root 'backend/lib/jukeboxd_web/endpoint.ex'
$served = @()
if ((Test-Path -LiteralPath $endpointFile) -and ((Get-Content -LiteralPath $endpointFile -Raw) -match 'only:\s*~w\(([^)]*)\)')) {
    $served = $Matches[1] -split '\s+' | Where-Object { $_ }
}
foreach ($page in $pages) {
    $content = Get-Content -LiteralPath $page.FullName -Raw
    if ($content -match '\.\./(css|js)/') { $problems.Add("$($page.Name): usa caminhos '../'; o Phoenix serve css/ e js/ a partir da raiz.") }
    if ($content -match 'data\.js') { $problems.Add("$($page.Name): referencia js/data.js (fixtures legados).") }
    foreach ($match in [regex]::Matches($content, '(?:src|href)="((?:css|js)/[^"]+)"')) {
        if (-not (Test-Path -LiteralPath (Join-Path $root $match.Groups[1].Value))) {
            $problems.Add("$($page.Name): $($match.Groups[1].Value) não existe na fonte.")
        }
    }
    if ($served.Count -gt 0 -and ($served -notcontains $page.Name)) {
        $problems.Add("$($page.Name): não consta na lista `only` de Plug.Static em endpoint.ex (o Phoenix não vai servir esta página).")
    }
}

if ($problems.Count -gt 0) {
    Write-Warning 'Problemas encontrados:'
    $problems | ForEach-Object { Write-Warning "  - $_" }
}

if ($Check) {
    if ($differences.Count -gt 0 -or $problems.Count -gt 0) {
        Write-Host 'priv/static está desatualizado ou há problemas:'
        $differences | ForEach-Object { Write-Host "  ~ $_" }
        exit 1
    }
    Write-Host 'priv/static está em sincronia com html/, css/ e js/.'
    exit 0
}

if ($differences.Count -eq 0) { Write-Host 'Nada a sincronizar: priv/static já está em dia.' }
else {
    Write-Host "Sincronizados $($differences.Count) item(ns) em backend/priv/static:"
    $differences | ForEach-Object { Write-Host "  ~ $_" }
}
if ($problems.Count -gt 0) { exit 1 }
