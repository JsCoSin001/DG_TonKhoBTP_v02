param([string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" -TestAssemblyPath $TestAssemblyPath
$path=$null
try {
    $path=New-EEReconciliationFixture
    Invoke-EESql "INSERT INTO KeHoach(id,MaKeHoach,NgayKeHoach,Users_id) VALUES(2,'KH-OTHER','2026-11-20',1); INSERT INTO KeHoachHang(id,KeHoach_ID,DanhSachMaSP_ID) VALUES(41,2,1); INSERT INTO KeHoachCatNhom(id,KeHoachHang_ID,TonCuonLe_ID) VALUES(49,41,70); INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(59,49,30);"
    $b3=Invoke-EEB3 $path cut @{raw_qr='LE-001';ke_hoach_id=2;ke_hoach_hang_id=41;group_id=49;detail_id=59;operation_token='33333333-3333-4333-8333-333333333333'}
    Assert-EE $b3.ok 'Other plan records a real later cut'
    $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
    $s=Invoke-EE Load @($q)
    Assert-EE ($s.Rows.Count -eq 2 -and $s.ReelChainRows.Count -eq 3) 'Requested scope stays separate from the full reel chain'
    Assert-EE ($s.ReelChainRows[2].DetailId -eq 59 -and $s.ReelChainRows[2].PlanId -eq 2 -and $s.ReelChainRows[2].PlanCode -eq 'KH-OTHER') 'Chain uses operation order, not detail/group order'
    Assert-EE (-not $s.ReelChainRows[2].IsInRequestedScope) 'Cross-plan row is explicitly identified'
    $c=$s.GetType().GetProperty('CutContext',[Reflection.BindingFlags]'Instance,NonPublic').GetValue($s)
    Assert-EE ($c.SourceLengths[70] -eq 500) 'Original source remains 500, not current 320'
    Invoke-EESql "UPDATE KeHoach SET TrangThai='HUY' WHERE id=2"
    $s=Invoke-EE Load @($q)
    Assert-EE ($s.ReelChainRows[2].PlanStatus -eq 'HUY') 'Cancelled dependencies remain visible for validation'
    Write-Output 'PASS: full cross-plan reel chain, immutable source length, operation order and cancelled dependencies'
} finally {if($path){Close-ExecutionEditFixture $path}}
