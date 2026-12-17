# Kiem thu B1 (spec kiem ke 2026-12-17 muc 6.3 muc 2, 4, 5 va TC7): hien thi loai phieu, ton dau / tem bo qua phieu
# KIEM_KE, phieu KIEM_KE khong dong vao nguon san xuat, va kiem tra ton co dau sau khi sua/xoa. Moi ca dung fixture tam rieng.
# -Only <ten ca> chi chay mot ca.
param([string]$TestAssemblyPath, [string]$Only)
$ErrorActionPreference = 'Stop'
$script:Only = $Only
. (Join-Path $PSScriptRoot 'KiemKe.TestSupport.ps1') -TestAssemblyPath $TestAssemblyPath

$script:NK = [DG_TonKhoBTP_v02.Database.ChatLuong.NhapKho_DB]
$script:Sp = 9201
# Chuoi tieng Viet viet bang escape de file test giu ASCII.
function U([string]$s) { [regex]::Unescape($s) }
$script:LpKiemKe = U 'Kiểm kê'
$script:LpSanXuat = U 'Sản xuất'
$script:LpTonDau = U 'Tồn đầu'
$script:CumDieuChinh = U 'phiếu điều chỉnh'

function Assert-Equal($Actual, $Expected, [string]$Message) {
    if ("$Actual" -cne "$Expected") { throw "ASSERT: $Message expected [$Expected], got [$Actual]" }
}
function Assert-True($Cond, [string]$Message) { if (-not $Cond) { throw "ASSERT: $Message" } }

function Get-Innermost($Err) {
    $e = if ($Err -is [Management.Automation.ErrorRecord]) { $Err.Exception } else { $Err }
    while ($e.InnerException) { $e = $e.InnerException }
    return $e
}

# Thao tac phai nem InvalidOperationException; -Chua: thong bao phai chua cum tu do. Tra ve thong bao.
function Assert-BiChan([scriptblock]$Op, [string]$Message, [string]$Chua) {
    try { $null = & $Op }
    catch {
        $e = Get-Innermost $_
        if ($e -isnot [InvalidOperationException]) { throw "ASSERT: $Message - sai loai loi $($e.GetType().FullName): $($e.Message)" }
        if ($Chua -and -not $e.Message.Contains($Chua)) { throw "ASSERT: $Message - thong bao khong chua [$Chua]: $($e.Message)" }
        return $e.Message
    }
    throw "ASSERT: $Message - thao tac khong bi chan"
}

function New-Cuon([int]$SoCuon, [int]$ChieuDai) {
    New-Object DG_TonKhoBTP_v02.Models.ThongTinCuonDay -Property @{ SoCuon = $SoCuon; TongChieuDai = $ChieuDai; SoDau = $null; soCuoi = $null; TTLo_ID = $null; Ghichu = '' }
}

function New-B1ViewFixture {
    $path = New-KiemKeFixture
    Add-KiemKeB1Schema
    # Them cho cac truy van tim kiem (TTBoSung, TTLo.KhoiLuong) va nguon san xuat theo ca (TimKiemNhapKhoTheoNgay).
    Invoke-EESql @'
ALTER TABLE TTLo ADD COLUMN KhoiLuong REAL;
ALTER TABLE TTLo ADD COLUMN KhoiLuongCaNanPhu REAL;
CREATE TABLE TTBoSung(id INTEGER PRIMARY KEY, DanhSachMaSP_ID INTEGER, TenChiTiet TEXT, TieuChuan TEXT, T REAL);
CREATE TABLE ThongTinCaLamViec(id INTEGER PRIMARY KEY, TTThanhPham_id INTEGER, NgayKetThuc TEXT, GioKetThuc TEXT, Ca TEXT, May TEXT, DanhSachMay_ID INTEGER);
CREATE TABLE DanhSachMay(id INTEGER PRIMARY KEY, TenMay TEXT, DanhSachCongDoan_MaCongDoan INTEGER);
CREATE TABLE CD_GhepLoiQB(id INTEGER PRIMARY KEY, TTThanhPham_ID INTEGER);
'@
    $null = Invoke-KKScalar 'INSERT OR IGNORE INTO DanhSachMaSP(id,Ten,Ma,KieuSP) VALUES(@id,''SP B1 view'',''KK-SP-B1V'',''TP'')' @{ '@id' = $script:Sp }
    return $path
}

function Invoke-Case([string]$Name, [scriptblock]$Body) {
    if ($script:Only -and $Name -cne $script:Only) { return }
    $path = New-B1ViewFixture
    try { & $Body } finally { Close-KiemKeFixture $path }
    Write-Output "PASS $Name"
}

function Get-Cot($Dt) { return (@($Dt.Columns | ForEach-Object { $_.ColumnName }) -join ',') }
function Find-Dong($Dt, [long]$Id) { foreach ($r in $Dt.Rows) { if ([long]$r['id_NhapKho'] -eq $Id) { return $r } }; return $null }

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
function Invoke-SuaSoCuon([long]$Phieu, [int]$SoCuon) {
    $ds = $script:NK::LayThongTinCuonDay($Phieu)
    $ds[0].SoCuon = $SoCuon
    $script:NK::CapNhatNhapKho($Phieu, 0, 0, (New-ModelGhiChu ''), $ds, $true)
}
function Get-SoCuon([long]$Phieu) { return Invoke-KKScalar 'SELECT SUM(SoCuon) FROM TTCuonDay WHERE ThongTinNhapKho_ID=@id' @{ '@id' = $Phieu } }

# Kiem tra mot dong loai phieu cua bang ket qua.
function Assert-LoaiPhieu($Row, [string]$Loai, [string]$Nhan, [string]$Msg) {
    if ($null -eq $Row) { throw "ASSERT: $Msg - khong tim thay dong" }
    Assert-Equal $Row['loaiNhapKho'] $Loai "$Msg loaiNhapKho"
    Assert-Equal $Row['loaiPhieu'] $Nhan "$Msg loaiPhieu"
}

Invoke-Case 'Header_co_cot_loai_phieu' {
    $p1 = Add-NhomChan -SpId $script:Sp -MaBin 'KK-V1/0-01-00' -QuyCach 200 -SoCuon 7 -Ngay '2026-12-15'
    $tpV1 = [long](Get-KKTpId 'KK-V1/0-01-00')
    $k = Add-PhieuKiemKe -TtThanhPhamId $tpV1 -QuyCach 200 -SoCuon -4 -Ngay '2026-12-15'
    $td = [long]$script:NK::TaoTonDau('TD-V2/0-01-00', [long]$script:Sp, (New-Cuon 2 100), 'qa')
    $dotK = Invoke-KKScalar 'SELECT KiemKeKho_ID FROM TTNhapKhoTP WHERE id=@id' @{ '@id' = $k }
    $ctK = Invoke-KKScalar 'SELECT KiemKeKhoChiTiet_ID FROM TTNhapKhoTP WHERE id=@id' @{ '@id' = $k }

    # 1. TimKiemNhapKhoTheoMaBin
    $dt = $script:NK::TimKiemNhapKhoTheoMaBin('KK-V1/0-01-00')
    Assert-Equal $dt.Rows.Count 2 'TheoMaBin: 2 phieu'
    $rk = Find-Dong $dt $k
    Assert-LoaiPhieu $rk 'KIEM_KE' $script:LpKiemKe 'TheoMaBin phieu K'
    Assert-Equal ([double]$rk['soMet']) -800 'TheoMaBin soMet K giu dau (-4 x 200)'
    Assert-Equal $rk['kiemKeKho_ID'] $dotK 'TheoMaBin kiemKeKho_ID K'
    Assert-Equal $rk['kiemKeKhoChiTiet_ID'] $ctK 'TheoMaBin kiemKeKhoChiTiet_ID K'
    $rp = Find-Dong $dt $p1
    Assert-LoaiPhieu $rp 'SAN_XUAT' $script:LpSanXuat 'TheoMaBin phieu P1'
    Assert-True ($rp['kiemKeKho_ID'] -is [DBNull]) 'TheoMaBin P1 khong co lien ket dot kiem ke'
    $dtTd = $script:NK::TimKiemNhapKhoTheoMaBin('TD-V2/0-01-00')
    Assert-LoaiPhieu (Find-Dong $dtTd $td) 'TON_DAU' $script:LpTonDau 'TheoMaBin phieu ton dau'

    # 2. Bang rong cung tap cot (va cung thu tu) voi bang co du lieu
    $rong = $script:NK.GetMethod('TaoBangKetQuaNhapKhoRong', [Reflection.BindingFlags]'Static,NonPublic').Invoke($null, @())
    Assert-Equal (Get-Cot $rong) (Get-Cot $dt) 'TaoBangKetQuaNhapKhoRong cung tap cot voi TimKiemNhapKhoHeader'
    Assert-Equal (Get-Cot ($script:NK::TimKiemNhapKhoTheoMaBin('  '))) (Get-Cot $dt) 'Ma Bin rong tra bang rong cung tap cot'

    # 3. TimKiemNhapKhoTheoNgay(DateTime)
    $theoNgay = $script:NK.GetMethod('TimKiemNhapKhoTheoNgay', [Type[]]@([DateTime])).Invoke($null, @([DateTime]'2026-12-15'))
    Assert-LoaiPhieu (Find-Dong $theoNgay $k) 'KIEM_KE' $script:LpKiemKe 'TheoNgay phieu K'
    Assert-Equal ([double](Find-Dong $theoNgay $k)['soMet']) -800 'TheoNgay soMet K'

    # 4. TimKiemNhapKho(keyword): header + chi tiet, ct_SoCuon giu dau
    $tim = $script:NK::TimKiemNhapKho('KK-V1/0-01-00')
    $rk = Find-Dong $tim $k
    Assert-LoaiPhieu $rk 'KIEM_KE' $script:LpKiemKe 'TimKiemNhapKho phieu K'
    Assert-Equal $rk['ct_SoCuon'] -4 'TimKiemNhapKho ct_SoCuon K giu dau'
    Assert-Equal ([double]$rk['soMet']) -800 'TimKiemNhapKho soMet K'
    Assert-Equal $rk['kiemKeKhoChiTiet_ID'] $ctK 'TimKiemNhapKho kiemKeKhoChiTiet_ID K'
    Assert-LoaiPhieu (Find-Dong $tim $p1) 'SAN_XUAT' $script:LpSanXuat 'TimKiemNhapKho phieu P1'

    # 5. LayNhapKhoTheoIds
    $ids = $script:NK::LayNhapKhoTheoIds([long[]]@($k, $p1, $td))
    $rk = Find-Dong $ids $k
    Assert-LoaiPhieu $rk 'KIEM_KE' $script:LpKiemKe 'LayNhapKhoTheoIds phieu K'
    Assert-Equal $rk['ct_SoCuon'] -4 'LayNhapKhoTheoIds ct_SoCuon K'
    Assert-Equal $rk['kiemKeKho_ID'] $dotK 'LayNhapKhoTheoIds kiemKeKho_ID K'
    Assert-LoaiPhieu (Find-Dong $ids $td) 'TON_DAU' $script:LpTonDau 'LayNhapKhoTheoIds phieu ton dau'
    Assert-LoaiPhieu (Find-Dong $ids $p1) 'SAN_XUAT' $script:LpSanXuat 'LayNhapKhoTheoIds phieu P1'
}

Invoke-Case 'UC_NhapKhoTP_hien_cot_loai_phieu' {
    $null = Add-NhomChan -SpId $script:Sp -MaBin 'KK-U1/0-01-00' -QuyCach 200 -SoCuon 7
    $k = Add-PhieuKiemKe -TtThanhPhamId ([long](Get-KKTpId 'KK-U1/0-01-00')) -QuyCach 200 -SoCuon -4
    $uc = New-Object DG_TonKhoBTP_v02.UI.NghiepVuKhac.Kho.NhapKho.UC_NhapKhoTP
    try {
        $flags = [Reflection.BindingFlags]'NonPublic,Instance'
        $grid = $uc.GetType().GetField('grvDSNhapKho', $flags).GetValue($uc)
        Assert-True $grid.Columns.Contains('colLoaiPhieu') 'Luoi co cot colLoaiPhieu (them bang ma)'
        Assert-Equal $grid.Columns['colLoaiPhieu'].HeaderText (U 'Loại phiếu') 'Tieu de cot'
        Assert-Equal $grid.Columns['colLoaiPhieu'].Index ($grid.Columns['ngay'].Index + 1) 'Cot dung sau cot Ngay'
        $dt = $script:NK::TimKiemNhapKhoTheoMaBin('KK-U1/0-01-00')
        $thamSo = New-Object object[] 1; $thamSo[0] = $dt  # PowerShell trai DataTable thanh dong neu dung @()
        $null = $uc.GetType().GetMethod('LoadNhapKhoVaoGrid', $flags).Invoke($uc, $thamSo)
        $nhan = @{}
        foreach ($r in $grid.Rows) { $nhan[[long]$r.Cells['id_NhapKho'].Value] = "$($r.Cells['colLoaiPhieu'].Value)|$($r.Cells['soMet'].Value)" }
        Assert-Equal $grid.Rows.Count 2 'Luoi 2 phieu'
        Assert-Equal $nhan[[long]$k] "$($script:LpKiemKe)|-800" 'Dong phieu K hien Kiem ke va so met am'
    } finally { $uc.Dispose() }
}

Invoke-Case 'DocLotTonDau_van_dung_khi_co_phieu_kiem_ke' {
    $td = [long]$script:NK::TaoTonDau('TD-W1/0-01-00', [long]$script:Sp, (New-Cuon 5 100), 'qa')
    $tp = [long](Get-KKTpId 'TD-W1/0-01-00')
    $k = Add-PhieuKiemKe -TtThanhPhamId $tp -QuyCach 100 -SoCuon -2
    $lot = $script:NK::DocLotTonDau('TD-W1/0-01-00')
    Assert-True ($null -ne $lot) 'DocLotTonDau tra ve LOT'
    Assert-True $lot.LaTonDau "LaTonDau phai true (ThongBao: $($lot.ThongBao))"
    Assert-Equal $lot.NhapKhoId $td 'NhapKhoId la phieu TON_DAU'
    Assert-Equal $lot.ChiTietNhap.SoCuon 5 'ChiTietNhap lay tu phieu TON_DAU (so cuon)'
    Assert-Equal $lot.ChiTietNhap.TongChieuDai 100 'ChiTietNhap quy cach'
    Assert-Equal $lot.ChiTietNhap.TTCuonDay_ID (Get-KKCuonDayId $td) 'ChiTietNhap la dong TTCuonDay cua phieu TON_DAU'
    Assert-Equal $lot.Tem.Count 5 'Tem chi sinh tu so cuon cua phieu TON_DAU'
    # Danh sach va chi tiet phieu (B1 goi LayThongTinCuonDay cho tung dong luoi) khong nem "dung mot dong".
    $dsTd = $script:NK::LayThongTinCuonDay($td)
    Assert-Equal $dsTd.Count 1 'LayThongTinCuonDay phieu ton dau'
    $dsK = $script:NK::LayThongTinCuonDay($k)
    Assert-Equal $dsK[0].SoCuon -2 'LayThongTinCuonDay phieu K giu dau'
    # Phieu ton dau (nhap truoc K, cung nhom) bi khoa boi kiem ke, khong phai loi "dung mot dong".
    $null = Assert-BiChan { $script:NK::XoaMotDong($td) } 'Xoa phieu ton dau co K cung nhom' $script:CumDieuChinh
}

Invoke-Case 'Khong_in_tem_tu_phieu_kiem_ke' {
    # Ton dau 2 cuon da lay nguyen het; nhom chi con phieu KIEM_KE duong +3 tren mot Bin khac cung Lot.
    $td = [long]$script:NK::TaoTonDau('TD-X1/0-01-00', [long]$script:Sp, (New-Cuon 2 100), 'qa')
    $tp = [long](Get-KKTpId 'TD-X1/0-01-00')
    $null = Add-LayNguyen $td 2
    $tpKhac = Get-KKNextId 'TTThanhPham'
    $null = Invoke-KKScalar 'INSERT INTO TTThanhPham(id,DanhSachSP_ID,MaBin,NhapKho,Temp,Active) VALUES(@id,@sp,''KK-X1/0-02-00'',1,0,1)' @{ '@id' = $tpKhac; '@sp' = $script:Sp }
    $null = Add-PhieuKiemKe -TtThanhPhamId $tpKhac -QuyCach 100 -SoCuon 3
    $lot = $script:NK::DocLotTonDau('TD-X1/0-01-00')
    Assert-True $lot.LaTonDau "LaTonDau (Bin khac) (ThongBao: $($lot.ThongBao))"
    Assert-Equal $lot.Tem.Count 2 'Tem theo so cuon ton dau (Bin khac)'
    Assert-Equal (@($lot.Tem | Where-Object { $_.CoTheIn }).Count) 0 'Phieu KIEM_KE +3 (Bin khac) khong lam tem nao in duoc'

    # Them phieu KIEM_KE +3 gan chinh TTThanhPham ton dau.
    $null = Add-PhieuKiemKe -TtThanhPhamId $tp -QuyCach 100 -SoCuon 3
    $lot = $script:NK::DocLotTonDau('TD-X1/0-01-00')
    Assert-True $lot.LaTonDau "LaTonDau (cung TTThanhPham) (ThongBao: $($lot.ThongBao))"
    Assert-Equal $lot.Tem.Count 2 'Tem theo so cuon ton dau, khong them tem cho +3'
    Assert-Equal (@($lot.Tem | Where-Object { $_.CoTheIn }).Count) 0 'Phieu KIEM_KE +3 (cung TTThanhPham) khong lam tem nao in duoc'

    # Phieu am khong sinh tem: ton dau 3 cuon, K -2 cung TTThanhPham -> dung 3 tem cua phieu TON_DAU.
    $null = $script:NK::TaoTonDau('TD-X2/0-01-00', [long]$script:Sp, (New-Cuon 3 100), 'qa')
    $tp2 = [long](Get-KKTpId 'TD-X2/0-01-00')
    $null = Add-PhieuKiemKe -TtThanhPhamId $tp2 -QuyCach 100 -SoCuon -2
    $lot2 = $script:NK::DocLotTonDau('TD-X2/0-01-00')
    Assert-True $lot2.LaTonDau "LaTonDau LOT co phieu am (ThongBao: $($lot2.ThongBao))"
    Assert-Equal $lot2.Tem.Count 3 'Phieu am khong sinh/bot tem: 3 tem cua phieu TON_DAU'
    Assert-Equal ((@($lot2.Tem | ForEach-Object { $_.SoThuTu }) -join ',')) '1,2,3' 'So thu tu tem 1..3'
}

Invoke-Case 'Phieu_kiem_ke_khong_dong_vao_nguon_san_xuat' {
    $tp = Get-KKNextId 'TTThanhPham'
    $null = Invoke-KKScalar 'INSERT INTO TTThanhPham(id,DanhSachSP_ID,MaBin,NhapKho,Temp,Active,ChieuDaiSau,CongDoan) VALUES(@id,@sp,''SX-V9/0-01-00'',0,0,1,500,''5'')' @{ '@id' = $tp; '@sp' = $script:Sp }
    $null = Invoke-KKScalar 'INSERT INTO CaiDatCDBoc(id,TTThanhPham_ID) VALUES(9500,@tp)' @{ '@tp' = $tp }
    $null = Invoke-KKScalar 'INSERT INTO CD_BocVo(id,CaiDatCDBoc_ID) VALUES(9600,9500)'
    $null = Invoke-KKScalar 'INSERT INTO TTCuonDay_CD(id,CongDoan_ID,SoCuon,TongChieuDai) VALUES(9700,9600,5,100)'
    $null = Invoke-KKScalar 'INSERT INTO ThongTinCaLamViec(id,TTThanhPham_id,NgayKetThuc,GioKetThuc,Ca,May) VALUES(9800,@tp,''2026-12-10'',''10:00'',''1'',''M1'')' @{ '@tp' = $tp }
    $model = New-Object DG_TonKhoBTP_v02.Models.NhapKho_Model -Property @{ TTThanhPham_ID = $tp; SoMet = [double]500; Ngay = '2026-12-10'; TenSP = 'SP B1 view'; NguoiLam = 'qa'; GhiChu = '' }
    $cuon = New-Cuon 2 100
    $cuon.TTCuonDay_CD_ID = [long]9700
    $ds = New-Object 'System.Collections.Generic.List[DG_TonKhoBTP_v02.Models.ThongTinCuonDay]'
    $ds.Add($cuon)
    $null = $script:NK::NhapKho($model, $ds)

    $docNguon = {
        $kq = $script:NK::TimKiemNhapKhoTheoNgay($null, $null, '', $null, $null, [Nullable[long]][long]$tp, [Nullable[int]](-1))
        $items = (@($kq.Items | ForEach-Object { '{0}:{1}x{2}' -f $_.TTCuonDay_CD_ID, $_.SoLuongCon, $_.ChieuDai1Cuon }) -join ',')
        $conLai = (@($script:NK::LayTTCuonDayConLaiTheoTTThanhPhamId($tp) | ForEach-Object { '{0}:{1}' -f $_.TTCuonDay_CD_ID, $_.SoCuon }) -join ',')
        return "items=$items bat=$(@($kq.MaBinBatThuong) -join ',') conlai=$conLai cds=$(Invoke-KKScalar 'SELECT ChieuDaiSau FROM TTThanhPham WHERE id=@id' @{ '@id' = $tp })"
    }
    $truoc = & $docNguon
    Assert-Equal $truoc 'items=9700:3x100 bat= conlai=9700:3 cds=300' 'Nguon san xuat truoc phieu KIEM_KE'

    $kAm = Add-PhieuKiemKe -TtThanhPhamId $tp -QuyCach 100 -SoCuon -1
    $kDuong = Add-PhieuKiemKe -TtThanhPhamId $tp -QuyCach 100 -SoCuon 2
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTCuonDay WHERE ThongTinNhapKho_ID IN (@a,@b) AND TTCuonDay_CD_ID IS NULL' @{ '@a' = $kAm; '@b' = $kDuong }) 2 'Phieu KIEM_KE co TTCuonDay_CD_ID NULL'
    Assert-Equal (& $docNguon) $truoc 'Nguon san xuat (TTCuonDay_CD con lai, ChieuDaiSau) khong doi sau phieu KIEM_KE'
}

Invoke-Case 'Xoa_TTThanhPham_cha_khong_mat_phieu_kiem_ke' {
    $td = [long]$script:NK::TaoTonDau('TD-Y1/0-01-00', [long]$script:Sp, (New-Cuon 4 100), 'qa')
    $tp = [long](Get-KKTpId 'TD-Y1/0-01-00')
    $k = Add-PhieuKiemKe -TtThanhPhamId $tp -QuyCach 100 -SoCuon -1
    $null = Assert-BiChan { $script:NK::XoaMotDong($td) } 'XoaMotDong(ton dau) cua LOT co KIEM_KE cung nhom' $script:CumDieuChinh
    $null = Assert-BiChan { $script:NK::XoaMotDong($td, $tp) } 'XoaMotDong(ton dau, tp) cua LOT co KIEM_KE cung nhom' $script:CumDieuChinh
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTNhapKhoTP WHERE id IN (@a,@b)' @{ '@a' = $td; '@b' = $k }) 2 'Ca hai phieu con nguyen'
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTThanhPham WHERE id=@id' @{ '@id' = $tp }) 1 'TTThanhPham cha con nguyen'

    # KIEM_KE khac quy cach (khong cung nhom, khong bi khoa kiem ke): xoa phieu ton dau van khong duoc xoa TTThanhPham cha.
    $td2 = [long]$script:NK::TaoTonDau('TD-Y2/0-01-00', [long]$script:Sp, (New-Cuon 4 100), 'qa')
    $tp2 = [long](Get-KKTpId 'TD-Y2/0-01-00')
    $k2 = Add-PhieuKiemKe -TtThanhPhamId $tp2 -QuyCach 200 -SoCuon 1
    $null = Assert-BiChan { $script:NK::XoaMotDong($td2) } 'XoaMotDong(ton dau) khi TTThanhPham con phieu KIEM_KE khac nhom' (U 'nguồn tồn đầu')
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTNhapKhoTP WHERE id IN (@a,@b)' @{ '@a' = $td2; '@b' = $k2 }) 2 'Ca hai phieu (khac nhom) con nguyen'
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTCuonDay WHERE ThongTinNhapKho_ID IN (@a,@b)' @{ '@a' = $td2; '@b' = $k2 }) 2 'Chi tiet hai phieu con nguyen'
}

# Dung lai TTNhapKhoTP khong khai bao FK TTThanhPham_ID -> TTThanhPham (giong DB thieu khoa ngoai); giu du lieu,
# trigger va chi muc cua bang.
function Remove-FkNhapKhoTP {
    $taoBang = [string](Invoke-KKScalar 'SELECT sql FROM sqlite_master WHERE type=''table'' AND name=''TTNhapKhoTP''')
    $moi = $taoBang -replace '(?i)REFERENCES\s+"?TTThanhPham"?\s*\(\s*id\s*\)', ''
    if ($moi -ceq $taoBang) { throw 'ASSERT: khong tim thay FK TTNhapKhoTP -> TTThanhPham de bo' }
    $moi = $moi -replace '(?i)^CREATE TABLE\s+"?TTNhapKhoTP"?', 'CREATE TABLE TTNhapKhoTP_KhongFk'
    $phu = @()
    $conn = [DG_TonKhoBTP_v02.Database.DB_Base]::OpenConnection()
    try {
        $cmd = $conn.CreateCommand()
        $cmd.CommandText = 'SELECT sql FROM sqlite_master WHERE tbl_name=''TTNhapKhoTP'' AND type IN (''index'',''trigger'') AND sql IS NOT NULL'
        $rd = $cmd.ExecuteReader(); while ($rd.Read()) { $phu += [string]$rd[0] }; $rd.Dispose(); $cmd.Dispose()
    } finally { $conn.Dispose() }
    $sql = "PRAGMA foreign_keys=OFF;`r`n$moi;`r`nINSERT INTO TTNhapKhoTP_KhongFk SELECT * FROM TTNhapKhoTP;`r`nDROP TABLE TTNhapKhoTP;`r`nALTER TABLE TTNhapKhoTP_KhongFk RENAME TO TTNhapKhoTP;`r`n" + (($phu | ForEach-Object { "$_;" }) -join "`r`n")
    Invoke-EESql $sql
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM pragma_foreign_key_list(''TTNhapKhoTP'') WHERE "table"=''TTThanhPham''') 0 'TTNhapKhoTP khong con FK toi TTThanhPham'
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM sqlite_master WHERE tbl_name=''TTNhapKhoTP'' AND type IN (''index'',''trigger'')') $phu.Count 'Giu trigger/chi muc cua TTNhapKhoTP'
}

Invoke-Case 'Xoa_ton_dau_khong_bo_mo_coi_phieu_kiem_ke_khi_thieu_FK' {
    Remove-FkNhapKhoTP
    # KIEM_KE khac quy cach (khong bi khoa kiem ke) tren chinh TTThanhPham ton dau; DB khong co FK de chan xoa cha.
    $td = [long]$script:NK::TaoTonDau('TD-Y3/0-01-00', [long]$script:Sp, (New-Cuon 4 100), 'qa')
    $tp = [long](Get-KKTpId 'TD-Y3/0-01-00')
    $k = Add-PhieuKiemKe -TtThanhPhamId $tp -QuyCach 200 -SoCuon 1
    $null = Assert-BiChan { $script:NK::XoaMotDong($td) } 'XoaMotDong(ton dau) khi TTThanhPham con phieu KIEM_KE (khong FK)' $script:CumDieuChinh
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTNhapKhoTP WHERE id IN (@a,@b)' @{ '@a' = $td; '@b' = $k }) 2 'Ca hai phieu con nguyen (khong FK)'
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTThanhPham WHERE id=@id' @{ '@id' = $tp }) 1 'TTThanhPham cha con nguyen (khong FK)'
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTCuonDay WHERE ThongTinNhapKho_ID IN (@a,@b)' @{ '@a' = $td; '@b' = $k }) 2 'Chi tiet hai phieu con nguyen (khong FK)'
    # LOT ton dau khong co phieu nao khac van xoa duoc (nguon bi huy cung phieu).
    $td2 = [long]$script:NK::TaoTonDau('TD-Y4/0-01-00', [long]$script:Sp, (New-Cuon 2 100), 'qa')
    $tp2 = [long](Get-KKTpId 'TD-Y4/0-01-00')
    $script:NK::XoaMotDong($td2)
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTThanhPham WHERE id=@id' @{ '@id' = $tp2 }) 0 'LOT ton dau khong con phieu khac: xoa ca nguon'
}

Invoke-Case 'Kiem_tra_sau_thay_doi_dung_ton_co_dau' {
    # Z1/100: P1 3 cuon, K -6 (sau P1), P5 ton dau 5 cuon nhap sau K -> ton nhom 2.
    $null = Add-NhomChan -SpId $script:Sp -MaBin 'KK-Z1/0-01-00' -QuyCach 100 -SoCuon 3
    $tpZ1 = [long](Get-KKTpId 'KK-Z1/0-01-00')
    $null = Add-PhieuKiemKe -TtThanhPhamId $tpZ1 -QuyCach 100 -SoCuon -6
    $p5 = [long]$script:NK::TaoTonDau('TD-Z1/0-01-05', [long]$script:Sp, (New-Cuon 5 100), 'qa')
    Assert-Equal (Get-TonNhom 'Z1' 100) 2 'Ton nhom Z1/100 ban dau'

    # Ke hoach ACTIVE giu 3 cuon lay nguyen.
    $hang = Get-KKKeHoachHang $script:Sp
    $null = Invoke-KKScalar 'UPDATE KeHoachHang SET SoLuongCuonCanLay=3 WHERE id=@id' @{ '@id' = $hang }
    $null = Assert-BiChan { Invoke-SuaSoCuon $p5 4 } 'Giu 3, thuc te sau sua 1 -> bi chan' (U 'kế hoạch')
    $null = Assert-BiChan { Invoke-SuaSoCuon $p5 1 } 'Giu 3, thuc te sau sua -2 (am) -> bi chan' (U 'kế hoạch')
    Assert-Equal (Get-SoCuon $p5) 5 'P5 khong doi sau khi bi chan'
    Assert-Equal (Get-TonNhom 'Z1' 100) 2 'Ton nhom khong doi sau khi bi chan'

    # Khong con ke hoach giu cho: sua de ton tho thanh -2 van duoc, sua tiep phieu moi hon (ton van am) van duoc.
    $null = Invoke-KKScalar 'UPDATE KeHoach SET TrangThai=''HUY'' WHERE id=(SELECT KeHoach_ID FROM KeHoachHang WHERE id=@id)' @{ '@id' = $hang }
    Invoke-SuaSoCuon $p5 1
    Assert-Equal (Get-TonNhom 'Z1' 100) -2 'Ton tho -2 do KIEM_KE'
    Invoke-SuaSoCuon $p5 1
    Assert-Equal (Get-SoCuon $p5) 1 'P5 sua duoc khi ton tho am va khong co ke hoach'
}

Invoke-Case 'Kiem_tra_quy_cach_ton_dau_dung_ton_co_dau' {
    # Q1/100: P1 10 cuon, K -4, P5 ton dau 5 cuon nhap sau K -> ton co dau 11 (khong kep K ve 0 thi la 15).
    $null = Add-NhomChan -SpId $script:Sp -MaBin 'KK-Q1/0-01-00' -QuyCach 100 -SoCuon 10
    $tpQ1 = [long](Get-KKTpId 'KK-Q1/0-01-00')
    $null = Add-PhieuKiemKe -TtThanhPhamId $tpQ1 -QuyCach 100 -SoCuon -4
    $p5 = [long]$script:NK::TaoTonDau('TD-Q1/0-01-05', [long]$script:Sp, (New-Cuon 5 100), 'qa')
    Assert-Equal (Get-TonNhom 'Q1' 100) 11 'Ton nhom Q1/100'
    # Ke hoach giu 9 cuon quy cach 100 (muc san pham khong giu).
    $hang = Get-KKKeHoachHang $script:Sp
    $null = Invoke-KKScalar 'INSERT INTO KeHoachHangQuyCachCuonChan(id,KeHoachHang_ID,ChieuDai1Cuon,SoLuongCuonCanLay) VALUES(9900,@h,100,9)' @{ '@h' = $hang }
    Invoke-SuaSoCuon $p5 3
    Assert-Equal (Get-TonNhom 'Q1' 100) 9 'Sua con 9 = dat truoc 9: duoc'
    $msg = Assert-BiChan { Invoke-SuaSoCuon $p5 2 } 'Sua con 8 < dat truoc 9 phai bi chan (phieu KIEM_KE am tinh vao ton quy cach)' (U 'quy cách 100')
    Assert-True ($msg.Contains('8')) "Thong bao neu ton con lai 8: $msg"
    Assert-Equal (Get-SoCuon $p5) 3 'P5 khong doi sau khi bi chan'
    $null = Assert-BiChan { $script:NK::XoaMotDong($p5) } 'Xoa P5 (con 6 < 9) phai bi chan'
    Assert-Equal (Invoke-KKScalar 'SELECT COUNT(*) FROM TTNhapKhoTP WHERE id=@id' @{ '@id' = $p5 }) 1 'P5 con nguyen'
}

Invoke-Case 'Tem_ton_dau_theo_ton_nhom_co_dau' {
    # Spec 6.3(4): kiem tra ton duong cua tem ton dau dung quy tac 6.2 (ton nhom SP + Lot + quy cach co dau).
    # Y1: ton dau 3 x 200, kiem ke khong thay cuon nao (K -3 cung nhom) -> ton nhom 0 -> khong in tem nao.
    $null = $script:NK::TaoTonDau('TD-Y1/0-01-00', [long]$script:Sp, (New-Cuon 3 200), 'qa')
    $null = Add-PhieuKiemKe -TtThanhPhamId ([long](Get-KKTpId 'TD-Y1/0-01-00')) -QuyCach 200 -SoCuon -3
    Assert-Equal (Get-TonNhom 'Y1' 200) 0 'Y1 ton nhom 0'
    $lot = $script:NK::DocLotTonDau('TD-Y1/0-01-00')
    Assert-True $lot.LaTonDau "Y1 LaTonDau (ThongBao: $($lot.ThongBao))"
    Assert-Equal $lot.Tem.Count 3 'Y1 van liet ke 3 tem cua phieu TON_DAU'
    Assert-Equal (@($lot.Tem | Where-Object { $_.CoTheIn }).Count) 0 'Y1 ton nhom 0: khong tem nao in duoc'

    # Y2: ton dau 3, K -2 -> ton nhom 1 -> van cho in nhu cu (3 tem chua dung deu in duoc).
    $null = $script:NK::TaoTonDau('TD-Y2/0-01-00', [long]$script:Sp, (New-Cuon 3 200), 'qa')
    $null = Add-PhieuKiemKe -TtThanhPhamId ([long](Get-KKTpId 'TD-Y2/0-01-00')) -QuyCach 200 -SoCuon -2
    Assert-Equal (Get-TonNhom 'Y2' 200) 1 'Y2 ton nhom 1'
    $lot = $script:NK::DocLotTonDau('TD-Y2/0-01-00')
    Assert-Equal $lot.Tem.Count 3 'Y2 3 tem'
    Assert-Equal (@($lot.Tem | Where-Object { $_.CoTheIn }).Count) 3 'Y2 ton nhom 1: tem van in duoc nhu truoc'

    # Y3: khong co phieu KIEM_KE -> khong doi.
    $null = $script:NK::TaoTonDau('TD-Y3/0-01-00', [long]$script:Sp, (New-Cuon 3 200), 'qa')
    $lot = $script:NK::DocLotTonDau('TD-Y3/0-01-00')
    Assert-Equal $lot.Tem.Count 3 'Y3 3 tem'
    Assert-Equal (@($lot.Tem | Where-Object { $_.CoTheIn }).Count) 3 'Y3 khong kiem ke: 3 tem in duoc'

    # Y4: nhom mau thuan chuyen le (reel lien ket khong co lich su CUON_CHAN) -> khong cong bo ton -> khong in.
    $y4 = [long]$script:NK::TaoTonDau('TD-Y4/0-01-00', [long]$script:Sp, (New-Cuon 3 200), 'qa')
    $null = Add-ChuyenLe $y4
    Assert-Equal (Get-TonNhom 'Y4' 200) '' 'Y4 mau thuan: Ton null'
    $lot = $script:NK::DocLotTonDau('TD-Y4/0-01-00')
    Assert-Equal (@($lot.Tem | Where-Object { $_.CoTheIn }).Count) 0 'Y4 mau thuan: khong tem nao in duoc'
}

Write-Output 'PASS KiemKe.B1View'
