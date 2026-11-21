param([string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" -TestAssemblyPath $TestAssemblyPath
$first='11111111-1111-4111-8111-111111111111';$second='22222222-2222-4222-8222-222222222222'
foreach($case in @(@(100,70,330),@(120,50,330),@(120,70,310))) {
    $path=$null
    try {
        $path=New-EEReconciliationFixture
        $origin=Get-EEScalar "SELECT group_concat(TruocJson || SauJson,'|') FROM B3ThaoTac"
        $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
        $r=New-EERequest (Invoke-EE Load @($q))
        Add-EEObservation $r $second $case[1] 0 $case[2]
        if($case[0] -ne 100){Add-EEObservation $r $first $case[0] 0 (500-$case[0])}
        $preview=Invoke-EE Preview @($r)
        Assert-EE $preview.Valid "Preview actual $($case[0])/$($case[1]): $($preview.Message)"
        $saved=Invoke-EE Save @($r)
        Assert-EE $saved.Success "Save actual: $($saved.Message)"
        Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq $case[2]) 'Stock reflects the physical reel'
        Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCat FROM LichSuCat WHERE KeHoachCatChiTiet_ID=60') -eq $case[0]) 'First actual length'
        Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCat FROM LichSuCat WHERE KeHoachCatChiTiet_ID=61') -eq $case[1]) 'Second actual length'
        Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCanCat FROM KeHoachCatChiTiet WHERE id=60') -eq 100 -and (Get-EEScalar 'SELECT ChieuDaiCanCat FROM KeHoachCatChiTiet WHERE id=61') -eq 50) 'Plans are immutable during actual correction'
        Assert-EE ((Get-EEScalar "SELECT group_concat(TruocJson || SauJson,'|') FROM B3ThaoTac") -ceq $origin) 'Original operation ledger is immutable'
        Assert-EE ($saved.NewSnapshot.Rows.Count -eq 2 -and @($saved.NewSnapshot.Rows | Where-Object {-not $_.Done}).Count -eq 0) 'Both cuts still fulfil their planned work'
        $events=Get-EEScalar 'SELECT COUNT(*) FROM B2DieuChinhSuKien'
        Assert-EE (Invoke-EE Save @($r)).Success 'Repeated ChangeId recovers saved result'
        Assert-EE ((Get-EEScalar 'SELECT COUNT(*) FROM B2DieuChinhSuKien') -eq $events) 'Retry never duplicates corrections'
        $r.CutObservations[0].Note='Different request'
        Assert-EE (-not (Invoke-EE Save @($r)).Success) 'Changed content cannot reuse the same ChangeId'
    } finally {if($path){Close-ExecutionEditFixture $path}}
}
$path=$null
try {
    $path=New-EEReconciliationFixture
    $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
    Invoke-EESql 'UPDATE KeHoachCatChiTiet SET ChieuDaiCanCat=110 WHERE id=60'
    $legacy=New-EERequest (Invoke-EE Load @($q));$edit=New-EEObject 'CutLengthEdit'
    $edit.OperationToken=$first;$edit.Length=110;$edit.Direction=1;$edit.Note='Legacy correction';$legacy.CutEdits.Add($edit)
    Assert-EE (Invoke-EE Save @($legacy)).Success 'Existing CUT_LENGTH audit can be written'
    $r=New-EERequest (Invoke-EE Load @($q));Add-EEObservation $r $second 50 0 330;Add-EEObservation $r $first 120 0 380
    $saved=Invoke-EE Save @($r);Assert-EE $saved.Success "CUT_ACTUAL follows CUT_LENGTH: $($saved.Message)"
    $s=Invoke-EE Load @($q)
    Assert-EE ($s.Rows[0].ActualCutLength -eq 120 -and $s.Rows[1].AfterEnd -eq 330) 'Mixed audit versions replay exactly once'
    $r=New-EERequest $s;Add-EEObservation $r $second 60 0 320
    Assert-EE (Invoke-EE Save @($r)).Success 'A subsequent correction uses the effective chain'
    Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 320) 'Repeated edits do not compound consumption'
} finally {if($path){Close-ExecutionEditFixture $path}}
$path=$null
try {
    $path=New-EEReconciliationFixture
    $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
    $r=New-EERequest (Invoke-EE Load @($q));Add-EEObservation $r $first 120 0 380;Add-EEObservation $r $second 70 0 310
    Invoke-EESql "CREATE TRIGGER FailSecondCorrection BEFORE UPDATE ON LichSuCat WHEN OLD.KeHoachCatChiTiet_ID=61 BEGIN SELECT RAISE(ABORT,'TEST_ROLLBACK'); END;"
    Assert-EE (-not (Invoke-EE Save @($r)).Success) 'A later write failure rejects the batch'
    Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCat FROM LichSuCat WHERE KeHoachCatChiTiet_ID=60') -eq 100 -and (Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 350) 'Earlier writes and stock roll back together'
    Assert-EE ((Get-EEScalar 'SELECT COUNT(*) FROM B2DieuChinhLanLuu') -eq 0) 'Rollback includes the audit batch'
} finally {if($path){Close-ExecutionEditFixture $path}}
Write-Output 'PASS: actual 100/70, 120/50, 120/70; plan/ledger preservation, mixed audit replay, retries and transaction rollback'
