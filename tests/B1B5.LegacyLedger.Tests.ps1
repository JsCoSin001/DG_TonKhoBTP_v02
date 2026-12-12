# TEST ONLY - copy into tests/ in the C# repo. Requires existing TestSupport,
# Windows PowerShell x64 STA, built assembly, PHP SQLite and fresh test fixture.
# Intentionally does not invoke C# B4 API (not implemented until T05b).
param([string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" $TestAssemblyPath
$path=$null
try {
    $path=New-ExecutionEditFixture -WithoutMigration
    Apply-ExecutionEditMigration $path
    $sqlPath=Join-Path $PSScriptRoot '../database/Migration_B4_20261208.sql'
    Assert-EE (Test-Path $sqlPath) 'Missing approved B4 SQL'
    $colCount="SELECT (SELECT COUNT(*) FROM pragma_table_info('LichSuCat') WHERE name IN ('FlgXuatKho','NguoiXacNhanXuat','ThoiGianXuatKho','GhiChuXuatKho'))+(SELECT COUNT(*) FROM pragma_table_info('LichSuLayCuon') WHERE name IN ('FlgXuatKho','NguoiXacNhanXuat','ThoiGianXuatKho','GhiChuXuatKho'))"
    Assert-EE ((Get-EEScalar $colCount) -eq 0) 'Legacy fixture must start at 0/8'
    Invoke-EESql 'UPDATE TonCuonLe SET SoCuoi=500 WHERE id=70'
    $first='11111111-1111-4111-8111-111111111111'
    $second='22222222-2222-4222-8222-222222222222'
    $null=Add-EETestCut $path 60 $first
    $null=Add-EETestCut $path 61 $second
    $original=Get-EEScalar "SELECT SauJson FROM B3ThaoTac WHERE MaThaoTac='$first'"
    $originalSecond=Get-EEScalar "SELECT SauJson FROM B3ThaoTac WHERE MaThaoTac='$second'"
    Assert-EE ($null -eq ($original | ConvertFrom-Json).history.PSObject.Properties['FlgXuatKho']) 'Original ledger predates B4'
    Invoke-EESql ([IO.File]::ReadAllText($sqlPath))
    Assert-EE ((Get-EEScalar $colCount) -eq 8) 'Migration creates 8 columns'
    $query=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
    # Match planned length for this T02 test; Q08 mismatch handling belongs to T05a.
    Invoke-EESql 'UPDATE KeHoachCatChiTiet SET ChieuDaiCanCat=140 WHERE id=60'
    $request=New-EERequest (Invoke-EE 'Load' @($query))
    $edit=New-EEObject 'CutLengthEdit'
    $edit.OperationToken=$first; $edit.Length=140; $edit.Direction=1; $edit.Note='T02 legacy ledger test'
    $request.CutEdits.Add($edit)
    Assert-EE ((Invoke-EE 'Preview' @($request)).Valid) 'Preview legacy ledger after migration'
    $result=Invoke-EE 'Save' @($request)
    Assert-EE $result.Success "First correction: $($result.Message)"
    Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 260) 'Corrected remaining length 260'
    # Simulate B4 database contract only; this is not a test of C# B4 UI/API.
    Invoke-EESql "UPDATE LichSuCat SET FlgXuatKho=1,NguoiXacNhanXuat='editor',ThoiGianXuatKho='2026-12-12T00:00:00Z' WHERE KeHoachCatChiTiet_ID=60; UPDATE LichSuCat SET FlgXuatKho=0,NguoiXacNhanXuat=NULL,ThoiGianXuatKho=NULL,GhiChuXuatKho=NULL WHERE KeHoachCatChiTiet_ID=60;"
    Invoke-EESql 'UPDATE KeHoachCatChiTiet SET ChieuDaiCanCat=130 WHERE id=60'
    $request=New-EERequest (Invoke-EE 'Load' @($query))
    $edit=New-EEObject 'CutLengthEdit'
    $edit.OperationToken=$first; $edit.Length=130; $edit.Direction=1; $edit.Note='T02 after export/cancel'
    $request.CutEdits.Add($edit)
    Assert-EE ((Invoke-EE 'Preview' @($request)).Valid) 'Preview after export/cancel'
    $result=Invoke-EE 'Save' @($request)
    Assert-EE $result.Success "Second correction: $($result.Message)"
    Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 270) 'Remaining 270 after second correction'
    Assert-EE ((Get-EEScalar "SELECT SauJson FROM B3ThaoTac WHERE MaThaoTac='$first'") -ceq $original) 'Original first JSON unchanged'
    Assert-EE ((Get-EEScalar "SELECT SauJson FROM B3ThaoTac WHERE MaThaoTac='$second'") -ceq $originalSecond) 'Original second JSON unchanged'
    $undo=New-EERequest (Invoke-EE 'Load' @($query)); Add-EEUndo $undo $second
    $result=Invoke-EE 'Save' @($undo)
    Assert-EE $result.Success "Undo after export/cancel and correction: $($result.Message)"
    Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 370) 'Undo restores corrected prior remaining length'
    Assert-EE ((Get-EEScalar 'SELECT COUNT(*) FROM LichSuCat') -eq 1) 'Only first cut remains'
    Write-Output 'PASS: legacy B3 ledger, B4 migration, correction, export/cancel, re-correction and undo'
} finally { Close-ExecutionEditFixture $path }
