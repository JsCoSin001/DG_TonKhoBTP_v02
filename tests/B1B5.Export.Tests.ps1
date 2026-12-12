# Candidate Windows test, not yet executed. Uses ONLY generated fixture and local PHP bridge.
param([string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" $TestAssemblyPath
$path=$null
function New-ExportRequest($snapshot,$row,[int]$target){
    $r=New-EEObject 'ExecutionExportRequest'; $r.Query=$snapshot.Query; $r.Kind=$row.Kind; $r.HistoryId=$row.HistoryId
    $r.ExpectedFlag=[int]$row.ExportFlag; $r.TargetFlag=$target; $r.ExpectedFactoryVersion=$snapshot.Versions['FACTORY']; $r.ExpectedRow=$row
    return $r
}
try {
    $path=New-ExecutionEditFixture
    Invoke-EESql 'UPDATE TonCuonLe SET SoCuoi=500 WHERE id=70'
    $first='11111111-1111-4111-8111-111111111111'; $second='22222222-2222-4222-8222-222222222222'
    $null=Add-EETestCut $path 60 $first; $null=Add-EETestCut $path 61 $second
    $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
    $s=Invoke-EE 'Load' @($q); $b=@($s.Rows | Where-Object {$_.OperationToken -eq $second})[0]
    $stock=Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70'
    $audit=Get-EEScalar 'SELECT COUNT(*) FROM B2DieuChinhLanLuu'; $ledger=Get-EEScalar "SELECT SauJson FROM B3ThaoTac WHERE MaThaoTac='$second'"
    $rq=New-ExportRequest $s $b 1; $out=Invoke-EE 'SetExportStatus' @($rq)
    Assert-EE $out.Success "Export B: $($out.Message)"
    Assert-EE ((Get-EEScalar 'SELECT FlgXuatKho FROM LichSuCat WHERE KeHoachCatChiTiet_ID=61') -eq 1) 'B exported'
    Assert-EE ((Get-EEScalar 'SELECT NguoiXacNhanXuat FROM LichSuCat WHERE KeHoachCatChiTiet_ID=61') -ceq 'editor') 'Current editor is actor'
    Assert-EE ((Get-EEScalar 'SELECT ThoiGianXuatKho FROM LichSuCat WHERE KeHoachCatChiTiet_ID=61') -match '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$') 'UTC recorded'
    Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq $stock) 'B4 preserves source'
    Assert-EE ((Get-EEScalar 'SELECT COUNT(*) FROM B2DieuChinhLanLuu') -eq $audit) 'No B4 audit'
    Assert-EE ((Get-EEScalar "SELECT SauJson FROM B3ThaoTac WHERE MaThaoTac='$second'") -ceq $ledger) 'B3 ledger immutable'
    Assert-EE (-not (Invoke-EE 'SetExportStatus' @($rq)).Success) 'Stale retry cannot write again'
    $s=Invoke-EE 'Load' @($q); $r=New-EERequest $s; Add-EEUndo $r $second
    Assert-EE (-not (Invoke-EE 'Save' @($r)).Success) 'Exported undo denied in DB'
    $r=New-EERequest $s; $edit=New-EEObject 'CutLengthEdit'; $edit.OperationToken=$first; $edit.Length=140; $edit.Direction=1; $edit.Note='QA'; $r.CutEdits.Add($edit)
    Assert-EE (-not (Invoke-EE 'Preview' @($r)).Valid) 'Dependent exported cut denied in preview'
    Assert-EE (-not (Invoke-EE 'Save' @($r)).Success) 'Dependent exported cut denied in save'
    Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq $stock) 'Failed save atomic'
    $b=@($s.Rows | Where-Object {$_.OperationToken -eq $second})[0]
    $cancel=Invoke-EE 'SetExportStatus' @((New-ExportRequest $s $b 0)); Assert-EE $cancel.Success "Cancel: $($cancel.Message)"
    Assert-EE ((Get-EEScalar 'SELECT COUNT(*) FROM LichSuCat WHERE KeHoachCatChiTiet_ID=61 AND FlgXuatKho=0 AND NguoiXacNhanXuat IS NULL AND ThoiGianXuatKho IS NULL AND GhiChuXuatKho IS NULL') -eq 1) 'Cancel clears all export metadata'
    $r=New-EERequest (Invoke-EE 'Load' @($q)); $r.CutEdits.Add($edit)
    Assert-EE (Invoke-EE 'Preview' @($r)).Valid 'Q08 preview accepts mismatch after cancel'
    $result=Invoke-EE 'Save' @($r); Assert-EE $result.Success "Q08 save: $($result.Message)"
    Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCanCat FROM KeHoachCatChiTiet WHERE id=60') -eq 150) 'Original plan kept'
    Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCat FROM LichSuCat WHERE KeHoachCatChiTiet_ID=60') -eq 140) 'Actual updated'
    $s=Invoke-EE 'Load' @($q); $a=@($s.Rows|Where-Object {$_.OperationToken -eq $first})[0]
    $out=Invoke-EE 'SetExportStatus' @((New-ExportRequest $s $a 1)); Assert-EE $out.Success 'Export mismatch after explicit confirmation'
    Write-Output 'PASS: B4 flag/actor/UTC, stale, cancellation, B3 direct and indirect protection, Q08 mismatch'
} finally {Close-ExecutionEditFixture $path}
