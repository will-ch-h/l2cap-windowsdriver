# Fetches Microsoft's bthecho L2CAP sample at one exact commit, checks every
# file against sample.sha256, and applies patches/ in order. Each patch starts
# with an explanation. Any mismatch stops the script.
#
# Run:  pwsh ./setup.ps1   (then see BUILD.md)
$ErrorActionPreference = 'Stop'

$commit = 'd5569c08aa2818c6240744bb47a00f67f20fdb54'
$repo   = 'https://github.com/microsoft/windows-driver-samples.git'
$src    = Join-Path $PSScriptRoot 'src'
$bth    = Join-Path $src 'bluetooth/bthecho'

# PowerShell does not stop when a program fails, so check each time.
function Invoke-Git {
    & git @args
    if ($LASTEXITCODE -ne 0) { throw "git $($args -join ' ') failed" }
}

if (Test-Path $src) { throw "src already exists. Delete it to start again: changes in it are never reused." }

Invoke-Git clone --quiet --filter=blob:none --sparse --no-checkout -c core.autocrlf=false $repo $src
Invoke-Git -C $src sparse-checkout set bluetooth/bthecho
Invoke-Git -C $src -c advice.detachedHead=false checkout --quiet $commit

# --- verify ------------------------------------------------------------------
$expected = @{}
foreach ($line in Get-Content (Join-Path $PSScriptRoot 'sample.sha256')) {
    $hash, $name = $line -split '\s+', 2
    $expected[$name] = $hash
}
$actual = Get-ChildItem $bth -Recurse -File | Where-Object Name -ne 'README.md'
foreach ($file in $actual) {
    $name = [IO.Path]::GetRelativePath($src, $file.FullName).Replace('\', '/')
    if (-not $expected.ContainsKey($name)) { throw "Unexpected file: $name" }
    if ((Get-FileHash $file.FullName -Algorithm SHA256).Hash -ne $expected[$name]) { throw "Hash mismatch: $name" }
}
if ($actual.Count -ne $expected.Count) { throw "Files are missing from the sample" }

# --- change ------------------------------------------------------------------
foreach ($patch in Get-ChildItem (Join-Path $PSScriptRoot 'patches') -Filter *.patch | Sort-Object Name) {
    Invoke-Git -C $src apply --index $patch.FullName
    Write-Host "Applied $($patch.Name)"
}

# INF: bind to the AirPods service node, set names.
$inx = Join-Path $bth 'bthcli/sys/BthEchoSampleCli.inx'
(Get-Content $inx -Raw) `
  -replace '\{c07508f2-b970-43ca-b5dd-cc4f2391bef4\}', '{74ec2172-0bad-4d01-8f77-997b2be0722a}' `
  -replace '"TODO-Set-Provider"',     '"L2CAP Bridge"' `
  -replace '"TODO-Set-Manufacturer"', '"L2CAP Bridge"' `
  -replace '"Bluetooth Echo Sample Client"', '"AirPods AAP L2CAP Channel"' `
  -replace 'BthEchoSampleCli\.SVCDESC = "BthEchoSampleCli"', 'BthEchoSampleCli.SVCDESC = "AirPods AAP L2CAP Channel Driver"' |
  Set-Content $inx
if ((Get-Content $inx -Raw) -notmatch '74ec2172-0bad-4d01-8f77-997b2be0722a') { throw "INF bind patch missed" }

Write-Host "Ready. Now see BUILD.md."
