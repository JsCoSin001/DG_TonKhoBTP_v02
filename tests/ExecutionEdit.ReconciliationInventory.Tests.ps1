param([string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" -TestAssemblyPath $TestAssemblyPath
$path=$null
try {
    $path=New-EEReconciliationFixture
    Invoke-EESql "INSERT INTO KeHoach(id,MaKeHoach,NgayKeHoach,Users_id) VALUES(2,'KH-RESERVED','2026-11-20',1); INSERT INTO KeHoachHang(id,KeHoach_ID,DanhSachMaSP_ID) VALUES(41,2,1); INSERT INTO KeHoachCatNhom(id,KeHoachHang_ID,TonCuonLe_ID) VALUES(49,41,70); INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(59,49,340);"
    $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
    $r=New-EERequest (Invoke-EE Load @($q));Add-EEObservation $r '22222222-2222-4222-8222-222222222222' 70 0 330
    $p=Invoke-EE Preview @($r);Assert-EE $p.Valid "Real stock correction must remain possible: $($p.Message)"
    Assert-EE ($p.Reconciliation.ReelBalances[70].Shortage -eq 10) 'Preview shows 340 reserved minus 330 actual'
    $result=Invoke-EE Save @($r);Assert-EE $result.Success "Save physical truth despite reservations: $($result.Message)"
    Assert-EE ($result.NewSnapshot.ReelBalances[70].StockLength -eq 330 -and $result.NewSnapshot.ReelBalances[70].ReservedLength -eq 340 -and $result.NewSnapshot.ReelBalances[70].Shortage -eq 10) 'Saved stock, reservations and shortage are independent'
    Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCanCat FROM KeHoachCatChiTiet WHERE id=59') -eq 340) 'Correction never shrinks another plan'
    $legacy=New-EERequest (Invoke-EE Load @($q));$m=New-EEObject 'ReelMarkerEdit';$m.ReelId=70;$m.NewEnd=1330;$m.NewDirection=1;$m.Reason='MARKERS';$legacy.ReelEdits.Add($m)
    Assert-EE (-not (Invoke-EE Save @($legacy)).Success) 'Other adjustment paths retain their reservation guard'
    Invoke-EESql 'UPDATE KeHoachCatChiTiet SET ChieuDaiCanCat=300 WHERE id=59'
    Assert-EE ((Invoke-EE Load @($q)).ReelBalances[70].Shortage -eq 0) 'Shortage disappears dynamically when reservations are resolved'
} finally {if($path){Close-ExecutionEditFixture $path}}
$path=$null
try {
    $path=New-EEReconciliationFixture
    $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
    $r=New-EERequest (Invoke-EE Load @($q));Add-EEObservation $r '11111111-1111-4111-8111-111111111111' 80 0 420
    $result=Invoke-EE Save @($r);Assert-EE $result.Success 'Actual 80 is accepted for planned 100'
    Assert-EE ($result.NewSnapshot.ReelBalances[70].StockLength -eq 370 -and $result.NewSnapshot.ReelBalances[70].ReservedLength -eq 0) 'Completed work does not reserve a phantom missing 20 m'
    Assert-EE ($result.NewSnapshot.Rows[0].Done -and $result.NewSnapshot.Rows[0].Length -eq 100 -and $result.NewSnapshot.Rows[0].ActualCutLength -eq 80) 'Physical completion fulfils the original planned work'
    Write-Output 'PASS: actual stock survives over-reservation, dynamic shortage, legacy guards and 80/100 completion'
} finally {if($path){Close-ExecutionEditFixture $path}}
