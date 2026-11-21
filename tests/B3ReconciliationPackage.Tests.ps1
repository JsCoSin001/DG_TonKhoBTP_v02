$ErrorActionPreference='Stop'
& "$PSScriptRoot/../tools/Build-B3ReconciliationPackage.ps1"
$zip=Join-Path $PSScriptRoot '../artifacts/CatDay_DG-reconciliation.zip'
$manifest=Get-Content (Join-Path $PSScriptRoot '../artifacts/CatDay_DG-reconciliation.manifest.json') -Raw | ConvertFrom-Json
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive=[IO.Compression.ZipFile]::OpenRead($zip)
try {
    if($archive.Entries.Count -ne $manifest.files.Count){throw 'Manifest does not cover the entire package'}
    foreach($entry in $archive.Entries){
        if($entry.FullName -match '(^|/)(\.env[^/]*|vendor|node_modules|storage|cache|\.git)(/|$)|\.(db|sqlite|sqlite3|pem|key|pfx)$|(^|/)\.\.(/|$)'){throw "Unsafe entry: $($entry.FullName)"}
    }
    foreach($required in @('artisan','composer.json','app/Services/B3/ReelParameters.php','public/js/cat-day/cat-day-ui.js')){
        if(-not $archive.GetEntry($required)){throw "Missing deployable source: $required"}
    }
} finally {$archive.Dispose()}
$expected=(Get-Content (Join-Path $PSScriptRoot '../artifacts/CatDay_DG-reconciliation.zip.sha256')).Split(' ')[0]
$stream=[IO.File]::OpenRead($zip);$hash=[Security.Cryptography.SHA256]::Create()
try {$actual=[BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-','')} finally {$hash.Dispose();$stream.Dispose()}
if($actual -ne $expected){throw 'ZIP checksum mismatch'}
Write-Output "PASS: safe B3 source ZIP, $($manifest.files.Count) files and verified SHA256"
