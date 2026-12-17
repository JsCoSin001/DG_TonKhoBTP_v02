# Kiem thu B1 (spec kiem ke 2026-12-17 muc 6.3, TC5-TC6, Review Focus 3 va 6): ghi dung loai phieu va chan sua/xoa
# phieu nhap kho o tang ghi. Nhom = san pham + khoa Lot + quy cach. Moi ca dung fixture tam rieng.
# -Only <ten ca> chi chay mot ca (de xem tung ca do/xanh).
param([string]$TestAssemblyPath, [string]$Only)
$ErrorActionPreference = 'Stop'
$script:Only = $Only
. (Join-Path $PSScriptRoot 'KiemKe.TestSupport.ps1') -TestAssemblyPath $TestAssemblyPath

$script:NK = [DG_TonKhoBTP_v02.Database.ChatLuong.NhapKho_DB]
$script:CumDieuChinh = 'phiếu điều chỉnh'
$script:Sp = 9101

function Assert-Equal($Actual, $Expected, [string]$Message) {
    if ("$Actual" -cne "$Expected") { throw "ASSERT: $Message expected [$Expected], got [$Actual]" }
}

function Get-Innermost($Err) {
    $e = if ($Err -is [Management.Automation.ErrorRecord]) { $Err.Exception } else { $Err }
    while ($e.InnerException) { $e = $e.InnerException }
    return $e
}

# Thao tac phai nem InvalidOperationException co cum tu "phieu dieu chinh".
function Assert-ChanDieuChinh([scriptblock]$Op, [string]$Message) {
    try { $null = & $Op }
    catch {
        $e = Get-Innermost $_
        if ($e -isnot [InvalidOperationException]) { throw "ASSERT: $Message - sai loai loi $($e.GetType().FullName): $($e.Message)" }
        if (-not $e.Message.Contains($script:CumDieuChinh)) { throw "ASSERT: $Message - thong bao khong huong dan phieu dieu chinh: $($e.Message)" }
        return
    }
    throw "ASSERT: $Message - thao tac khong bi chan"
}

function Get-SoDong {
    return "{0}/{1}/{2}" -f (Invoke-KKScalar 'SELECT COUNT(*) FROM TTNhapKhoTP'), (Invoke-KKScalar 'SELECT COUNT(*) FROM TTCuonDay'),
        (Invoke-KKScalar 'SELECT COALESCE(SUM(SoCuon),0) || '':'' || COALESCE(SUM(ChieuDai_1cuon),0) || '':'' || group_concat(COALESCE(GhiChu,''''),''|'') FROM TTCuonDay')
}

function New-Cuon([int]$SoCuon, [int]$ChieuDai) {
    New-Object DG_TonKhoBTP_v02.Models.ThongTinCuonDay -Property @{ SoCuon = $SoCuon; TongChieuDai = $ChieuDai; SoDau = $null; soCuoi = $null; TTLo_ID = $null; Ghichu = '' }
}

function New-B1GuardFixture {
    $path = New-KiemKeFixture
    # Cot/bang ma B1 (NhapKho, CapNhatNhapKho, XoaMotDong, TaoTonDau) va DB_SanXuat can, khong co trong base-schema.
    Invoke-EESql @'
ALTER TABLE DanhSachMaSP ADD COLUMN Ten_KhongDau TEXT;
ALTER TABLE TTThanhPham ADD COLUMN ChieuDaiSau REAL DEFAULT 0;
ALTER TABLE TTThanhPham ADD COLUMN ChieuDaiTruoc REAL;
ALTER TABLE TTThanhPham ADD COLUMN KhoiLuongSau REAL;
ALTER TABLE TTThanhPham ADD COLUMN KhoiLuongTruoc REAL;
ALTER TABLE TTThanhPham ADD COLUMN DateInsert TEXT;
ALTER TABLE TTThanhPham ADD COLUMN GhiChu TEXT;
ALTER TABLE TTThanhPham ADD COLUMN CongDoan TEXT;
ALTER TABLE TTThanhPham ADD COLUMN QC TEXT;
ALTER TABLE TTNhapKhoTP ADD COLUMN SoBB INTEGER;
ALTER TABLE TTCuonDay ADD COLUMN GhiChu TEXT;
CREATE TABLE TTLo(id INTEGER PRIMARY KEY, KichThuoc TEXT NOT NULL, Active INTEGER NOT NULL);
ALTER TABLE TTCuonDay ADD COLUMN TTLo_ID INTEGER REFERENCES TTLo(id);
ALTER TABLE TTCuonDay ADD COLUMN TTCuonDay_CD_ID INTEGER;
ALTER TABLE TTCuonDay ADD COLUMN LoaiDon TEXT;
ALTER TABLE TTCuonDay ADD COLUMN KhachHang TEXT;
ALTER TABLE TTCuonDay ADD COLUMN TenDuAn TEXT;
CREATE TABLE CaiDatCDBoc(id INTEGER PRIMARY KEY, TTThanhPham_ID INTEGER);
CREATE TABLE CD_BocVo(id INTEGER PRIMARY KEY, CaiDatCDBoc_ID INTEGER);
CREATE TABLE TTCuonDay_CD(id INTEGER PRIMARY KEY, CongDoan_ID INTEGER, SoCuon INTEGER, TongChieuDai INTEGER, SoDau INTEGER, SoCuoi INTEGER, GhiChu TEXT, TTLo_ID INTEGER);
'@
    return $path
}

# Lot L1 (quy cach 100): P1 7, P2 20, P3 20, P4 2; L1 quy cach 200: P6 3; Lot L2: Q 3 (deu nhap truoc K);
# K = KIEM_KE -4 tren L1/100; P5 = 5 cuon L1/100 nhap sau K (tao bang TaoTonDau de sua duoc so cuon).
function New-KichBan {
    $s = @{}
    $s.P1 = Add-NhomChan -SpId $script:Sp -MaBin 'KK-L1/0-01-00' -QuyCach 100 -SoCuon 7
    $s.P2 = Add-NhomChan -SpId $script:Sp -MaBin 'KK-L1/0-01-00' -QuyCach 100 -SoCuon 20
    $s.P3 = Add-NhomChan -SpId $script:Sp -MaBin 'KK-L1/0-01-00' -QuyCach 100 -SoCuon 20
    $s.P4 = Add-NhomChan -SpId $script:Sp -MaBin 'KK-L1/0-01-00' -QuyCach 100 -SoCuon 2
    $s.P6 = Add-NhomChan -SpId $script:Sp -MaBin 'KK-L1/0-02-00' -QuyCach 200 -SoCuon 3
    $s.Q = Add-NhomChan -SpId $script:Sp -MaBin 'KK-L2/0-01-00' -QuyCach 100 -SoCuon 3
    # L3/100 (4 cuon) va R = ton dau L1/200 (3 cuon), deu nhap truoc K: dung cho ca chuyen vao nhom da kiem.
    $s.P7 = Add-NhomChan -SpId $script:Sp -MaBin 'KK-L3/0-01-00' -QuyCach 100 -SoCuon 4
    $s.R = [long]$script:NK::TaoTonDau('TD-L1/0-02-07', [long]$script:Sp, (New-Cuon 3 200), 'qa')
    $s.TpL1 = [long](Get-KKTpId 'KK-L1/0-01-00')
    $s.TpL2 = [long](Get-KKTpId 'KK-L2/0-01-00')
    $s.TpL3 = [long](Get-KKTpId 'KK-L3/0-01-00')
    $s.K = Add-PhieuKiemKe -TtThanhPhamId $s.TpL1 -QuyCach 100 -SoCuon -4
    $s.P5 = [long]$script:NK::TaoTonDau('TD-L1/0-01-05', [long]$script:Sp, (New-Cuon 5 100), 'qa')
    if ($s.P5 -le $s.K) { throw "ASSERT: P5 phai co id lon hon K" }
    return $s
}

function Get-TonNhom([string]$Lot, [long]$QuyCach) {
    $tk = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.TonKho.TonKhoCoDau', $true)
    $m = $tk.GetMethod('DocNhomTonChan', [Reflection.BindingFlags]'Static,NonPublic')
    $conn = [DG_TonKhoBTP_v02.Database.DB_Base]::OpenConnection()
    try {
        $list = $m.Invoke($null, @($conn, $null, [Nullable[long]][long]$script:Sp))
        foreach ($n in $list) { if ($n.Lot -ceq $Lot -and $n.ChieuDai -eq $QuyCach) { return $n.Ton } }
        return $null
    } finally { $conn.Dispose() }
}

function New-ModelGhiChu([string]$GhiChu) { New-Object DG_TonKhoBTP_v02.Models.NhapKho_Model -Property @{ GhiChu = $GhiChu } }

function Invoke-SuaGhiChu([long]$Phieu, [string]$GhiChu) {
    $ds = $script:NK::LayThongTinCuonDay($Phieu)
    $script:NK::CapNhatNhapKho($Phieu, 0, 0, (New-ModelGhiChu $GhiChu), $ds, $false)
}
function Invoke-SuaSoCuon([long]$Phieu, [int]$SoCuon) {
    $ds = $script:NK::LayThongTinCuonDay($Phieu)
    $ds[0].SoCuon = $SoCuon
    $script:NK::CapNhatNhapKho($Phieu, 0, 0, (New-ModelGhiChu ''), $ds, $true)
}
function Invoke-SuaChieuDai([long]$Phieu, [int]$ChieuDai) {
    $ds = $script:NK::LayThongTinCuonDay($Phieu)
    $ds[0].TongChieuDai = $ChieuDai
    $script:NK::CapNhatNhapKho($Phieu, 0, 0, (New-ModelGhiChu ''), $ds, $true)
}

function Invoke-Case([string]$Name, [scriptblock]$Body) {
    if ($script:Only -and $Name -cne $script:Only) { return }
    $path = New-B1GuardFixture
    try { & $Body } finally { Close-KiemKeFixture $path }
    Write-Output "PASS $Name"
}

Invoke-Case 'TC5_sua_xoa_phieu_KIEM_KE_bi_chan' {
    $s = New-KichBan
    $truoc = Get-SoDong
    Assert-ChanDieuChinh { Invoke-SuaGhiChu $s.K 'sua phieu kiem ke' } 'CapNhatNhapKho(K) phai bi chan'
    Assert-ChanDieuChinh { $script:NK::XoaMotDong($s.K) } 'XoaMotDong(K) phai bi chan'
    Assert-ChanDieuChinh { $script:NK::XoaMotDong($s.K, $s.TpL1) } 'XoaMotDong(K, tp) phai bi chan'
    Assert-Equal (Get-SoDong) $truoc 'So dong/gia tri TTNhapKhoTP, TTCuonDay khong doi'
    Assert-Equal (Invoke-KKScalar 'SELECT GhiChu FROM TTNhapKhoTP WHERE id=@id' @{ '@id' = $s.K }) 'Dieu chinh kiem ke' 'Ghi chu K khong doi'
}

Invoke-Case 'TC6_phieu_truoc_kiem_ke_khoa_moi_sua_xoa' {
    $s = New-KichBan
    $truoc = Get-SoDong
    Assert-ChanDieuChinh { $script:NK::XoaMotDong($s.P4) } 'XoaMotDong(P4 "2 cuon") phai bi chan'
    foreach ($p in @($s.P1, $s.P2, $s.P3, $s.P4)) {
        Assert-ChanDieuChinh { Invoke-SuaGhiChu $p 'chi sua ghi chu' } "Sua chi ghi chu phieu $p phai bi chan"
        Assert-ChanDieuChinh { Invoke-SuaSoCuon $p 1 } "Sua so cuon phieu $p phai bi chan"
        Assert-ChanDieuChinh { Invoke-SuaChieuDai $p 150 } "Sua chieu dai phieu $p phai bi chan"
        Assert-ChanDieuChinh { $script:NK::XoaMotDong($p) } "Xoa phieu $p phai bi chan"
    }
    Assert-Equal (Get-SoDong) $truoc 'So dong/gia tri TTNhapKhoTP, TTCuonDay khong doi'
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTNhapKhoTP WHERE GhiChu<>'''' AND id IN (@a,@b,@c,@d)' @{ '@a' = $s.P1; '@b' = $s.P2; '@c' = $s.P3; '@d' = $s.P4 }) 0 'Ghi chu header khong doi'
    Assert-Equal (Get-TonNhom 'L1' 100) 50 'Ton nhom L1/100 = 49 - 4 + 5'
}

Invoke-Case 'TC6_nhom_khac_van_xoa_duoc' {
    $s = New-KichBan
    # Cung SP, khac Lot (L2), id nho hon K: van sua va xoa duoc.
    Invoke-SuaGhiChu $s.Q 'nhom L2'
    $script:NK::XoaMotDong($s.Q)
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTNhapKhoTP WHERE id=@id' @{ '@id' = $s.Q }) 0 'Phieu L2 da bi xoa'
    # Cung Lot L1 nhung khac quy cach (200): khong cung nhom voi K.
    Invoke-SuaGhiChu $s.P6 'L1 quy cach 200'
    $script:NK::XoaMotDong($s.P6)
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTNhapKhoTP WHERE id=@id' @{ '@id' = $s.P6 }) 0 'Phieu L1/200 da bi xoa'
    Assert-Equal (Get-TonNhom 'L1' 100) 50 'Ton nhom L1/100 khong doi'
}

Invoke-Case 'TC6_phieu_sau_kiem_ke_van_sua_xoa_duoc' {
    $s = New-KichBan
    Assert-Equal (Get-TonNhom 'L1' 100) 50 'Ton L1 truoc khi sua P5'
    Invoke-SuaGhiChu $s.P5 'sua sau kiem ke'
    Assert-Equal (Invoke-KKScalar 'SELECT GhiChu FROM TTNhapKhoTP WHERE id=@id' @{ '@id' = $s.P5 }) 'sua sau kiem ke' 'Ghi chu P5 da sua'
    Invoke-SuaSoCuon $s.P5 6
    Assert-Equal (Invoke-KKScalar 'SELECT SoCuon FROM TTCuonDay WHERE ThongTinNhapKho_ID=@id' @{ '@id' = $s.P5 }) 6 'So cuon P5 da sua'
    Assert-Equal (Get-TonNhom 'L1' 100) 51 'Ton L1 sau khi sua P5'
    $script:NK::XoaMotDong($s.P5)
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTNhapKhoTP WHERE id=@id' @{ '@id' = $s.P5 }) 0 'P5 da bi xoa'
    Assert-Equal (Get-TonNhom 'L1' 100) 45 'Ton L1 = 45 - 0 (phan da kiem khong doi)'
}

Invoke-Case 'Phieu_sau_van_bi_chan_neu_co_lich_su_phia_sau' {
    $s = New-KichBan
    $null = Add-LayNguyen $s.P5 1
    $bat = $null
    try { $script:NK::XoaMotDong($s.P5) } catch { $bat = Get-Innermost $_ }
    if ($null -eq $bat) { throw 'ASSERT: xoa P5 da co lich su lay nguyen phai bi chan' }
    if ($bat -isnot [InvalidOperationException] -or -not $bat.Message.Contains('phía sau') -or $bat.Message.Contains($script:CumDieuChinh)) {
        throw "ASSERT: phai bi chan boi CoLichSuDownstream cu, nhan: $($bat.Message)"
    }
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTNhapKhoTP WHERE id=@id' @{ '@id' = $s.P5 }) 1 'P5 con nguyen'
}

function New-CoreThanhPham([long]$SpId, [string]$MaBin, [string]$GhiChu) {
    $cdType = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Models.CongDoan', $true)
    $cd = [Runtime.Serialization.FormatterServices]::GetUninitializedObject($cdType)
    $cd.Id = 5
    $tp = New-Object DG_TonKhoBTP_v02.Core.TTThanhPham
    $tp.DanhSachSP_ID = [int]$SpId; $tp.MaBin = $MaBin; $tp.CongDoan = $cd; $tp.GhiChu = $GhiChu; $tp.QC = 'QC'
    return $tp
}

# Goi ham rieng DB_SanXuat.UpdateTTThanhPham (chua cau UPDATE ... DanhSachSP_ID, MaBin) trong mot giao dich.
function Invoke-SanXuatUpdate([long]$TpId, [long]$SpId, [string]$MaBin, [string]$GhiChu = 'ghi chu') {
    $m = [DG_TonKhoBTP_v02.Database.DB_SanXuat].GetMethod('UpdateTTThanhPham', [Reflection.BindingFlags]'Static,NonPublic')
    if (-not $m) { throw 'ASSERT: thieu ham DB_SanXuat.UpdateTTThanhPham' }
    $conn = [DG_TonKhoBTP_v02.Database.DB_Base]::OpenConnection()
    try {
        $tx = $conn.BeginTransaction()
        try {
            $nvl = New-Object 'System.Collections.Generic.List[DG_TonKhoBTP_v02.Core.TTNVL]'
            $tp = (New-CoreThanhPham $SpId $MaBin $GhiChu).psobject.BaseObject
            $null = $m.Invoke($null, [object[]]@($conn, $tx, $tp, [long]$TpId, $nvl.psobject.BaseObject))
            $tx.Commit()
        } catch { $tx.Rollback(); throw } finally { $tx.Dispose() }
    } finally { $conn.Dispose() }
}

Invoke-Case 'Doi_MaBin_san_pham_qua_DB_SanXuat_bi_chan' {
    $s = New-KichBan
    $null = Invoke-KKScalar 'INSERT OR IGNORE INTO DanhSachMaSP(id,Ten,Ma) VALUES(9102,''SP khac'',''KK-SP-9102'')'
    Assert-ChanDieuChinh { Invoke-SanXuatUpdate $s.TpL1 $script:Sp 'KK-L9/0-01-00' } 'Doi MaBin TTThanhPham cua P1 phai bi chan'
    Assert-ChanDieuChinh { Invoke-SanXuatUpdate $s.TpL1 9102 'KK-L1/0-01-00' } 'Doi san pham TTThanhPham cua P1 phai bi chan'
    Assert-Equal (Invoke-KKScalar 'SELECT DanhSachSP_ID || ''|'' || MaBin FROM TTThanhPham WHERE id=@id' @{ '@id' = $s.TpL1 }) "$($script:Sp)|KK-L1/0-01-00" 'TTThanhPham L1 khong doi'
    # Khong doi san pham/MaBin (chi ghi chu) thi khong chan.
    Invoke-SanXuatUpdate $s.TpL1 $script:Sp 'KK-L1/0-01-00' 'chi doi ghi chu'
    Assert-Equal (Invoke-KKScalar 'SELECT GhiChu FROM TTThanhPham WHERE id=@id' @{ '@id' = $s.TpL1 }) 'chi doi ghi chu' 'Ghi chu TTThanhPham da doi'
    # TTThanhPham chua nhap kho: van doi duoc.
    $tpMoi = Get-KKNextId 'TTThanhPham'
    $null = Invoke-KKScalar 'INSERT INTO TTThanhPham(id,DanhSachSP_ID,MaBin,NhapKho,Temp,Active) VALUES(@id,@sp,''KK-MOI/0-01-00'',0,0,1)' @{ '@id' = $tpMoi; '@sp' = $script:Sp }
    Invoke-SanXuatUpdate $tpMoi 9102 'KK-MOI2/0-01-00'
    Assert-Equal (Invoke-KKScalar 'SELECT DanhSachSP_ID || ''|'' || MaBin FROM TTThanhPham WHERE id=@id' @{ '@id' = $tpMoi }) '9102|KK-MOI2/0-01-00' 'TTThanhPham chua nhap kho da doi'
    # Duong kiem ke cu DB_KiemKe.UpsertTTThanhPhamByMaBin (doi san pham theo MaBin) cung bi chan.
    $kk = New-Object DG_TonKhoBTP_v02.Models.KiemKe -Property @{ MaBin = 'KK-L1/0-01-00'; DanhSachSP_ID = [long]9102; ChieuDai = [decimal]1; KhoiLuong = [decimal]1; GhiChu = 'kk cu' }
    $dsKk = New-Object 'System.Collections.Generic.List[DG_TonKhoBTP_v02.Models.KiemKe]'
    $dsKk.Add($kk)
    Assert-ChanDieuChinh { [DG_TonKhoBTP_v02.Database.DB_KiemKe]::UpsertTTThanhPhamByMaBin($dsKk) } 'DB_KiemKe doi san pham cua L1 phai bi chan'
    Assert-Equal (Invoke-KKScalar 'SELECT DanhSachSP_ID FROM TTThanhPham WHERE id=@id' @{ '@id' = $s.TpL1 }) $script:Sp 'San pham L1 khong doi'
}

Invoke-Case 'Doi_quy_cach_vao_nhom_da_kiem_ke_bi_chan' {
    $s = New-KichBan
    $truoc = Get-SoDong
    # P6 (L1/200, id < K) doi chieu dai sang 100 se roi vao nhom L1/100 truoc K.
    Assert-ChanDieuChinh { Invoke-SuaChieuDai $s.P6 100 } 'Doi quy cach P6 sang 100 phai bi chan'
    # R (ton dau L1/200, id < K, sua chieu dai hop le) cung bi chan khi sang 100.
    Assert-ChanDieuChinh { Invoke-SuaChieuDai $s.R 100 } 'Doi quy cach R sang 100 phai bi chan'
    Assert-Equal (Get-SoDong) $truoc 'Du lieu khong doi'
    Assert-Equal (Get-TonNhom 'L1' 100) 50 'Ton L1/100 khong doi'
    # Nhom dich chua co phieu KIEM_KE (L1/300): van doi duoc.
    Invoke-SuaChieuDai $s.R 300
    Assert-Equal (Invoke-KKScalar 'SELECT ChieuDai_1cuon FROM TTCuonDay WHERE ThongTinNhapKho_ID=@id' @{ '@id' = $s.R }) 300 'R da doi sang 300'
    # Phieu moi hon K (ton dau L1/200 nhap sau K) doi sang 100: van duoc.
    $moi = [long]$script:NK::TaoTonDau('TD-L1/0-02-08', [long]$script:Sp, (New-Cuon 2 200), 'qa')
    Invoke-SuaChieuDai $moi 100
    Assert-Equal (Get-TonNhom 'L1' 100) 52 'Ton L1/100 = 50 + 2 cuon cua phieu moi hon K'
}

Invoke-Case 'Doi_MaBin_vao_nhom_da_kiem_ke_bi_chan' {
    $s = New-KichBan
    $truoc = Get-SoDong
    # L3 (id < K) doi MaBin sang Lot L1 se dua 4 cuon vao L1/100 truoc K.
    Assert-ChanDieuChinh { Invoke-SanXuatUpdate $s.TpL3 $script:Sp 'KK-L1/0-03-00' } 'Doi MaBin L3 sang Lot L1 phai bi chan'
    Assert-Equal (Invoke-KKScalar 'SELECT MaBin FROM TTThanhPham WHERE id=@id' @{ '@id' = $s.TpL3 }) 'KK-L3/0-01-00' 'MaBin L3 khong doi'
    Assert-Equal (Get-SoDong) $truoc 'Du lieu khong doi'
    Assert-Equal (Get-TonNhom 'L1' 100) 50 'Ton L1/100 khong doi'
    # Nhom dich chua co phieu KIEM_KE (L4): van doi duoc.
    Invoke-SanXuatUpdate $s.TpL3 $script:Sp 'KK-L4/0-01-00'
    Assert-Equal (Invoke-KKScalar 'SELECT MaBin FROM TTThanhPham WHERE id=@id' @{ '@id' = $s.TpL3 }) 'KK-L4/0-01-00' 'L3 da doi sang L4'
    # Thanh pham co phieu moi hon K doi MaBin sang Lot L1: van duoc.
    $null = Add-NhomChan -SpId $script:Sp -MaBin 'KK-L5/0-01-00' -QuyCach 100 -SoCuon 3
    $tpL5 = [long](Get-KKTpId 'KK-L5/0-01-00')
    Invoke-SanXuatUpdate $tpL5 $script:Sp 'KK-L1/0-05-00'
    Assert-Equal (Get-TonNhom 'L1' 100) 53 'Ton L1/100 = 50 + 3 cuon moi hon K'
}

Invoke-Case 'Ghi_dung_loai_phieu' {
    $null = Invoke-KKScalar 'INSERT OR IGNORE INTO DanhSachMaSP(id,Ten,Ma) VALUES(@id,''SP loai'',''KK-SP-LOAI'')' @{ '@id' = $script:Sp }
    $tonDau = [long]$script:NK::TaoTonDau('TD-LOAI/0-01-00', [long]$script:Sp, (New-Cuon 2 100), 'qa')
    Assert-Equal (Invoke-KKScalar 'SELECT LoaiNhapKho FROM TTNhapKhoTP WHERE id=@id' @{ '@id' = $tonDau }) 'TON_DAU' 'TaoTonDau ghi TON_DAU'

    $tp = Get-KKNextId 'TTThanhPham'
    $null = Invoke-KKScalar 'INSERT INTO TTThanhPham(id,DanhSachSP_ID,MaBin,NhapKho,Temp,Active,ChieuDaiSau) VALUES(@id,@sp,''SX-LOAI/0-01-00'',0,0,1,1000)' @{ '@id' = $tp; '@sp' = $script:Sp }
    $null = Invoke-KKScalar 'INSERT INTO CaiDatCDBoc(id,TTThanhPham_ID) VALUES(9500,@tp)' @{ '@tp' = $tp }
    $null = Invoke-KKScalar 'INSERT INTO CD_BocVo(id,CaiDatCDBoc_ID) VALUES(9600,9500)'
    $null = Invoke-KKScalar 'INSERT INTO TTCuonDay_CD(id,CongDoan_ID,SoCuon,TongChieuDai) VALUES(9700,9600,5,100)'
    $model = New-Object DG_TonKhoBTP_v02.Models.NhapKho_Model -Property @{ TTThanhPham_ID = $tp; SoMet = [double]1000; Ngay = '2026-12-17'; TenSP = 'SP loai'; NguoiLam = 'qa'; GhiChu = '' }
    $cuon = New-Cuon 2 100
    $cuon.TTCuonDay_CD_ID = [long]9700
    $ds = New-Object 'System.Collections.Generic.List[DG_TonKhoBTP_v02.Models.ThongTinCuonDay]'
    $ds.Add($cuon)
    $sx = [long]$script:NK::NhapKho($model, $ds)
    Assert-Equal (Invoke-KKScalar 'SELECT LoaiNhapKho FROM TTNhapKhoTP WHERE id=@id' @{ '@id' = $sx }) 'SAN_XUAT' 'NhapKho ghi SAN_XUAT'
}

Write-Output 'PASS KiemKe.B1Guard'
