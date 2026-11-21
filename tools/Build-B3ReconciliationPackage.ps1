param([string]$OutputDirectory)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.IO.Compression
$repository=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$source=[IO.Path]::GetFullPath((Join-Path $repository 'integrations/B3'))
if(-not $OutputDirectory){$OutputDirectory=Join-Path $repository 'artifacts'}
$output=[IO.Path]::GetFullPath($OutputDirectory)
$null=New-Item -ItemType Directory -Path $output -Force
$zipPath=Join-Path $output 'CatDay_DG-reconciliation.zip'
$manifestPath=Join-Path $output 'CatDay_DG-reconciliation.manifest.json'
$rootFiles=@('artisan','composer.json','composer.lock','package.json','phpunit.xml','vite.config.js','README.md','README.execution-edit.md')
$roots=@('app','bootstrap','config','database/sql','public','resources','routes','tests','docs')
$files=New-Object 'Collections.Generic.List[object]'
foreach($file in $rootFiles){$path=Join-Path $source $file;if(Test-Path -LiteralPath $path){$files.Add((Get-Item -LiteralPath $path))}}
foreach($directory in $roots){
    $path=Join-Path $source $directory
    if(Test-Path -LiteralPath $path){foreach($file in Get-ChildItem -LiteralPath $path -File -Recurse){$files.Add($file)}}
}
function RelativeName($file){return $file.FullName.Substring($source.Length+1).Replace('\','/')}
function SourceHash([string]$path){
    $stream=[IO.File]::OpenRead($path);$hash=[Security.Cryptography.SHA256]::Create()
    try {return [BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-','')} finally {$hash.Dispose();$stream.Dispose()}
}
function AllowedName([string]$name){
    return $name -notmatch '(^|/)(\.env[^/]*|vendor|node_modules|storage|cache|\.git)(/|$)|\.(db|sqlite|sqlite3|pem|key|pfx|log)$|(^|/)\.\.(/|$)' -and
        $name -notmatch '(^|/)(auth\.json|hot|\.phpunit[^/]*|Thumbs\.db)$'
}
$selected=@($files | Where-Object {AllowedName (RelativeName $_)} | Sort-Object FullName -Unique)
if($selected.Count -lt 50){throw 'Unexpectedly incomplete B3 source tree'}
# Replace only this explicitly named build output; never touch the supplied source ZIP.
if(Test-Path -LiteralPath $zipPath){Remove-Item -LiteralPath $zipPath}
$manifest=New-Object 'Collections.Generic.List[object]'
$archive=[IO.Compression.ZipFile]::Open($zipPath,[IO.Compression.ZipArchiveMode]::Create)
try {
    foreach($file in $selected){
        if($file.Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Linked source is not permitted: $($file.FullName)"}
        $name=RelativeName $file
        $entry=[IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive,$file.FullName,$name,[IO.Compression.CompressionLevel]::Optimal)
        $manifest.Add([ordered]@{path=$name;bytes=$file.Length;sha256=(SourceHash $file.FullName)})
    }
} finally {$archive.Dispose()}
# Reopen and hash every entry, so the manifest verifies the actual ZIP bytes.
$archive=[IO.Compression.ZipFile]::OpenRead($zipPath)
try {
    foreach($entry in $archive.Entries){
        if(-not (AllowedName $entry.FullName)){throw "Unsafe package entry: $($entry.FullName)"}
        $record=$manifest | Where-Object {$_.path -ceq $entry.FullName}
        $stream=$entry.Open();$hash=[Security.Cryptography.SHA256]::Create()
        try {$actual=[BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-','')} finally {$hash.Dispose();$stream.Dispose()}
        if($record.sha256 -cne $actual -or $record.bytes -ne $entry.Length){throw "Package verification failed: $($entry.FullName)"}
    }
} finally {$archive.Dispose()}
$body=[ordered]@{source='integrations/B3';files=@($manifest.ToArray())}|ConvertTo-Json -Depth 5
[IO.File]::WriteAllText($manifestPath,$body,(New-Object Text.UTF8Encoding($false)))
$zipHash=SourceHash $zipPath
[IO.File]::WriteAllText(($zipPath+'.sha256'),($zipHash+'  '+[IO.Path]::GetFileName($zipPath)+[Environment]::NewLine),(New-Object Text.UTF8Encoding($false)))
Write-Output "B3 source package: $zipPath ($($manifest.Count) files)"
Write-Output "SHA256: $zipHash"
