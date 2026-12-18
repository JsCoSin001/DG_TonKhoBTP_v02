# Kiem thu B2 lap ke hoach cat day (spec kiem ke 2026-12-17 muc 6.2, 6.4; TC3, TC8-TC10; Review Focus 5):
# ton cuon chan co dau theo nhom Lot, cot thieu, khong goi y nguon le cua nhom het ton, kiem tra lai khi luu,
# sua giam ke hoach dang thieu van luu duoc. Moi ca dung fixture tam rieng (ExecutionEdit + migration kiem ke).
# -Only <ten ca> chi chay mot ca.
param([string]$TestAssemblyPath, [string]$Only)
$ErrorActionPreference = 'Stop'
$script:Only = $Only
. (Join-Path $PSScriptRoot 'KiemKe.TestSupport.ps1') -TestAssemblyPath $TestAssemblyPath

$script:DbT = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.XuatKho.LapKeHoachCatDay_DB', $true)
$script:RowT = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Models.Kho.XuatKho.LapKeHoachCatDay_GridRow', $true)
$script:QC = 100

function Assert-Equal($Actual, $Expected, [string]$Message) {
    if ("$Actual" -cne "$Expected") { throw "ASSERT: $Message expected [$Expected], got [$Actual]" }
}
function Assert-True($Cond, [string]$Message) { if (-not $Cond) { throw "ASSERT: $Message" } }
# Kiem tra ly do bi chan trong $r.Loi. File chi dung ASCII nen mau dung '.' thay cho ky tu co dau:
#   $script:LoiKhaDung = "kha dung khong du", $script:LoiHetTon = "het ton kho", $script:LoiMauThuan = "mau thuan".
function Assert-LyDo($Result, [string]$Pattern, [string]$Message) {
    Assert-True ("$($Result.Loi)" -match $Pattern) "$Message (ly do thuc te: [$($Result.Loi)])"
}
$script:LoiKhaDung = 'kh. d.ng kh.ng ..'
$script:LoiHetTon = 'h.t t.n kho'
$script:LoiMauThuan = 'm.u thu.n'
$script:LoiCuonHet = '\(HET\)'

function Invoke-Db([string]$Method, [object[]]$Arguments) {
    try { return , $script:DbT.GetMethod($Method).Invoke($null, $Arguments) }
    catch { if ($_.Exception.InnerException) { throw $_.Exception.InnerException }; throw }
}

function Invoke-Case([string]$Name, [scriptblock]$Body) {
    if ($script:Only -and $Name -cne $script:Only) { return }
    $path = New-KiemKeFixture
    # Cot B2 ghi khi tao KeHoachHang moi, khong co trong base-schema (giong B1B5.Integration.Tests).
    Invoke-EESql 'ALTER TABLE KeHoachHang ADD COLUMN GhiChu TEXT; ALTER TABLE KeHoachHang ADD COLUMN DateInsert TEXT;'
    try { & $Body } finally { Close-KiemKeFixture $path }
    Write-Output "PASS $Name"
}

function Get-TenSp([long]$Sp) { return "SP kiem ke $Sp" }

# Tim theo ten san pham (nhu man hinh B2); tra ve mang dong luoi.
function Find-Rows([long]$Sp, $ExcludePlanId = $null) {
    $c = New-EEObject 'LapKeHoachCatDay_SearchCriteria'
    $c.SearchType = [Enum]::Parse($c.GetType().GetProperty('SearchType').PropertyType, 'TenSanPham')
    $c.SearchValue = Get-TenSp $Sp
    if ($null -ne $ExcludePlanId) { $c.KeHoach_IDDangSua = [long]$ExcludePlanId }
    return @(Invoke-Db 'TimKiem' @($c))[0]
}
function Find-Chan([long]$Sp, $ExcludePlanId = $null) {
    return @(Find-Rows $Sp $ExcludePlanId | Where-Object { $_.LoaiDong.ToString() -eq 'CuonChan' -and $_.ChieuDai1Cuon -eq $script:QC })
}
function Find-All {
    $c = New-EEObject 'LapKeHoachCatDay_SearchCriteria'
    $c.SearchType = [Enum]::Parse($c.GetType().GetProperty('SearchType').PropertyType, 'TatCa')
    return @(Invoke-Db 'TimKiem' @($c))[0]
}

function Get-GoiYTen([string]$Keyword) {
    $type = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Models.Kho.XuatKho.LapKeHoachCatDay_SearchType', $true)
    $task = Invoke-Db 'TimGoiYAsync' @([Enum]::Parse($type, 'TenSanPham'), $Keyword, [Threading.CancellationToken]::None)
    $dt = $task.GetAwaiter().GetResult()
    return @($dt.Rows | ForEach-Object { [string]$_['GiaTri'] })
}

# Ke hoach ACTIVE giu $Qty cuon chan quy cach $QC cua SP (KeHoach + KeHoachHang + KeHoachHangQuyCachCuonChan).
function Add-KeHoachGiu([string]$Ma, [long]$Sp, [int]$Qty) {
    $kh = Get-KKNextId 'KeHoach'
    $null = Invoke-KKScalar 'INSERT INTO KeHoach(id,MaKeHoach,NgayKeHoach,Users_id,TrangThai) VALUES(@id,@ma,''2026-12-16'',1,''ACTIVE'')' @{ '@id' = $kh; '@ma' = $Ma }
    $hang = Get-KKNextId 'KeHoachHang'
    $null = Invoke-KKScalar 'INSERT INTO KeHoachHang(id,KeHoach_ID,DanhSachMaSP_ID,SoLuongCuonCanLay) VALUES(@id,@kh,@sp,0)' @{ '@id' = $hang; '@kh' = $kh; '@sp' = $Sp }
    $qcId = Get-KKNextId 'KeHoachHangQuyCachCuonChan'
    $null = Invoke-KKScalar 'INSERT INTO KeHoachHangQuyCachCuonChan(id,KeHoachHang_ID,ChieuDai1Cuon,SoLuongCuonCanLay) VALUES(@id,@h,@qc,@n)' @{ '@id' = $qcId; '@h' = $hang; '@qc' = $script:QC; '@n' = $Qty }
    return $kh
}
function Get-SoLuongKeHoach([string]$Ma) {
    return Invoke-KKScalar 'SELECT q.SoLuongCuonCanLay FROM KeHoachHangQuyCachCuonChan q JOIN KeHoachHang h ON h.id=q.KeHoachHang_ID JOIN KeHoach k ON k.id=h.KeHoach_ID WHERE k.MaKeHoach=@m' @{ '@m' = $Ma }
}

function New-SaveRequest([string]$Ma, $PlanId) {
    $req = New-EEObject 'LapKeHoachCatDay_BatchSaveRequest'
    $req.MaKeHoach = $Ma; $req.NguoiCat = 'worker'
    if ($null -ne $PlanId) {
        $req.KeHoach_IDDuKien = [long]$PlanId
        $req.ExpectedExecutionRevision = (Invoke-Db 'LayKeHoachTheoMaVoiPhienBan' @($Ma)).ExecutionRevision
    }
    return $req
}
function Save-Rows([string]$Ma, $PlanId, $Rows) {
    $req = New-SaveRequest $Ma $PlanId
    foreach ($r in @($Rows)) { $req.DongCanLuu.Add($r) }
    return Invoke-Db 'LuuKeHoachBatch' @($req)
}
# Mo lai ke hoach da luu, dat so luong cuon chan moi va luu (sua ke hoach).
function Edit-SoLuong([string]$Ma, [int]$Qty) {
    $ctx = Invoke-Db 'LayKeHoachTheoMaVoiPhienBan' @($Ma)
    $row = @($ctx.Rows | Where-Object { $_.LoaiDong.ToString() -eq 'CuonChan' })[0]
    Assert-True ($null -ne $row) "ke hoach $Ma phai co dong cuon chan"
    $row.SoLuongCanLay = $Qty
    $req = New-EEObject 'LapKeHoachCatDay_BatchSaveRequest'
    $req.MaKeHoach = $Ma; $req.NguoiCat = 'worker'; $req.KeHoach_IDDuKien = $ctx.Header.Id
    $req.ExpectedExecutionRevision = $ctx.ExecutionRevision
    $req.DongCanLuu.Add($row)
    return Invoke-Db 'LuuKeHoachBatch' @($req)
}

function Get-SoDongGhi {
    return [string](Invoke-KKScalar @'
SELECT (SELECT COUNT(*) FROM KeHoach)||'/'||(SELECT COUNT(*) FROM KeHoachHang)||'/'||(SELECT COUNT(*) FROM KeHoachHangQuyCachCuonChan)
 ||'/'||(SELECT COUNT(*) FROM KeHoachCatNhom)||'/'||(SELECT COUNT(*) FROM KeHoachCatChiTiet)||'/'||(SELECT COUNT(*) FROM TTNhapKhoTP)
 ||'/'||(SELECT COUNT(*) FROM TTCuonDay)||'/'||(SELECT COUNT(*) FROM TonCuonLe)||'/'||(SELECT group_concat(SoLuongCuonCanLay) FROM KeHoachHangQuyCachCuonChan)
'@)
}

# 49 cuon (7+20+20+2) cung Bin/Lot, phieu KIEM_KE -4, lay nguyen 7/20/18 -> ton nhom 0, nguon duong rieng con 4.
function Add-Tc3Data([long]$Sp) {
    $bin = "E1-26$Sp/1-01-00"
    $p = @(); foreach ($n in 7, 20, 20, 2) { $p += Add-NhomChan -SpId $Sp -MaBin $bin -QuyCach $script:QC -SoCuon $n }
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId $bin) -QuyCach $script:QC -SoCuon -4
    $null = Add-LayNguyen $p[0] 7; $null = Add-LayNguyen $p[1] 20; $null = Add-LayNguyen $p[2] 18
}

Invoke-Case 'TC8_dat_truoc_80_thuc_te_70_thieu_10_kha_dung_0' {
    $sp = 9501
    $null = Add-NhomChan -SpId $sp -MaBin 'A1-L9501/1-01-00' -QuyCach $script:QC -SoCuon 70
    $null = Add-KeHoachGiu 'KH-TC8' $sp 80
    $row = @(Find-Chan $sp)
    Assert-Equal $row.Count 1 'TC8 so dong cuon chan'
    $row = $row[0]
    Assert-Equal $row.TonThucTe 70 'TC8 TonThucTe'
    Assert-Equal $row.DatTruoc 80 'TC8 DatTruoc'
    Assert-Equal $row.Thieu 10 'TC8 Thieu'
    Assert-Equal $row.TonKhaDung 0 'TC8 TonKhaDung'
    Assert-True (-not $row.CanEdit) 'TC8 khong cho tao cam ket moi'
}

Invoke-Case 'TC9_pool_ton_0_dat_truoc_15_van_nhan_dien' {
    $sp = 9502
    Add-Tc3Data $sp
    $null = Add-KeHoachGiu 'KH-TC9' $sp 15
    $row = @(Find-Chan $sp)
    Assert-Equal $row.Count 1 'TC9 dong pool ton 0 van xuat hien'
    Assert-Equal $row[0].TonThucTe 0 'TC9 TonThucTe'
    Assert-Equal $row[0].DatTruoc 15 'TC9 DatTruoc'
    Assert-Equal $row[0].Thieu 15 'TC9 Thieu'
    Assert-Equal $row[0].TonKhaDung 0 'TC9 TonKhaDung'
    $tatCa = @(Find-All | Where-Object { $_.DanhSachMaSP_ID -eq $sp -and $_.LoaiDong.ToString() -eq 'CuonChan' })
    Assert-Equal $tatCa.Count 1 'TC9 TatCa van nhan dien pool thieu'
    Assert-Equal $tatCa[0].Thieu 15 'TC9 TatCa Thieu'
}

Invoke-Case 'TC3_goi_y_khong_de_xuat_nguon_con_4' {
    $sp = 9503
    Add-Tc3Data $sp
    $ok = 9504
    $null = Add-NhomChan -SpId $ok -MaBin 'A1-L9504/1-01-00' -QuyCach $script:QC -SoCuon 3
    $goiY = @(Get-GoiYTen 'SP kiem ke 950')
    Assert-True ($goiY -notcontains (Get-TenSp $sp)) "TC3 khong goi y SP nhom ton 0: [$($goiY -join ';')]"
    Assert-True ($goiY -contains (Get-TenSp $ok)) "TC3 van goi y SP con ton: [$($goiY -join ';')]"
    Assert-Equal @(Find-Chan $sp).Count 0 'TC3 khong co dong cuon chan kha dung'
    $okRow = @(Find-Chan $ok)
    Assert-Equal $okRow.Count 1 'TC3 SP con ton co dong'
    Assert-Equal $okRow[0].TonKhaDung 3 'TC3 SP con ton kha dung'
}

Invoke-Case 'TC10_sua_giam_ke_hoach_dang_thieu_van_luu_duoc' {
    $sp = 9505
    $null = Add-NhomChan -SpId $sp -MaBin 'A1-L9505/1-01-00' -QuyCach $script:QC -SoCuon 70
    $null = Add-KeHoachGiu 'KH-A' $sp 80
    $r = Edit-SoLuong 'KH-A' 75
    Assert-True $r.ThanhCong "TC10 sua giam 80->75 phai luu duoc: $($r.Loi)"
    Assert-Equal (Get-SoLuongKeHoach 'KH-A') 75 'TC10 so luong sau sua giam'
    $r = Edit-SoLuong 'KH-A' 90
    Assert-True (-not $r.ThanhCong) 'TC10 sua tang 75->90 phai bi chan'
    Assert-LyDo $r $script:LoiKhaDung 'TC10 sua tang 75->90 bi chan vi khong du kha dung'
    Assert-Equal (Get-SoLuongKeHoach 'KH-A') 75 'TC10 sua tang bi chan khong doi du lieu'
    # Ke hoach khac cung pool: khong con kha dung -> bi chan; ke hoach cu khong bi tu sua/huy.
    $row = @(Find-Chan $sp)[0]
    Assert-Equal $row.Thieu 5 'TC10 dong tim moi thay thieu 5'
    $row.SoLuongCanLay = 1
    $r = Save-Rows 'KH-B' $null $row
    Assert-True (-not $r.ThanhCong) 'TC10 ke hoach moi khong duoc lay tu pool dang thieu'
    Assert-LyDo $r $script:LoiKhaDung 'TC10 ke hoach moi bi chan vi pool khong con kha dung'
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM KeHoach WHERE MaKeHoach=''KH-B''') 0 'TC10 ke hoach moi rollback'
    Assert-Equal (Get-SoLuongKeHoach 'KH-A') 75 'TC10 ke hoach cu giu nguyen khi luu ke hoach khac'
    # Xoa dong cua ke hoach dang thieu khong bi chan.
    $ctx = Invoke-Db 'LayKeHoachTheoMaVoiPhienBan' @('KH-A')
    $del = New-EEObject 'LapKeHoachCatDay_DeleteRequest'
    $del.KeHoach_ID = $ctx.Header.Id; $del.Row = @($ctx.Rows | Where-Object { $_.LoaiDong.ToString() -eq 'CuonChan' })[0]
    Assert-True (Invoke-Db 'KiemTraXoaDong' @($del)).CoTheXoa 'TC10 xoa dong ke hoach dang thieu duoc phep'
}

Invoke-Case 'TC10_cuon_HET_khong_cap_phat_moi' {
    $sp = 9506
    $nk = Add-NhomChan -SpId $sp -MaBin 'A1-L9506/1-01-00' -QuyCach $script:QC -SoCuon 5
    $cd = Get-KKCuonDayId $nk
    $tp = Get-KKTpId 'A1-L9506/1-01-00'
    $null = Invoke-KKScalar 'INSERT INTO TonCuonLe(id,MaCuon,TTThanhPham_ID,TTCuonDay_ID,SoDau,SoCuoi,TrangThai) VALUES(9601,''KK-HET-0'',@tp,@cd,40,40,''HET'')' @{ '@tp' = $tp; '@cd' = $cd }
    $null = Invoke-KKScalar 'INSERT INTO TonCuonLe(id,MaCuon,TTThanhPham_ID,TTCuonDay_ID,SoDau,SoCuoi,TrangThai) VALUES(9602,''KK-HET-LECH'',@tp,@cd,0,60,''HET'')' @{ '@tp' = $tp; '@cd' = $cd }
    $le = @(Find-Rows $sp | Where-Object { $_.LoaiDong.ToString() -eq 'CuonLe' })
    Assert-Equal $le.Count 0 'TC10 cuon HET khong xuat hien de chon'
    $le = @(Find-All | Where-Object { $_.LoaiDong.ToString() -eq 'CuonLe' -and $_.TonCuonLe_ID -ge 9601 })
    Assert-Equal $le.Count 0 'TC10 cuon HET khong xuat hien o TatCa'
    # Goi thang tang DB voi dong dung tay cho cuon HET (con do dai lech): phai bi chan.
    $row = [Activator]::CreateInstance($script:RowT, $true)
    $row.RowKey = 'PARTIAL|9602'
    $row.LoaiDong = [Enum]::Parse($script:RowT.GetProperty('LoaiDong').PropertyType, 'CuonLe')
    $row.DanhSachMaSP_ID = $sp; $row.TonCuonLe_ID = [long]9602; $row.TonThucTe = 60; $row.DatTruoc = 0
    $row.ChieuDai1Cuon = 60; $row.ChuoiChieuDaiCat = '10'; $row.TenSP = Get-TenSp $sp
    $r = Save-Rows 'KH-HET' $null $row
    Assert-True (-not $r.ThanhCong) 'TC10 khong cap phat moi tu cuon HET'
    Assert-LyDo $r $script:LoiCuonHet 'TC10 bi chan vi cuon da HET'
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM KeHoachCatNhom WHERE TonCuonLe_ID IN (9601,9602)') 0 'TC10 khong ghi nhom cat cho cuon HET'
}

Invoke-Case 'TC10_kiem_tra_lai_trong_giao_dich_khi_luu' {
    $sp = 9507
    $bin = 'A1-L9507/1-01-00'
    $null = Add-NhomChan -SpId $sp -MaBin $bin -QuyCach $script:QC -SoCuon 70
    $row = @(Find-Chan $sp)[0]
    Assert-Equal $row.TonKhaDung 70 'TC10 kha dung luc mo luoi'
    $row.SoLuongCanLay = 68
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId $bin) -QuyCach $script:QC -SoCuon -5
    $r = Save-Rows 'KH-C' $null $row
    Assert-True (-not $r.ThanhCong) 'TC10 luu sau khi co phieu KIEM_KE -5 phai bi chan'
    # Phieu KIEM_KE doi phien ban du lieu: lan luu dau bi chan vi du lieu da cu (phai reload), chua toi buoc kiem kha dung.
    Assert-LyDo $r 'reload' 'TC10 luu sau KIEM_KE -5 bi chan vi du lieu da cu (can reload)'
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM KeHoach WHERE MaKeHoach=''KH-C''') 0 'TC10 khong ghi ke hoach'
    # Lam moi ton tren luoi: thay 65; giu 68 van vuot kha dung -> chan; 65 -> luu duoc.
    $list = [Activator]::CreateInstance([Collections.Generic.List`1].MakeGenericType($script:RowT))
    $list.Add($row)
    $null = Invoke-Db 'LamMoiTonChoCacDong' @($list, $null)
    Assert-Equal $row.TonThucTe 65 'TC10 lam moi ton co dau'
    Assert-Equal $row.TonKhaDung 65 'TC10 lam moi kha dung'
    $r = Save-Rows 'KH-C' $null $row
    Assert-True (-not $r.ThanhCong) 'TC10 68 > kha dung 65 phai bi chan'
    Assert-True ("$($r.Loi)".Contains((-join [char[]](107,104,0x1EA3,32,100,0x1EE5,110,103)))) "TC10 thong bao kha dung: $($r.Loi)"
    $row.SoLuongCanLay = 65
    $r = Save-Rows 'KH-C' $null $row
    Assert-True $r.ThanhCong "TC10 65 <= kha dung phai luu duoc: $($r.Loi)"
}

Invoke-Case 'Nhom_am_khong_tu_dieu_chinh' {
    $sp = 9508
    $bin = 'A1-L9508/1-01-00'
    $null = Add-NhomChan -SpId $sp -MaBin $bin -QuyCach $script:QC -SoCuon 5
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId $bin) -QuyCach $script:QC -SoCuon -10
    $null = Add-KeHoachGiu 'KH-AM' $sp 2
    $truoc = Get-SoDongGhi
    $row = @(Find-Chan $sp)
    Assert-Equal $row.Count 1 'Nhom am van hien'
    $row = $row[0]
    Assert-Equal $row.TonThucTe -5 'Nhom am TonThucTe'
    Assert-True $row.CanhBaoTonAm 'Nhom am CanhBaoTonAm'
    Assert-Equal $row.TonKhaDung 0 'Nhom am TonKhaDung'
    Assert-Equal $row.Thieu 2 'Nhom am thieu = dat truoc khi ton am'
    Assert-True (-not $row.CanEdit) 'Nhom am khong tao cam ket moi'
    $list = [Activator]::CreateInstance([Collections.Generic.List`1].MakeGenericType($script:RowT))
    $list.Add($row)
    $null = Invoke-Db 'LamMoiTonChoCacDong' @($list, $null)
    Assert-Equal $row.TonThucTe -5 'Nhom am sau lam moi'
    Assert-True $row.CanhBaoTonAm 'Nhom am sau lam moi van canh bao'
    $ctx = Invoke-Db 'LayKeHoachTheoMaVoiPhienBan' @('KH-AM')
    $kr = @($ctx.Rows | Where-Object { $_.LoaiDong.ToString() -eq 'CuonChan' })[0]
    Assert-Equal $kr.TonThucTe -5 'Nhom am tren ke hoach da luu'
    Assert-True $kr.CanhBaoTonAm 'Nhom am canh bao tren ke hoach da luu'
    Assert-Equal $kr.SoLuongCanLay 2 'Ke hoach cu giu nguyen'
    Assert-Equal (Get-SoDongGhi) $truoc 'Nhom am: doc/lam moi khong ghi dong nao'
    # Sua giam ke hoach tren nhom am van luu duoc; tang bi chan.
    $r = Edit-SoLuong 'KH-AM' 1
    Assert-True $r.ThanhCong "Nhom am sua giam 2->1: $($r.Loi)"
    $r = Edit-SoLuong 'KH-AM' 3
    Assert-True (-not $r.ThanhCong) 'Nhom am sua tang bi chan'
    Assert-LyDo $r $script:LoiHetTon 'Nhom am sua tang bi chan vi het ton kho'
    Assert-Equal (Get-SoLuongKeHoach 'KH-AM') 1 'Nhom am so luong sau cung'
}

Invoke-Case 'Mau_thuan_chuyen_le_chan_cam_ket_moi' {
    $sp = 9509
    $nk = Add-NhomChan -SpId $sp -MaBin 'A1-L9509/1-01-00' -QuyCach $script:QC -SoCuon 49
    $null = Add-LayNguyen $nk 10
    1..5 | ForEach-Object { $null = Add-ChuyenLe $nk -CoLichSu }
    $null = Add-ChuyenLe $nk
    $row = @(Find-Chan $sp)
    Assert-Equal $row.Count 1 'Mau thuan van hien dong'
    $row = $row[0]
    Assert-True $row.CoMauThuan 'Mau thuan CoMauThuan'
    Assert-Equal $row.TonKhaDung 0 'Mau thuan kha dung 0'
    Assert-True (-not [string]::IsNullOrWhiteSpace($row.CanhBaoTon)) 'Mau thuan co canh bao'
    Assert-True (-not $row.CanEdit) 'Mau thuan khong tao cam ket moi'
    $row.SoLuongCanLay = 1
    $r = Save-Rows 'KH-MT' $null $row
    Assert-True (-not $r.ThanhCong) 'Mau thuan: luu cam ket moi bi chan'
    Assert-LyDo $r $script:LoiMauThuan 'Mau thuan: bi chan vi ton dang mau thuan chuyen le'
}

Invoke-Case 'Pool_co_nhom_mau_thuan_thieu_bang_dat_truoc_khop_B5' {
    # Spec 6.2: pool co nhom mau thuan khong cong bo so ton, kha dung 0 -> toan bo dat truoc la thieu.
    # Nhom A (Lot A9510) sach 10 cuon; nhom B (Lot B9510) mau thuan (1 reel lien ket khong co lich su CUON_CHAN); giu 4.
    $sp = 9510
    $null = Add-NhomChan -SpId $sp -MaBin 'A1-A9510/1-01-00' -QuyCach $script:QC -SoCuon 10
    $nkB = Add-NhomChan -SpId $sp -MaBin 'A1-B9510/1-01-00' -QuyCach $script:QC -SoCuon 5
    $null = Add-ChuyenLe $nkB
    $null = Add-KeHoachGiu 'KH-MT4' $sp 4
    $row = @(Find-Chan $sp)
    Assert-Equal $row.Count 1 'Pool mau thuan: mot dong cuon chan'
    $row = $row[0]
    Assert-True $row.CoMauThuan 'Pool mau thuan: CoMauThuan'
    Assert-Equal $row.DatTruoc 4 'Pool mau thuan: DatTruoc'
    Assert-Equal $row.TonKhaDung 0 'Pool mau thuan: kha dung 0'
    Assert-Equal $row.Thieu 4 'Pool mau thuan: thieu = toan bo dat truoc'
    # B5 cung pool: dong Excel gop quy cach -> dat truoc 4 x QC, kha dung -4 x QC (thieu 4 cuon).
    Invoke-EESql 'ALTER TABLE DanhSachMaSP ADD COLUMN Ten_KhongDau TEXT;'
    $b5 = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.TonKho.BC_TonKho_DB', $true)
    $m = $b5.GetMethod('LayTonKhoExcelTheoLoc', [Reflection.BindingFlags]'Static,NonPublic')
    try { $rows = @($m.Invoke($null, @($true, $false))) } catch { if ($_.Exception.InnerException) { throw $_.Exception.InnerException }; throw }
    $cuon = 'Cu' + [char]0x1ED9 + 'n'
    $excel = @($rows | ForEach-Object { $_ } | Where-Object { $_.DanhSachMaSPId -eq $sp -and $_.Loai -ceq $cuon -and $_.ChieuDaiMoiCuon -eq $script:QC })
    Assert-Equal $excel.Count 1 'B5 mot dong Excel cho pool'
    Assert-Equal $excel[0].ChieuDaiTonDatTruoc (4 * $script:QC) 'B5 dat truoc 4 cuon'
    Assert-Equal $excel[0].ChieuDaiTonKhaDung (-4 * $script:QC) 'B5 kha dung -4 cuon'
    Assert-Equal ((-$excel[0].ChieuDaiTonKhaDung) / $script:QC) $row.Thieu 'B2 thieu == B5 so cuon thieu'
}

Write-Output 'PASS KiemKe.B2'
