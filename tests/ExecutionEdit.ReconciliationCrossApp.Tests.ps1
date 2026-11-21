param([string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" -TestAssemblyPath $TestAssemblyPath
$first='11111111-1111-4111-8111-111111111111';$second='22222222-2222-4222-8222-222222222222'
foreach($case in @(@(100,70,330),@(120,50,330),@(120,70,310),@(100,80,320))) {
    $path=$null
    try {
        $path=New-EEReconciliationFixture
        Invoke-EESql 'INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(64,50,70)'
        $scan=Invoke-EEB3 $path scan @{raw_qr='LE-001';ke_hoach_id=1}
        $origin=Get-EEScalar 'SELECT group_concat(TruocJson || SauJson) FROM B3ThaoTac'
        $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
        $r=New-EERequest (Invoke-EE Load @($q));Add-EEObservation $r $second $case[1] 0 $case[2]
        if($case[0] -ne 100){Add-EEObservation $r $first $case[0] 0 (500-$case[0])}
        $saved=Invoke-EE Save @($r);Assert-EE $saved.Success "B2 reconciliation: $($saved.Message)"
        $work=Invoke-EEB3 $path worklist @{ke_hoach_id=1}
        $done=@($work.result | Where-Object {$_.completed})
        Assert-EE ($done.Count -eq 2) 'Both original operations fulfil the plan'
        $last=$done | Where-Object {$_.detail_id -eq 61}
        Assert-EE ($last.planned_length -eq 50 -and $last.actual_length -eq $case[1] -and $last.so_cuoi -eq $case[2]) 'B3 reads effective actual lengths and markers'
        $events=Get-EEScalar 'SELECT COUNT(*) FROM B2DieuChinhSuKien'
        Assert-EE (Invoke-EE Save @($r)).Success 'Idempotent retry'
        Assert-EE ((Get-EEScalar 'SELECT COUNT(*) FROM B2DieuChinhSuKien') -eq $events) 'No duplicate audit'
        Assert-EE ((Get-EEScalar 'SELECT group_concat(TruocJson || SauJson) FROM B3ThaoTac') -ceq $origin) 'Immutable origin'
        $p=@{raw_qr='LE-001';ke_hoach_id=1;ke_hoach_hang_id=40;group_id=50;detail_id=64;operation_token='33333333-3333-4333-8333-333333333333';source_version=$scan.result.source_version}
        Assert-EE ((Invoke-EEB3 $path cut $p).error_code -eq 'SOURCE_STATE_CHANGED') 'B3 version from before B2 save cannot cut'
        $withoutVersion=$p.Clone();$withoutVersion.Remove('source_version')
        Assert-EE ((Invoke-EEB3 $path cut $withoutVersion).error_code -eq 'SOURCE_STATE_CHANGED') 'Omitting the version cannot bypass a real B2 actual correction'
        $fresh=Invoke-EEB3 $path scan @{raw_qr='LE-001';ke_hoach_id=1}
        Assert-EE ($fresh.result.parameters.end -eq $case[2]) 'Rescan reads reconciled stock'
        $p.source_version=$fresh.result.source_version
        Assert-EE (Invoke-EEB3 $path cut $p).ok 'Fresh cut uses the new stock'
        Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq ($case[2]-70)) 'Third cut starts from actual remaining markers'
    } finally {if($path){Close-ExecutionEditFixture $path}}
}
$path=$null
try {
    $path=New-EEReconciliationFixture
    Invoke-EESql 'INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(64,50,200),(65,50,140)'
    $old=Invoke-EEB3 $path scan @{raw_qr='LE-001';ke_hoach_id=1}
    $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
    $r=New-EERequest (Invoke-EE Load @($q));Add-EEObservation $r $second 70 0 330
    Assert-EE (Invoke-EE Save @($r)).Success 'B2 saves truth despite shortage'
    $scan=Invoke-EEB3 $path scan @{raw_qr='LE-001';ke_hoach_id=1}
    Assert-EE ($scan.result.reservation_shortage -eq 10) 'Scan exposes shortage 10'
    foreach($d in $scan.result.selected_context.groups[0].details){Assert-EE (-not $d.selectable) 'Every cut blocked during shortage'}
    $p=@{raw_qr='LE-001';ke_hoach_id=1;ke_hoach_hang_id=40;group_id=50;detail_id=64;operation_token='33333333-3333-4333-8333-333333333333'}
    $recover=Invoke-EEB3 $path recover $p
    Assert-EE (-not $recover.result.active -and $recover.result.reservation_shortage -eq 10) 'Session blocks shortage'
    $p.source_version=$scan.result.source_version
    Assert-EE ((Invoke-EEB3 $path cut $p).error_code -eq 'RESERVATION_SHORTAGE') 'Write rechecks shortage'
    Invoke-EESql 'UPDATE KeHoachCatChiTiet SET ChieuDaiCanCat=100 WHERE id=65'
    Assert-EE (Invoke-EEB3 $path recover $p).result.active 'Rescheduling restores availability dynamically'
    foreach($end in @(1330,330)) {
        $r=New-EERequest (Invoke-EE Load @($q));$m=New-EEObject 'ReelMarkerEdit';$m.ReelId=70;$m.NewEnd=$end;$m.NewDirection=1;$m.Reason='MARKERS';$r.ReelEdits.Add($m)
        Assert-EE (Invoke-EE Save @($r)).Success 'ABA marker update'
    }
    $p.source_version=$scan.result.source_version
    Assert-EE ((Invoke-EEB3 $path cut $p).error_code -eq 'SOURCE_STATE_CHANGED') 'ABA cannot revive a version even with the same effective markers'
    $fresh=Invoke-EEB3 $path scan @{raw_qr='LE-001';ke_hoach_id=1};$p.source_version=$fresh.result.source_version
    Assert-EE (Invoke-EEB3 $path cut $p).ok 'New scan cuts after shortage resolved'
} finally {if($path){Close-ExecutionEditFixture $path}}
$path=$null
try {
    $path=New-EEReconciliationFixture
    Invoke-EESql "INSERT INTO KeHoach(id,MaKeHoach,NgayKeHoach,Users_id) VALUES(2,'KH-OTHER','2026-11-20',1); INSERT INTO KeHoachHang(id,KeHoach_ID,DanhSachMaSP_ID) VALUES(41,2,1); INSERT INTO KeHoachCatNhom(id,KeHoachHang_ID,TonCuonLe_ID) VALUES(49,41,70); INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(59,49,50);"
    $third='33333333-3333-4333-8333-333333333333'
    Assert-EE (Invoke-EEB3 $path cut @{raw_qr='LE-001';ke_hoach_id=2;ke_hoach_hang_id=41;group_id=49;detail_id=59;operation_token=$third}).ok 'Real cross-plan cut'
    $q=New-EEObject 'ExecutionDetailQuery' @([long]2,[long]41,$null,[long]70)
    $r=New-EERequest (Invoke-EE Load @($q));Add-EEObservation $r $third 50 0 280;Add-EEObservation $r $second 50 0 330;Add-EEObservation $r $first 120 0 380
    Assert-EE (Invoke-EE Save @($r)).Success 'Unchanged 50 confirmed before correcting 120 in another plan'
    $work=Invoke-EEB3 $path worklist @{ke_hoach_id=1}
    Assert-EE (($work.result | Where-Object {$_.detail_id -eq 60}).actual_length -eq 120) 'Cross-plan worklist effective length'
    Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 280) 'All later physical observations stay consistent'} finally {if($path){Close-ExecutionEditFixture $path}}
Write-Output 'PASS: B2/B3 actual reconciliation cases, worklists, stale sessions, shortage and ABA'
