$utf8 = New-Object System.Text.UTF8Encoding($false)
$cache = if ($env:PUB_CACHE) { $env:PUB_CACHE } else { Join-Path $env:LOCALAPPDATA "Pub\Cache" }
Get-ChildItem (Join-Path $cache "hosted\pub.dev") -Directory -Filter "tflite_flutter-*" | ForEach-Object {
    $f = Join-Path $_.FullName "android\build.gradle"
    if (Test-Path $f) {
        $orig = [System.IO.File]::ReadAllText($f)
        $n = [regex]::Replace($orig, '(?m)^[ \t]*classpath\s+[''"]com\.android\.tools\.build:gradle:[^''"]+[''"][ \t]*\r?$', '')
        if ($n -ne $orig) {
            [System.IO.File]::WriteAllText($f, $n, $utf8)
            Write-Host "Patched: $($_.Name)"
        }
    }
}