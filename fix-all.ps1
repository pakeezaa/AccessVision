$ErrorActionPreference = "Stop"
$utf8 = New-Object System.Text.UTF8Encoding($false)

$cache = if ($env:PUB_CACHE) { $env:PUB_CACHE } else { Join-Path $env:LOCALAPPDATA "Pub\Cache" }
$hosted = Join-Path $cache "hosted\pub.dev"
if (-not (Test-Path $hosted)) { throw "Pub cache not found: $hosted" }

Get-ChildItem $hosted -Directory | ForEach-Object {
    $pkg = $_
    foreach ($name in @("build.gradle.kts", "build.gradle")) {
        $f = Join-Path $pkg.FullName "android\$name"
        if (-not (Test-Path $f)) { continue }
        $orig = [System.IO.File]::ReadAllText($f)
        $n = $orig
        $n = $n -replace 'flutter\.compileSdkVersion', '36'
        $n = $n -replace 'flutter\.minSdkVersion', '24'
        $n = $n -replace 'flutter\.targetSdkVersion', '36'
        $n = $n -replace '(?m)^[ \t]*ndkVersion[ \t]*=?[ \t]*flutter\.ndkVersion[ \t]*\r?$', ''

        if ($name -eq "build.gradle.kts") {
            $usesKotlinBlock = $n -match '(?m)^\s*kotlin\s*\{'
            $hasKotlinPlugin = $n -match 'org\.jetbrains\.kotlin\.android|kotlin-android'
            if ($usesKotlinBlock -and -not $hasKotlinPlugin) {
                $n = $n -replace '(id\("com\.android\.library"\))', ('$1' + "`n    id(`"org.jetbrains.kotlin.android`")")
            }
        }

        # speech_to_text: remove the unsupported kotlin { compilerOptions { ... } } block
        if ($pkg.Name -like "speech_to_text-*" -and $name -eq "build.gradle") {
            $n = [regex]::Replace($n, '(?s)[ \t]*kotlin\s*\{\s*compilerOptions\s*\{[^{}]*\}\s*\}', '')
        }

        if ($n -ne $orig) {
            [System.IO.File]::WriteAllText($f, $n, $utf8)
            Write-Host "Patched: $($pkg.Name)\android\$name"
        }
    }
}
Write-Host "Done."