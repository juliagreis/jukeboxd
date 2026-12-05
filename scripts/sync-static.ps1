$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$sourceFolders = @('html', 'css', 'js')
$staticRoot = Join-Path $root 'backend/priv/static'

foreach ($folder in $sourceFolders) {
    $sourceRoot = Join-Path $root $folder
    $destinationRoot = Join-Path $staticRoot $folder

    Get-ChildItem -LiteralPath $sourceRoot -File -Recurse | ForEach-Object {
        $relativePath = $_.FullName.Substring($sourceRoot.Length + 1)
        $destination = Join-Path $destinationRoot $relativePath
        $destinationFolder = Split-Path -Parent $destination
        New-Item -ItemType Directory -Path $destinationFolder -Force | Out-Null
        Copy-Item -LiteralPath $_.FullName -Destination $destination -Force
    }
}

Write-Host 'Arquivos de html/, css/ e js/ sincronizados em backend/priv/static.'
