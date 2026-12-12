param(
    [string]$WorkspaceRoot=(Split-Path $PSScriptRoot -Parent),
    [string]$EvidenceDirectory,
    [string]$BinDirectory,
    [string]$Case
)
$ErrorActionPreference='Stop'
$bin=if($BinDirectory){(Resolve-Path -LiteralPath $BinDirectory).Path}else{Join-Path $WorkspaceRoot 'DG_TonKhoBTP_v02/bin/Debug'}
$evidence=if($EvidenceDirectory){[IO.Path]::GetFullPath($EvidenceDirectory)}else{Join-Path $WorkspaceRoot 'docs/verification/uc-bctonkho-evidence'}
$compiler='C:\Program Files\Microsoft Visual Studio\18\Community\MSBuild\Current\Bin\Roslyn\csc.exe'
$harness=Join-Path $bin 'UC_BCTonKho.Acceptance.exe'
& $compiler /nologo /target:exe /platform:x64 /langversion:8.0 "/out:$harness" "/reference:$bin/DG_TonKhoBTP_v02.exe" "/reference:$bin/System.Data.SQLite.dll" /reference:System.Data.dll /reference:System.Core.dll /reference:System.Windows.Forms.dll /reference:System.Drawing.dll /reference:System.IO.Compression.dll /reference:System.IO.Compression.FileSystem.dll (Join-Path $PSScriptRoot 'UC_BCTonKho.Acceptance.cs') | Out-Host
if($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $harness)){throw 'Acceptance harness compilation failed'}
Copy-Item -LiteralPath (Join-Path $bin 'DG_TonKhoBTP_v02.exe.config') -Destination (Join-Path $bin 'UC_BCTonKho.Acceptance.exe.config') -Force
$arguments=@($WorkspaceRoot,$evidence)
if($Case){$arguments+=$Case}
& $harness @arguments 2>&1 | Tee-Object -FilePath (Join-Path $evidence 'acceptance.log')
exit $LASTEXITCODE
