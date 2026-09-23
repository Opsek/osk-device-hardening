param(
    [Parameter(Mandatory = $true)][string]$IntermediateDir,
    [Parameter(Mandatory = $true)][string]$RootNamespace
)

if (-not (Test-Path -LiteralPath $IntermediateDir)) {
    return
}

$prefix = "ms-appx:///$RootNamespace/"
$files = Get-ChildItem -LiteralPath $IntermediateDir -Recurse -File -Include *.g.i.cs, *.g.cs -ErrorAction SilentlyContinue
foreach ($file in $files) {
    $content = Get-Content -LiteralPath $file.FullName -Raw
    if ([string]::IsNullOrEmpty($content)) {
        continue
    }

    if ($content.Contains($prefix) -and $content.Contains("ComponentResourceLocation.Application")) {
        continue
    }

    $updated = [regex]::Replace(
        $content,
        'ms-appx:///(?!' + [regex]::Escape($RootNamespace) + '/)',
        $prefix)
    $updated = $updated.Replace(
        "ComponentResourceLocation.Nested",
        "ComponentResourceLocation.Application")

    if ($updated -ne $content) {
        Set-Content -LiteralPath $file.FullName -Value $updated -NoNewline
    }
}
