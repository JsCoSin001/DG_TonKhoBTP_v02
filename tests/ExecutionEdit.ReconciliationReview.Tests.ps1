param([string]$TestAssemblyPath,[ValidateSet('All','Direction','Conversion')][string]$Case='All')
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" -TestAssemblyPath $TestAssemblyPath
$first='11111111-1111-4111-8111-111111111111';$second='22222222-2222-4222-8222-222222222222'
if($Case -in @('All','Direction')){
    $c=New-EEReconciliationContext
    $h=$c.LiveCuts[2];$h['SoDauTruoc']=400;$h['SoCuoiTruoc']=0;$h['SoDauCat']=0;$h['SoCuoiCat']=50
    $h['SoDauSau']=400;$h['SoCuoiSau']=50;$h['HeSoChieu']=-1
    $h['DieuChinhThongSo']='{"phien_ban":1,"truoc_dieu_chinh":{"so_dau":0,"so_cuoi":400,"chieu":1},"sau_dieu_chinh":{"so_dau":400,"so_cuoi":0,"chieu":-1},"truong_nguoi_dung_thay_doi":["so_cuoi","chieu"],"so_dau_tinh_lai":true}'
    $c.Operations[1].After['reel']['SoDau']=400;$c.Operations[1].After['reel']['SoCuoi']=50
    $row=$c.ChainRows[1];$row.BeforeStart=400;$row.BeforeEnd=0;$row.CutStart=0;$row.CutEnd=50
    $row.AfterStart=400;$row.AfterEnd=50;$row.CutDirection=-1
    $r=New-EEObject 'ExecutionEditRequest';Add-EEObservation $r $first 100 400 0 1
    $p=Invoke-EEReconciliationPlanner $c $r.CutObservations
    Assert-EE $p.Preview.Valid 'Earlier post-cut reversal can be reconciled'
    $later=$p.Preview.Rows[1].Proposed
    Assert-EE ($later.CutDirection -eq -1 -and $later.CutStart -eq 0 -and $later.CutEnd -eq 50) 'A recorded later choice of cutting end must stay 0 to 50, not switch to 400 to 350'
    Assert-EE ($later.AfterStart -eq 400 -and $later.AfterEnd -eq 50) 'Physical stock retains the correct oriented markers, not merely the same length'
    Write-Output 'PASS: later explicit cutting end survives an earlier orientation correction'
}
if($Case -in @('All','Conversion')){
    $path=$null
    try{
        $path=New-ExecutionEditFixture
        Invoke-EESql 'UPDATE TTCuonDay SET ChieuDai_1cuon=500 WHERE id=30; UPDATE KeHoachHangQuyCachCuonChan SET ChieuDai1Cuon=500 WHERE id=80; UPDATE KeHoachCatChiTiet SET ChieuDaiCanCat=100 WHERE id=62; UPDATE KeHoachCatChiTiet SET ChieuDaiCanCat=50 WHERE id=63;'
        $raw='cuontp;MB001;500;RECONCILIATION-REVIEW'
        $cut=Invoke-EEB3 $path cut @{raw_qr=$raw;ke_hoach_id=1;ke_hoach_hang_id=40;group_id=51;detail_id=62;operation_token=$first}
        Assert-EE $cut.ok 'Real first full-reel conversion'
        $reel=[long](Get-EEScalar 'SELECT TonCuonLe_ID FROM LichSuCat WHERE KeHoachCatChiTiet_ID=62')
        Invoke-EESql "INSERT INTO KeHoach(id,MaKeHoach,NgayKeHoach,Users_id) VALUES(2,'KH-REVIEW-OTHER','2026-11-20',1); INSERT INTO KeHoachHang(id,KeHoach_ID,DanhSachMaSP_ID) VALUES(41,2,1); INSERT INTO KeHoachCatNhom(id,KeHoachHang_ID,TonCuonLe_ID) VALUES(49,41,$reel); INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(59,49,50);"
        Assert-EE (Invoke-EEB3 $path cut @{raw_qr=$raw;ke_hoach_id=2;ke_hoach_hang_id=41;group_id=49;detail_id=59;operation_token=$second}).ok 'Real later cross-plan cut'
        $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,$reel)
        $r=New-EERequest (Invoke-EE Load @($q));Add-EEObservation $r $first 100 10 410 1 $true
        Assert-EE (Invoke-EE Save @($r)).Success 'First save confirms the initial 0-500 to 10-510 numbering boundary'
        $boundary=Get-EEScalar 'SELECT DieuChinhThongSo FROM LichSuCat WHERE KeHoachCatChiTiet_ID=62'
        Assert-EE (-not [string]::IsNullOrWhiteSpace($boundary)) 'Initial numbering boundary is recorded'
        $origin=Get-EEScalar 'SELECT group_concat(TruocJson || SauJson) FROM B3ThaoTac'
        Invoke-EESql "UPDATE KeHoach SET TrangThai='HUY' WHERE id=1"
        $q=New-EEObject 'ExecutionDetailQuery' @([long]2,[long]41,$null,$reel)
        $r=New-EERequest (Invoke-EE Load @($q));Add-EEObservation $r $second 60 10 350
        $p=Invoke-EE Preview @($r)
        Assert-EE $p.Valid "Cancelled first conversion must remain an unchanged anchor: $($p.Message)"
        Assert-EE (Invoke-EE Save @($r)).Success 'Second actual correction can save with first plan cancelled'
        Assert-EE ((Get-EEScalar 'SELECT DieuChinhThongSo FROM LichSuCat WHERE KeHoachCatChiTiet_ID=62') -ceq $boundary) 'Initial numbering boundary survives later corrections byte for byte'
        Assert-EE ((Get-EEScalar 'SELECT group_concat(TruocJson || SauJson) FROM B3ThaoTac') -ceq $origin) 'Original operation ledger stays immutable'
        Assert-EE ((Get-EEScalar "SELECT COUNT(*) FROM B2DieuChinhSuKien WHERE MaLanLuu='$($r.ChangeId)' AND DoiTuong='CUT' AND DoiTuong_ID=(SELECT id FROM LichSuCat WHERE KeHoachCatChiTiet_ID=62)") -eq 0) 'No spurious correction to the cancelled first cut'
        Write-Output 'PASS: repeated full-conversion reconciliation preserves immutable initial numbering and cancelled anchors'
    }finally{if($path){Close-ExecutionEditFixture $path}}
}
