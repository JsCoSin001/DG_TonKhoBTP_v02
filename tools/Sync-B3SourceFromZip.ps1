param(
    [string]$ZipPath='C:/Users/NK-Group/Desktop/CatDay_DG-main.zip',
    [string]$ManifestPath
)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$target=[IO.Path]::GetFullPath((Join-Path $repo 'integrations/B3'))
if(-not $ManifestPath){$ManifestPath=Join-Path $repo '.superpowers/sdd/2026-11-20-doi-chieu-thuc-te-cat-day/b3-zip-manifest.json'}
$prefix=$target.TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar
$zip=[IO.Compression.ZipFile]::OpenRead($ZipPath)
$manifest=@()
try {
    foreach($entry in $zip.Entries){
        if(-not $entry.Name){continue}
        $name=$entry.FullName.Replace('\','/')
        if(-not $name.StartsWith('CatDay_DG-main/')){throw "Unexpected archive root: $name"}
        $rel=$name.Substring('CatDay_DG-main/'.Length)
        if($rel -match '(^|/)\.\.(/|$)|:|^/'){throw "Unsafe archive path: $name"}
        if($rel -notmatch '^(app|public|resources|routes|tests|database/sql|docs)/' -and $rel -ne 'phpunit.xml'){continue}
        if($rel -match '(^|/)\.env|\.(db|sqlite|sqlite3|key|pfx)$'){continue}
        $destination=[IO.Path]::GetFullPath((Join-Path $target $rel))
        if(-not $destination.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)){throw "Path outside integration: $name"}
        $before=if(Test-Path -LiteralPath $destination){(Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash}else{''}
        $parent=Split-Path $destination
        if(-not (Test-Path -LiteralPath $parent)){New-Item -ItemType Directory -Path $parent -Force | Out-Null}
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$destination,$true)
        $after=(Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash
        $manifest+=@{path=$rel;before=$before;after=$after;changed=($before -ne $after)}
    }
} finally {$zip.Dispose()}
$manifestDir=Split-Path $ManifestPath
if(-not (Test-Path -LiteralPath $manifestDir)){New-Item -ItemType Directory -Path $manifestDir -Force | Out-Null}
[IO.File]::WriteAllText($ManifestPath,($manifest | ConvertTo-Json -Depth 4),(New-Object Text.UTF8Encoding($false)))
Write-Output ("Imported {0} source files; changed {1}; manifest {2}" -f $manifest.Count,@($manifest | Where-Object changed).Count,$ManifestPath)
