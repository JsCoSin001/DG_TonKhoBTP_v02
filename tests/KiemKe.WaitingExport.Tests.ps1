# Kiem thu ket qua kiem ke hieu luc cua hang cho xuat (spec kiem ke 2026-12-17 muc 6.4 muc 7, 6.5 muc 4; TC12):
# - bo doc that TonKhoCoDau.DocKetQuaKiemKeHieuLuc (dong KiemKeKho / KiemKeKhoChiTiet dung tay, khong ban gia);
# - B5 (tim kiem LayChiTietTonAsync va Excel LayTonKhoExcelTheoLoc): chi tieu luu kho doc ket qua hieu luc,
#   khong cong vao ton nguon, khong tru nguon lan hai; chua co kiem ke thi dung lich su goc;
# - B2 (LayKeHoachTheoMa): kien thieu (hieu luc = 0) tach khoi phan "Cho".
# Moi ca dung fixture tam rieng (ExecutionEdit + migration kiem ke). -Only <ten ca> chi chay mot ca.
param([string]$TestAssemblyPath, [string]$Only)
$ErrorActionPreference = 'Stop'
$script:Only = $Only
. (Join-Path $PSScriptRoot 'KiemKe.TestSupport.ps1') -TestAssemblyPath $TestAssemblyPath

$script:BcT = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.TonKho.BC_TonKho_DB', $true)
$script:KhT = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.XuatKho.LapKeHoachCatDay_DB', $true)
$script:TkT = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.TonKho.TonKhoCoDau', $true)
$script:KindT = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Models.Kho.TonKho.BCTonKho_LoaiTimKiem', $true)
$script:SF = [Reflection.BindingFlags]'Static,Public,NonPublic'
$script:IF = [Reflection.BindingFlags]'Instance,NonPublic,Public'

# Chu tieng Viet dung bang ma (file ASCII).
$script:S_Cuon = 'Cu' + [char]0x1ED9 + 'n'                       # Cuon
$script:S_Le = 'L' + [char]0x1EBB                                 # Le
$script:S_Cho = 'Ch' + [char]0x1EDD                               # Cho
$script:S_Thieu = 'Thi' + [char]0x1EBF + 'u'                      # Thieu

function Assert-Equal($Actual, $Expected, [string]$Message) {
    if ("$Actual" -cne "$Expected") { throw "ASSERT: $Message expected [$Expected], got [$Actual]" }
}
function Assert-True($Cond, [string]$Message) { if (-not $Cond) { throw "ASSERT: $Message" } }

function Invoke-Case([string]$Name, [scriptblock]$Body) {
    if ($script:Only -and $Name -cne $script:Only) { return }
    $path = New-KiemKeFixture
    # Excel B5 doc ten khong dau; B2 doc GhiChu/DateInsert cua KeHoachHang (giong KiemKe.B5 / KiemKe.B2).
    Invoke-EESql 'ALTER TABLE DanhSachMaSP ADD COLUMN Ten_KhongDau TEXT; ALTER TABLE KeHoachHang ADD COLUMN GhiChu TEXT; ALTER TABLE KeHoachHang ADD COLUMN DateInsert TEXT;'
    try { & $Body } finally { Close-KiemKeFixture $path }
    Write-Output "PASS $Name"
}

function Invoke-Static($Type, [string]$Method, [object[]]$Arguments) {
    $m = $Type.GetMethod($Method, $script:SF)
    if ($null -eq $m) { throw "Khong tim thay $($Type.Name).$Method" }
    try { return , $m.Invoke($null, $Arguments) }
    catch { if ($_.Exception.InnerException) { throw $_.Exception.InnerException }; throw }
}

# ---------- Du lieu ----------

# Cuon le nhap thang (TTCuonDay co SoDau/SoCuoi) con $ConLai m, MaCuon = MaBin. Tra ve id TonCuonLe.
function Add-CuonLeNhapThang([long]$SpId, [string]$MaBin, [long]$ConLai) {
    $null = Invoke-KKScalar 'INSERT OR IGNORE INTO DanhSachMaSP(id,Ten,Ma) VALUES(@id,@ten,@ma)' @{
        '@id' = $SpId; '@ten' = "SP kiem ke $SpId"; '@ma' = "KK-SP-$SpId" }
    $tpId = Get-KKNextId 'TTThanhPham'
    $null = Invoke-KKScalar 'INSERT INTO TTThanhPham(id,DanhSachSP_ID,MaBin,NhapKho,Temp,Active) VALUES(@id,@sp,@m,1,0,1)' @{ '@id' = $tpId; '@sp' = $SpId; '@m' = $MaBin }
    $nkId = Get-KKNextId 'TTNhapKhoTP'
    $null = Invoke-KKScalar 'INSERT INTO TTNhapKhoTP(id,TTThanhPham_ID,NgayNhapKho,DateInsert,TenSP,TongChieuDai,GhiChu,NguoiLam) VALUES(@id,@tp,''2026-12-01'',''2026-12-01'',''le'',@t,'''',''qa'')' @{ '@id' = $nkId; '@tp' = $tpId; '@t' = $ConLai + 300 }
    $cdId = Get-KKNextId 'TTCuonDay'
    $null = Invoke-KKScalar 'INSERT INTO TTCuonDay(id,ThongTinNhapKho_ID,SoCuon,ChieuDai_1cuon,SoDau,SoCuoi,Ngay,DateInsert) VALUES(@id,@nk,1,@cd,0,@cd,''2026-12-01'',''2026-12-01'')' @{ '@id' = $cdId; '@nk' = $nkId; '@cd' = $ConLai + 300 }
    $leId = Get-KKNextId 'TonCuonLe'
    $null = Invoke-KKScalar 'INSERT INTO TonCuonLe(id,MaCuon,TTThanhPham_ID,TTCuonDay_ID,SoDau,SoCuoi,TrangThai) VALUES(@id,@ma,@tp,@cd,0,@con,''ACTIVE'')' @{ '@id' = $leId; '@ma' = $MaBin; '@tp' = $tpId; '@cd' = $cdId; '@con' = $ConLai }
    return $leId
}

# Ke hoach ACTIVE rieng ($Ma) cho SP: KeHoach + KeHoachHang (+ quy cach cuon chan khi $QuyCach > 0). Tra ve hashtable.
function Add-KeHoach([string]$Ma, [long]$SpId, [long]$QuyCach = 0, [int]$SoCuon = 0) {
    $kh = Get-KKNextId 'KeHoach'
    $null = Invoke-KKScalar 'INSERT INTO KeHoach(id,MaKeHoach,NgayKeHoach,Users_id,TrangThai) VALUES(@id,@ma,''2026-12-10'',1,''ACTIVE'')' @{ '@id' = $kh; '@ma' = $Ma }
    $hang = Get-KKNextId 'KeHoachHang'
    $null = Invoke-KKScalar 'INSERT INTO KeHoachHang(id,KeHoach_ID,DanhSachMaSP_ID,SoLuongCuonCanLay) VALUES(@id,@kh,@sp,0)' @{ '@id' = $hang; '@kh' = $kh; '@sp' = $SpId }
    $qcId = $null
    if ($QuyCach -gt 0) {
        $qcId = Get-KKNextId 'KeHoachHangQuyCachCuonChan'
        $null = Invoke-KKScalar 'INSERT INTO KeHoachHangQuyCachCuonChan(id,KeHoachHang_ID,ChieuDai1Cuon,SoLuongCuonCanLay) VALUES(@id,@h,@qc,@n)' @{ '@id' = $qcId; '@h' = $hang; '@qc' = $QuyCach; '@n' = $SoCuon }
    }
    return @{ KeHoach = $kh; Hang = $hang; QuyCach = $qcId }
}

# Lay nguyen SoLuong cuon tu nguon chan cua phieu, theo dong quy cach ke hoach (chua xuat kho). Tra ve id LichSuLayCuon.
function Add-LayTheoKeHoach([long]$PhieuId, [hashtable]$Kh, [long]$SoLuong = 1) {
    $cdId = Get-KKCuonDayId $PhieuId
    $id = Get-KKNextId 'LichSuLayCuon'
    $null = Invoke-KKScalar 'INSERT INTO LichSuLayCuon(id,KeHoachHang_ID,TTCuonDay_ID,QuyCachCuonChan_ID,SoLuong,NguoiThucHien) VALUES(@id,@h,@cd,@qc,@sl,''qa'')' @{
        '@id' = $id; '@h' = $Kh.Hang; '@cd' = $cdId; '@qc' = $Kh.QuyCach; '@sl' = $SoLuong }
    return $id
}

# Nhom cat tren cuon le $LeId cua ke hoach, mot chi tiet $ChieuDai m; -DaCat ghi LichSuCat (chua xuat kho).
# Tra ve id LichSuCat (hoac id chi tiet khi khong cat).
function Add-DoanCat([long]$LeId, [hashtable]$Kh, [long]$ChieuDai, [switch]$DaCat, $Nhom = $null) {
    if ($null -eq $Nhom) {
        $Nhom = Get-KKNextId 'KeHoachCatNhom'
        $null = Invoke-KKScalar 'INSERT INTO KeHoachCatNhom(id,KeHoachHang_ID,TonCuonLe_ID) VALUES(@id,@h,@le)' @{ '@id' = $Nhom; '@h' = $Kh.Hang; '@le' = $LeId }
    }
    $ctId = Get-KKNextId 'KeHoachCatChiTiet'
    $null = Invoke-KKScalar 'INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(@id,@n,@cd)' @{ '@id' = $ctId; '@n' = $Nhom; '@cd' = $ChieuDai }
    if (-not $DaCat) { return @{ Nhom = $Nhom; Id = $ctId } }
    $soCuoi = [long](Invoke-KKScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=@id' @{ '@id' = $LeId })
    $truoc = $soCuoi + $ChieuDai
    $lcId = Get-KKNextId 'LichSuCat'
    $null = Invoke-KKScalar @'
INSERT INTO LichSuCat(id,KeHoachCatChiTiet_ID,TonCuonLe_ID,LoaiNguon,ChieuDaiCat,SoDauTruoc,SoCuoiTruoc,SoDauCat,SoCuoiCat,
    SoDauSau,SoCuoiSau,HeSoChieu,MaQuetThucTe,NguoiThucHien)
VALUES(@id,@ct,@le,'CUON_LE',@cd,0,@truoc,@truoc,@sau,0,@sau,1,'QR-W','qa')
'@ @{ '@id' = $lcId; '@ct' = $ctId; '@le' = $LeId; '@cd' = $ChieuDai; '@truoc' = $truoc; '@sau' = $soCuoi }
    return @{ Nhom = $Nhom; Id = $lcId }
}

# Dot kiem ke voi trang thai va thoi gian duyet tuy y. Tra ve id KiemKeKho.
function Add-Dot([string]$MaDot, [string]$TrangThai = 'DA_DUYET', $ThoiGianDuyet = '2026-12-15T08:00:00Z') {
    $id = Get-KKNextId 'KiemKeKho'
    $null = Invoke-KKScalar @'
INSERT INTO KiemKeKho(id,MaDot,NgayKiemKe,TrangThai,ThoiGianDuyet,NguoiTao_ID,NguoiDuyet_ID,NguoiTao,NguoiDuyet)
VALUES(@id,@d,'2026-12-15',@tt,@tg,2,2,'editor','editor')
'@ @{ '@id' = $id; '@d' = $MaDot; '@tt' = $TrangThai; '@tg' = $ThoiGianDuyet }
    return $id
}

# Dong chi tiet hang cho xuat: CHAN -> LichSuLayCuon_ID + SoLuongThucTe, LE -> LichSuCat_ID + ChieuDaiThucTe.
function Add-DongChoXuat {
    param(
        [Parameter(Mandatory = $true)][long]$Dot,
        [Parameter(Mandatory = $true)][ValidateSet('CHAN', 'LE')][string]$Loai,
        [Parameter(Mandatory = $true)][long]$LichSuId,
        $ThucTe = $null,
        [string]$ApDung = 'DA_AP_DUNG',
        [string]$KiemDem = 'DA_KIEM'
    )
    $id = Get-KKNextId 'KiemKeKhoChiTiet'
    $loaiDoiTuong = if ($Loai -eq 'CHAN') { 'CHO_XUAT_CHAN' } else { 'CHO_XUAT_LE' }
    $layId = if ($Loai -eq 'CHAN') { $LichSuId } else { $null }
    $catId = if ($Loai -eq 'LE') { $LichSuId } else { $null }
    $soLuong = if ($Loai -eq 'CHAN') { $ThucTe } else { $null }
    $chieuDai = if ($Loai -eq 'LE') { $ThucTe } else { $null }
    $null = Invoke-KKScalar @'
INSERT INTO KiemKeKhoChiTiet(id,KiemKeKho_ID,LoaiDoiTuong,KhoaDoiTuong,LichSuLayCuon_ID,LichSuCat_ID,SoLuongThucTe,ChieuDaiThucTe,
    TrangThaiKiemDem,TrangThaiApDung)
VALUES(@id,@dot,@loai,@khoa,@lay,@cat,@sl,@cd,@kd,@ad)
'@ @{ '@id' = $id; '@dot' = $Dot; '@loai' = $loaiDoiTuong; '@khoa' = "$loaiDoiTuong`:$LichSuId`:$id"; '@lay' = $layId; '@cat' = $catId;
       '@sl' = $soLuong; '@cd' = $chieuDai; '@kd' = $KiemDem; '@ad' = $ApDung }
    return $id
}

# Xac nhan xuat kho (B4) mot lich su lay nguyen.
function Set-LayDaXuat([long]$Id) {
    $null = Invoke-KKScalar 'UPDATE LichSuLayCuon SET FlgXuatKho=1,NguoiXacNhanXuat=''qa'',ThoiGianXuatKho=''2026-12-16T00:00:00Z'' WHERE id=@id' @{ '@id' = $Id }
}
# Nhu tren, kem QR B3 DA_LAY_NGUYEN de B2 tinh la kien da xuat (dieu kien Exported cua LayKeHoachTheoMa).
function Set-LayDaXuatB2([long]$Id) {
    Set-LayDaXuat $Id
    $null = Invoke-KKScalar 'INSERT INTO B3QrSuDung(RawQr,TrangThai,LichSuLayCuon_ID,NguoiThucHien) VALUES(@qr,''DA_LAY_NGUYEN'',@id,''qa'')' @{ '@qr' = "QR-LAY-$Id"; '@id' = $Id }
}

# ---------- Doc ----------

# Bo doc that: tra ve hashtable "LichSuCat:<id>" / "LichSuLayCuon:<id>" -> "GiaTri|LaThieu".
function Get-HieuLuc {
    $conn = [DG_TonKhoBTP_v02.Database.DB_Base]::OpenConnection()
    try {
        $dict = @(Invoke-Static $script:TkT 'DocKetQuaKiemKeHieuLuc' @($conn, $null))[0]
        $out = @{}
        # PowerShell khong tu duyet IDictionary trong foreach: duyet qua enumerator.
        $en = $dict.GetEnumerator()
        while ($en.MoveNext()) {
            $e = $en.Current
            $k = $e.Key
            $out["$($k.Item1):$($k.Item2)"] = "$($e.Value.GiaTri)|$($e.Value.LaThieu)"
        }
        return $out
    } finally { $conn.Dispose() }
}

function Get-Search([long]$Sp) {
    $task = Invoke-Static $script:BcT 'LayChiTietTonAsync' @([Enum]::ToObject($script:KindT, 2), $null, "SP kiem ke $Sp", $true, [Threading.CancellationToken]::None)
    return @($task.GetAwaiter().GetResult().Dong)
}
function ConvertTo-BaoCao($Row) { return $Row.GetType().GetMethod('TaoDongBaoCao', $script:IF).Invoke($Row, @()) }
# Ton nguon / luu kho / tong cua cac dong tim kiem (sau TaoDongBaoCao) loc theo kieu.
function Get-SearchTotals([long]$Sp, [string]$Kieu) {
    [decimal]$a = 0; [decimal]$b = 0; [decimal]$c = 0
    foreach ($r in @(Get-Search $Sp | Where-Object { $_.Kieu.ToString() -eq $Kieu })) {
        $x = ConvertTo-BaoCao $r
        $a += $x.ChieuDaiTonThucTe; $b += $x.ChieuDaiLuuKho; $c += $x.ChieuDaiTongTon
    }
    return "$a/$b/$c"
}
function Get-ExcelTotals([long]$Sp, [string]$Loai) {
    $rows = @(Invoke-Static $script:BcT 'LayTonKhoExcelTheoLoc' @($false, $true))[0]
    [decimal]$a = 0; [decimal]$b = 0; [decimal]$c = 0
    foreach ($r in @($rows | Where-Object { $_.DanhSachMaSPId -eq $Sp -and $_.Loai -ceq $Loai })) {
        $a += $r.ChieuDaiTonThucTe; $b += $r.ChieuDaiLuuKho; $c += $r.ChieuDaiTongTon
    }
    return "$a/$b/$c"
}
function Get-B5([long]$Sp) {
    return [pscustomobject]@{
        LeTimKiem = Get-SearchTotals $Sp 'CuonLe'; LeExcel = Get-ExcelTotals $Sp $script:S_Le
        ChanTimKiem = Get-SearchTotals $Sp 'CuonChan'; ChanExcel = Get-ExcelTotals $Sp $script:S_Cuon }
}
function Assert-B5([long]$Sp, [string]$Le, [string]$Chan, [string]$Message) {
    $b = Get-B5 $Sp
    Assert-Equal $b.LeTimKiem $Le "$Message (cuon le, tim kiem)"
    Assert-Equal $b.LeExcel $Le "$Message (cuon le, Excel)"
    Assert-Equal $b.ChanTimKiem $Chan "$Message (cuon chan, tim kiem)"
    Assert-Equal $b.ChanExcel $Chan "$Message (cuon chan, Excel)"
}

function Get-KeHoach([string]$Ma) { return @(Invoke-Static $script:KhT 'LayKeHoachTheoMa' @($Ma))[0] }

# ---------- Ca kiem thu ----------

Invoke-Case 'TC12_co_ket_qua_doc_hieu_luc_khong_cong_vao_ton_nguon' {
    # Vi du handoff: nguon 1000 m + cho xuat 300 m; kiem ke doi cho xuat thanh 280 m -> tong 1300 thanh 1280.
    $le = Add-CuonLeNhapThang 9701 'W-9701/LE-01' 1000
    $kh = Add-KeHoach 'KH-W-9701' 9701
    $cat = Add-DoanCat $le $kh 300 -DaCat
    Assert-B5 9701 '1000/300/1300' '0/0/0' 'TC12 truoc kiem ke'
    $dot = Add-Dot 'KK-W-01'
    $null = Add-DongChoXuat -Dot $dot -Loai LE -LichSuId $cat.Id -ThucTe 280
    $hl = Get-HieuLuc
    Assert-Equal $hl.Count 1 'TC12 mot ket qua hieu luc'
    Assert-Equal $hl["LichSuCat:$($cat.Id)"] '280|False' "TC12 hieu luc doan cat (khoa: $($hl.Keys -join ','))"
    Assert-B5 9701 '1000/280/1280' '0/0/0' 'TC12 sau kiem ke: nguon 1000 giu nguyen, cho xuat 280'
    Assert-Equal (Invoke-Oracle "SELECT SoCuoi-SoDau FROM TonCuonLe WHERE id=$le") 1000 'TC12 khong ghi DB nguon'

    # Cuon chan: nguon 10 x 100 m sau khi lay 3 cuon cho xuat; kiem ke thuc te con 2 cuon -> luu kho 200, nguon 1000.
    $phieu = Add-NhomChan -SpId 9701 -MaBin 'W-9701/CH-01' -QuyCach 100 -SoCuon 13
    $lay = Add-LayNguyen $phieu 3
    Assert-B5 9701 '1000/280/1280' '1000/300/1300' 'TC12 chan truoc kiem ke'
    $null = Add-DongChoXuat -Dot $dot -Loai CHAN -LichSuId $lay -ThucTe 2
    Assert-Equal (Get-HieuLuc)["LichSuLayCuon:$lay"] '200|False' 'TC12 hieu luc kien nguyen = SoLuongThucTe x ChieuDai_1cuon'
    Assert-B5 9701 '1000/280/1280' '1000/200/1200' 'TC12 chan sau kiem ke: nguon khong bi tru lan hai'
}

Invoke-Case 'TC12_chua_co_ket_qua_dung_lich_su_goc' {
    $le = Add-CuonLeNhapThang 9702 'W-9702/LE-01' 1000
    $kh = Add-KeHoach 'KH-W-9702' 9702
    $null = Add-DoanCat $le $kh 300 -DaCat
    $phieu = Add-NhomChan -SpId 9702 -MaBin 'W-9702/CH-01' -QuyCach 100 -SoCuon 13
    $null = Add-LayNguyen $phieu 3
    Assert-Equal (Get-HieuLuc).Count 0 'Bang kiem ke rong -> tu dien rong'
    Assert-B5 9702 '1000/300/1300' '1000/300/1300' 'Chua co kiem ke: lich su goc'
    # Dot kiem ke chi co dong cuon chan/cuon le (khong phai hang cho xuat) cung khong doi hang cho xuat.
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'W-9702/CH-01') -QuyCach 100 -SoCuon 0 -MaDot 'KK-W-02'
    Assert-Equal (Get-HieuLuc).Count 0 'Dong CUON_CHAN khong la ket qua hang cho xuat'
    Assert-B5 9702 '1000/300/1300' '1000/300/1300' 'Chi co dong CUON_CHAN: van lich su goc'
}

Invoke-Case 'Hieu_luc_chon_dot_moi_nhat_va_bo_CHO_DUYET' {
    $phieu = Add-NhomChan -SpId 9703 -MaBin 'W-9703/CH-01' -QuyCach 100 -SoCuon 13
    $lay = Add-LayNguyen $phieu 3
    $le = Add-CuonLeNhapThang 9703 'W-9703/LE-01' 1000
    $kh = Add-KeHoach 'KH-W-9703' 9703
    $cat = Add-DoanCat $le $kh 300 -DaCat
    # Them dot moi nhat theo ThoiGianDuyet duoc tao TRUOC (id nho hon) de khong trung thu tu id.
    $dotC = Add-Dot 'KK-W-C' 'DA_DUYET_CO_LOI' '2026-12-12T08:00:00Z'
    $dotA = Add-Dot 'KK-W-A' 'DA_DUYET' '2026-12-10T08:00:00Z'
    $dotD = Add-Dot 'KK-W-D' 'DA_DUYET' '2026-12-14T08:00:00Z'
    $null = Add-DongChoXuat -Dot $dotA -Loai CHAN -LichSuId $lay -ThucTe 2
    $null = Add-DongChoXuat -Dot $dotC -Loai CHAN -LichSuId $lay -ThucTe 1
    $null = Add-DongChoXuat -Dot $dotD -Loai CHAN -LichSuId $lay -ThucTe 3 -ApDung 'CHO_DUYET'
    $null = Add-DongChoXuat -Dot $dotA -Loai LE -LichSuId $cat.Id -ThucTe 250
    $null = Add-DongChoXuat -Dot $dotC -Loai LE -LichSuId $cat.Id -ThucTe 270
    $null = Add-DongChoXuat -Dot $dotD -Loai LE -LichSuId $cat.Id -ThucTe 10 -ApDung 'CHO_DUYET'
    $hl = Get-HieuLuc
    Assert-Equal $hl.Count 2 'Moi lich su mot ket qua'
    Assert-Equal $hl["LichSuLayCuon:$lay"] '100|False' 'Chan: dot duyet moi nhat (DA_DUYET_CO_LOI 12/12), bo dong CHO_DUYET 14/12'
    Assert-Equal $hl["LichSuCat:$($cat.Id)"] '270|False' 'Le: dot duyet moi nhat, bo dong CHO_DUYET'
    Assert-B5 9703 '1000/270/1270' '1000/100/1100' 'B5 doc dung ket qua hieu luc'
    # Dong cho xuat da xac nhan xuat kho (B4) sau kiem ke thi khong con la hang cho xuat.
    Set-LayDaXuat $lay
    Assert-B5 9703 '1000/270/1270' '1000/0/1000' 'Da xuat kho thi khong con luu kho'
}

Invoke-Case 'LOI_TON_0_va_MAC_DINH_0_ra_0_va_LaThieu' {
    $phieu = Add-NhomChan -SpId 9704 -MaBin 'W-9704/CH-01' -QuyCach 100 -SoCuon 13
    $lay = Add-LayNguyen $phieu 3
    $le = Add-CuonLeNhapThang 9704 'W-9704/LE-01' 1000
    $kh = Add-KeHoach 'KH-W-9704' 9704
    $cat1 = Add-DoanCat $le $kh 300 -DaCat
    $cat2 = Add-DoanCat $le $kh 200 -DaCat -Nhom $cat1.Nhom
    $cat3 = Add-DoanCat $le $kh 100 -DaCat -Nhom $cat1.Nhom
    $dot = Add-Dot 'KK-W-04' 'DA_DUYET_CO_LOI'
    # LOI_TON_0: so lieu thuc te bi bo qua, hieu luc 0.
    $null = Add-DongChoXuat -Dot $dot -Loai CHAN -LichSuId $lay -ThucTe 2 -ApDung 'LOI_TON_0'
    # MAC_DINH_0: khong kiem dem, mac dinh 0.
    $null = Add-DongChoXuat -Dot $dot -Loai LE -LichSuId $cat1.Id -ThucTe $null -KiemDem 'MAC_DINH_0'
    # Kiem dem that 0 m: hieu luc 0 cung la kien thieu (spec 6.4 muc 7: ton hieu luc = 0).
    $null = Add-DongChoXuat -Dot $dot -Loai LE -LichSuId $cat2.Id -ThucTe 0
    $null = Add-DongChoXuat -Dot $dot -Loai LE -LichSuId $cat3.Id -ThucTe 90
    $hl = Get-HieuLuc
    Assert-Equal $hl["LichSuLayCuon:$lay"] '0|True' 'LOI_TON_0 -> 0, LaThieu'
    Assert-Equal $hl["LichSuCat:$($cat1.Id)"] '0|True' 'MAC_DINH_0 -> 0, LaThieu'
    Assert-Equal $hl["LichSuCat:$($cat2.Id)"] '0|True' 'Kiem dem 0 m -> 0, LaThieu'
    Assert-Equal $hl["LichSuCat:$($cat3.Id)"] '90|False' 'Kiem dem 90 m -> 90'
    # Nguon le con 1000 m (3 doan da cat chua xuat: 300 + 200 + 100 -> 0 + 0 + 90).
    Assert-B5 9704 '1000/90/1090' '1000/0/1000' 'B5: LOI_TON_0 / MAC_DINH_0 tinh 0 m cho xuat'
}

Invoke-Case 'Dot_CHO_DUYET_bi_bo_qua' {
    $phieu = Add-NhomChan -SpId 9705 -MaBin 'W-9705/CH-01' -QuyCach 100 -SoCuon 13
    $lay = Add-LayNguyen $phieu 3
    $le = Add-CuonLeNhapThang 9705 'W-9705/LE-01' 1000
    $kh = Add-KeHoach 'KH-W-9705' 9705
    $cat = Add-DoanCat $le $kh 300 -DaCat
    # Dot chua duyet (dang kiem, da xac nhan, huy) khong co hieu luc du dong ghi DA_AP_DUNG.
    foreach ($tt in @('DANG_KIEM_KE', 'DA_XAC_NHAN', 'HUY')) {
        $dot = Add-Dot "KK-W-$tt" $tt $null
        $null = Add-DongChoXuat -Dot $dot -Loai CHAN -LichSuId $lay -ThucTe 1
        $null = Add-DongChoXuat -Dot $dot -Loai LE -LichSuId $cat.Id -ThucTe 5
    }
    # Dong CHO_DUYET trong dot da duyet cung bi bo qua.
    $dotOk = Add-Dot 'KK-W-OK' 'DA_DUYET'
    $null = Add-DongChoXuat -Dot $dotOk -Loai CHAN -LichSuId $lay -ThucTe 1 -ApDung 'CHO_DUYET'
    Assert-Equal (Get-HieuLuc).Count 0 'Dot chua duyet / dong CHO_DUYET: khong co ket qua hieu luc'
    Assert-B5 9705 '1000/300/1300' '1000/300/1300' 'Dot chua duyet: dung lich su goc'
    # Dot duyet cu hon van co hieu luc khi dot moi hon chua duyet.
    $dotCu = Add-Dot 'KK-W-CU' 'DA_DUYET' '2026-11-30T08:00:00Z'
    $null = Add-DongChoXuat -Dot $dotCu -Loai LE -LichSuId $cat.Id -ThucTe 295
    Assert-Equal (Get-HieuLuc)["LichSuCat:$($cat.Id)"] '295|False' 'Chi dot da duyet co hieu luc'
    Assert-B5 9705 '1000/295/1295' '1000/300/1300' 'B5 doc dot da duyet'
}

Invoke-Case 'B2_tien_do_tach_kien_thieu_khoi_cho_xuat' {
    # Cuon chan: ke hoach lay 2 cuon 100 m, da thuc hien ca 2 (chua xuat kho).
    $phieu = Add-NhomChan -SpId 9706 -MaBin 'W-9706/CH-01' -QuyCach 100 -SoCuon 10
    $kh = Add-KeHoach 'KH-W-9706' 9706 100 2
    $lay1 = Add-LayTheoKeHoach $phieu $kh
    $lay2 = Add-LayTheoKeHoach $phieu $kh
    # Cuon le: 2 doan, da cat 1 doan (chua xuat kho).
    $le = Add-CuonLeNhapThang 9706 'W-9706/LE-01' 1000
    $cat = Add-DoanCat $le $kh 300 -DaCat
    $null = Add-DoanCat $le $kh 200 -Nhom $cat.Nhom

    $ctx = Get-KeHoach 'KH-W-9706'
    $chan = @($ctx.Rows | Where-Object { $_.LoaiDong.ToString() -eq 'CuonChan' })[0]
    $leRow = @($ctx.Rows | Where-Object { $_.LoaiDong.ToString() -eq 'CuonLe' })[0]
    Assert-True ($null -ne $chan -and $null -ne $leRow) 'Ke hoach co dong cuon chan va cuon le'
    Assert-Equal "$($chan.SoKienYeuCau)/$($chan.SoKienDaThucHien)/$($chan.SoKienDaXuat)/$($chan.SoKienThieu)" '2/2/0/0' 'Chan chua kiem ke: hanh vi cu, khong kien thieu'
    Assert-Equal "$($leRow.SoKienYeuCau)/$($leRow.SoKienDaThucHien)/$($leRow.SoKienDaXuat)/$($leRow.SoKienThieu)" '2/1/0/0' 'Le chua kiem ke: hanh vi cu'
    $choCu = "$($script:S_Cho) 2"
    Assert-True ($chan.TienDoHienThi.EndsWith($choCu)) "Chan chua kiem ke: tien do cu [$($chan.TienDoHienThi)]"
    Assert-True (-not $chan.TienDoHienThi.Contains($script:S_Thieu)) 'Chan chua kiem ke: khong hien Thieu'

    $dot = Add-Dot 'KK-W-06' 'DA_DUYET_CO_LOI'
    $null = Add-DongChoXuat -Dot $dot -Loai CHAN -LichSuId $lay1 -ThucTe 1 -ApDung 'LOI_TON_0'
    $null = Add-DongChoXuat -Dot $dot -Loai CHAN -LichSuId $lay2 -ThucTe 1
    $null = Add-DongChoXuat -Dot $dot -Loai LE -LichSuId $cat.Id -KiemDem 'MAC_DINH_0'

    $ctx = Get-KeHoach 'KH-W-9706'
    $chan = @($ctx.Rows | Where-Object { $_.LoaiDong.ToString() -eq 'CuonChan' })[0]
    $leRow = @($ctx.Rows | Where-Object { $_.LoaiDong.ToString() -eq 'CuonLe' })[0]
    Assert-Equal "$($chan.SoKienYeuCau)/$($chan.SoKienDaThucHien)/$($chan.SoKienDaXuat)/$($chan.SoKienThieu)" '2/2/0/1' 'Chan: kien LOI_TON_0 la kien thieu, tien do lich su giu nguyen'
    Assert-Equal "$($leRow.SoKienYeuCau)/$($leRow.SoKienDaThucHien)/$($leRow.SoKienDaXuat)/$($leRow.SoKienThieu)" '2/1/0/1' 'Le: doan MAC_DINH_0 la kien thieu'
    Assert-True ($chan.TienDoHienThi.Contains("$($script:S_Cho) 1")) "Chan: phan Cho khong tinh kien thieu [$($chan.TienDoHienThi)]"
    Assert-True ($chan.TienDoHienThi.Contains("$($script:S_Thieu) 1")) "Chan: hien Thieu 1 [$($chan.TienDoHienThi)]"
    Assert-True ($leRow.TienDoHienThi.Contains("$($script:S_Cho) 0")) "Le: phan Cho = 0 [$($leRow.TienDoHienThi)]"
    Assert-True ($leRow.TienDoHienThi.Contains("$($script:S_Thieu) 1")) "Le: hien Thieu 1 [$($leRow.TienDoHienThi)]"
    # Kien da xac nhan xuat kho khong con la kien thieu (khong con cho xuat).
    Set-LayDaXuatB2 $lay1
    $ctx = Get-KeHoach 'KH-W-9706'
    $chan = @($ctx.Rows | Where-Object { $_.LoaiDong.ToString() -eq 'CuonChan' })[0]
    Assert-Equal $chan.SoKienThieu 0 'Kien da xuat kho khong tinh thieu'
    Assert-Equal (Invoke-Oracle "SELECT SoLuongCuonCanLay FROM KeHoachHangQuyCachCuonChan WHERE id=$($kh.QuyCach)") 2 'Doc tien do khong ghi DB (ke hoach)'
    Assert-Equal (Invoke-Oracle "SELECT COUNT(*) FROM LichSuLayCuon WHERE id IN ($lay1,$lay2)") 2 'Doc tien do khong ghi DB (lich su)'
}
