# Ho tro kiem thu Kiem ke kho (phan C# B1, B2, B5).
# Dot-source file nay: . (Join-Path $PSScriptRoot 'KiemKe.TestSupport.ps1') -TestAssemblyPath <exe>
# Chi dung DB tam (fixture ExecutionEdit.*.db trong thu muc TEMP). Moi id tao moi deu >= 9000 de khong dung seed.sql.
param([string]$TestAssemblyPath)
$ErrorActionPreference = 'Stop'

# Fixture ExecutionEdit can php tren PATH (lay thu muc ext); neu thieu thi them ban php cuc bo, khong sua file ho tro cu.
if (-not (Get-Command php -ErrorAction SilentlyContinue)) {
    $kkPhpDir = 'D:\php-8.4.25-Win32-vs17-x64'
    if (Test-Path -LiteralPath (Join-Path $kkPhpDir 'php.exe')) { $env:PATH = $kkPhpDir + ';' + $env:PATH }
}

. (Join-Path $PSScriptRoot 'ExecutionEdit.TestSupport.ps1') -TestAssemblyPath $TestAssemblyPath

function New-KKParam($cmd, [string]$name, $value) {
    $p = $cmd.CreateParameter(); $p.ParameterName = $name
    $p.Value = if ($null -eq $value) { [DBNull]::Value } else { $value }
    $null = $cmd.Parameters.Add($p)
}

# Chay mot cau SQL co tham so (hashtable ten -> gia tri), tra ve gia tri dau tien (DBNull -> $null).
function Invoke-KKScalar([string]$Sql, [hashtable]$Params = @{}) {
    $conn = [DG_TonKhoBTP_v02.Database.DB_Base]::OpenConnection()
    try {
        $cmd = $conn.CreateCommand()
        try {
            $cmd.CommandText = $Sql
            foreach ($k in $Params.Keys) { New-KKParam $cmd $k $Params[$k] }
            $v = $cmd.ExecuteScalar()
            if ($v -is [DBNull]) { return $null }
            return $v
        } finally { $cmd.Dispose() }
    } finally { $conn.Dispose() }
}

# Cau SQL doi chieu doc lap viet trong test: tra ve gia tri dau tien cua dong dau tien.
function Invoke-Oracle([string]$Sql) { return Invoke-KKScalar $Sql }

function Get-KKNextId([string]$Table) {
    return [long](Invoke-KKScalar "SELECT max(COALESCE(MAX(id),0)+1, 9000) FROM $Table")
}

function New-KiemKeFixture {
    $path = @(New-ExecutionEditFixture)[-1]
    # ConfigApp khong co trong fixture; cot theo handoff muc 2: id PK, Ten UNIQUE, GiaTri TEXT.
    Invoke-EESql 'CREATE TABLE IF NOT EXISTS ConfigApp(id INTEGER PRIMARY KEY, Ten TEXT UNIQUE, GiaTri TEXT);'
    Invoke-EESql ([IO.File]::ReadAllText((Join-Path $PSScriptRoot '../database/Migration_KiemKe_20261217.sql')))
    return $path
}

function Close-KiemKeFixture([string]$Path) { Close-ExecutionEditFixture $Path }

# Cot/bang ma B1 (NhapKho, CapNhatNhapKho, XoaMotDong, TaoTonDau, tim kiem) va DB_SanXuat can, khong co trong base-schema.
function Add-KiemKeB1Schema {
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
}

function Get-KKTpId([string]$MaBin) {
    return Invoke-KKScalar 'SELECT id FROM TTThanhPham WHERE MaBin=@m' @{ '@m' = $MaBin }
}

# Tao mot phieu nhap cuon chan (TTNhapKhoTP + mot TTCuonDay SoDau/SoCuoi NULL) cho Bin; Bin chua co thi tao TTThanhPham
# NhapKho=1, Temp=0. Tra ve id phieu TTNhapKhoTP.
function Add-NhomChan {
    param(
        [Parameter(Mandatory = $true)][long]$SpId,
        [Parameter(Mandatory = $true)][string]$MaBin,
        [Parameter(Mandatory = $true)][long]$QuyCach,
        [Parameter(Mandatory = $true)][long]$SoCuon,
        [ValidateSet('SAN_XUAT', 'TON_DAU')][string]$Loai = 'SAN_XUAT',
        [string]$Ngay = '2026-12-01'
    )
    $null = Invoke-KKScalar 'INSERT OR IGNORE INTO DanhSachMaSP(id,Ten,Ma) VALUES(@id,@ten,@ma)' @{
        '@id' = $SpId; '@ten' = "SP kiem ke $SpId"; '@ma' = "KK-SP-$SpId" }
    $tpId = Get-KKTpId $MaBin
    if ($null -eq $tpId) {
        $tpId = Get-KKNextId 'TTThanhPham'
        $null = Invoke-KKScalar 'INSERT INTO TTThanhPham(id,DanhSachSP_ID,MaBin,NhapKho,Temp,Active) VALUES(@id,@sp,@m,1,0,1)' @{
            '@id' = $tpId; '@sp' = $SpId; '@m' = $MaBin }
    } else {
        $spCu = [long](Invoke-KKScalar 'SELECT DanhSachSP_ID FROM TTThanhPham WHERE id=@id' @{ '@id' = $tpId })
        if ($spCu -ne $SpId) { throw "Add-NhomChan: Bin $MaBin da thuoc SP $spCu" }
    }
    $nkId = Get-KKNextId 'TTNhapKhoTP'
    $null = Invoke-KKScalar @'
INSERT INTO TTNhapKhoTP(id,TTThanhPham_ID,NgayNhapKho,DateInsert,TenSP,TongChieuDai,GhiChu,NguoiLam,LoaiNhapKho)
VALUES(@id,@tp,@ngay,@ngay,@ten,@tong,'','qa',@loai)
'@ @{ '@id' = $nkId; '@tp' = [long]$tpId; '@ngay' = $Ngay; '@ten' = "SP kiem ke $SpId"; '@tong' = $SoCuon * $QuyCach; '@loai' = $Loai }
    $cdId = Get-KKNextId 'TTCuonDay'
    $null = Invoke-KKScalar 'INSERT INTO TTCuonDay(id,ThongTinNhapKho_ID,SoCuon,ChieuDai_1cuon,SoDau,SoCuoi,Ngay,DateInsert) VALUES(@id,@nk,@sc,@qc,NULL,NULL,@ngay,@ngay)' @{
        '@id' = $cdId; '@nk' = $nkId; '@sc' = $SoCuon; '@qc' = $QuyCach; '@ngay' = $Ngay }
    return $nkId
}

# Tao phieu dieu chinh KIEM_KE cuon chan (so cuon co dau) gan vao TTThanhPham; tao dot KiemKeKho (theo MaDot) va mot dong
# KiemKeKhoChiTiet moi khi can. TongChieuDai = SoCuon x QuyCach. Tra ve id phieu TTNhapKhoTP.
function Add-PhieuKiemKe {
    param(
        [Parameter(Mandatory = $true)][long]$TtThanhPhamId,
        [Parameter(Mandatory = $true)][long]$QuyCach,
        [Parameter(Mandatory = $true)][long]$SoCuon,
        [string]$MaDot = 'KK-TEST-01',
        [string]$Ngay = '2026-12-15'
    )
    $dotId = Invoke-KKScalar 'SELECT id FROM KiemKeKho WHERE MaDot=@d' @{ '@d' = $MaDot }
    if ($null -eq $dotId) {
        $dotId = Get-KKNextId 'KiemKeKho'
        $null = Invoke-KKScalar @'
INSERT INTO KiemKeKho(id,MaDot,NgayKiemKe,TrangThai,ThoiGianDuyet,NguoiTao_ID,NguoiDuyet_ID,NguoiTao,NguoiDuyet)
VALUES(@id,@d,@ngay,'DA_DUYET',@ngay,2,2,'editor','editor')
'@ @{ '@id' = $dotId; '@d' = $MaDot; '@ngay' = $Ngay }
    }
    $tp = Invoke-KKScalar 'SELECT DanhSachSP_ID || char(31) || COALESCE(MaBin,'''') FROM TTThanhPham WHERE id=@id' @{ '@id' = $TtThanhPhamId }
    if ($null -eq $tp) { throw "Add-PhieuKiemKe: khong co TTThanhPham $TtThanhPhamId" }
    $spId = [long]($tp.Split([char]31)[0]); $maBin = $tp.Split([char]31)[1]
    $ctId = Get-KKNextId 'KiemKeKhoChiTiet'
    $null = Invoke-KKScalar @'
INSERT INTO KiemKeKhoChiTiet(id,KiemKeKho_ID,LoaiDoiTuong,KhoaDoiTuong,DanhSachSP_ID,TTThanhPham_ID,MaBin,QuyCach,
    TrangThaiKiemDem,CachKiemDem,TrangThaiApDung,ThoiGianApDung)
VALUES(@id,@dot,'CUON_CHAN',@khoa,@sp,@tp,@bin,@qc,'DA_KIEM','NHAP_SO_LUONG','DA_AP_DUNG',@ngay)
'@ @{ '@id' = $ctId; '@dot' = [long]$dotId; '@khoa' = "CHAN:${TtThanhPhamId}:${QuyCach}:${ctId}"; '@sp' = $spId; '@tp' = $TtThanhPhamId;
       '@bin' = $maBin; '@qc' = $QuyCach; '@ngay' = $Ngay }
    $nkId = Get-KKNextId 'TTNhapKhoTP'
    $null = Invoke-KKScalar @'
INSERT INTO TTNhapKhoTP(id,TTThanhPham_ID,NgayNhapKho,DateInsert,TenSP,TongChieuDai,GhiChu,NguoiLam,
    LoaiNhapKho,KiemKeKho_ID,KiemKeKhoChiTiet_ID,MaLanXuLy)
VALUES(@id,@tp,@ngay,@ngay,@ten,@tong,'Dieu chinh kiem ke','qa','KIEM_KE',@dot,@ct,'LAN-1')
'@ @{ '@id' = $nkId; '@tp' = $TtThanhPhamId; '@ngay' = $Ngay; '@ten' = "SP kiem ke $spId"; '@tong' = $SoCuon * $QuyCach;
       '@dot' = [long]$dotId; '@ct' = $ctId }
    $cdId = Get-KKNextId 'TTCuonDay'
    $null = Invoke-KKScalar 'INSERT INTO TTCuonDay(id,ThongTinNhapKho_ID,SoCuon,ChieuDai_1cuon,SoDau,SoCuoi,Ngay,DateInsert) VALUES(@id,@nk,@sc,@qc,NULL,NULL,@ngay,@ngay)' @{
        '@id' = $cdId; '@nk' = $nkId; '@sc' = $SoCuon; '@qc' = $QuyCach; '@ngay' = $Ngay }
    return $nkId
}

function Set-KiemKeFlag([bool]$Bat = $true) {
    $giaTri = if ($Bat) { 'true' } else { 'false' }
    $null = Invoke-KKScalar 'INSERT INTO ConfigApp(Ten,GiaTri) VALUES(''KiemKeKho'',@v) ON CONFLICT(Ten) DO UPDATE SET GiaTri=excluded.GiaTri' @{ '@v' = $giaTri }
}

function Get-KKCuonDayId([long]$PhieuId) {
    return [long](Invoke-KKScalar 'SELECT MIN(id) FROM TTCuonDay WHERE ThongTinNhapKho_ID=@nk' @{ '@nk' = $PhieuId })
}

# Ke hoach/hang rieng cho SP (id >= 9000) de gan lich su lay nguyen / cat.
function Get-KKKeHoachHang([long]$SpId) {
    $hang = Invoke-KKScalar 'SELECT id FROM KeHoachHang WHERE KeHoach_ID>=9000 AND DanhSachMaSP_ID=@sp' @{ '@sp' = $SpId }
    if ($null -ne $hang) { return [long]$hang }
    $khId = Get-KKNextId 'KeHoach'
    $null = Invoke-KKScalar 'INSERT INTO KeHoach(id,MaKeHoach,NgayKeHoach,Users_id) VALUES(@id,@ma,''2026-12-10'',1)' @{ '@id' = $khId; '@ma' = "KH-KK-$khId" }
    $hang = Get-KKNextId 'KeHoachHang'
    $null = Invoke-KKScalar 'INSERT INTO KeHoachHang(id,KeHoach_ID,DanhSachMaSP_ID,SoLuongCuonCanLay) VALUES(@id,@kh,@sp,0)' @{ '@id' = $hang; '@kh' = $khId; '@sp' = $SpId }
    return [long]$hang
}

# Lich su lay nguyen SoLuong cuon tu nguon chan cua phieu.
function Add-LayNguyen([long]$PhieuId, [long]$SoLuong) {
    $cdId = Get-KKCuonDayId $PhieuId
    $sp = [long](Invoke-KKScalar 'SELECT tp.DanhSachSP_ID FROM TTNhapKhoTP nk JOIN TTThanhPham tp ON tp.id=nk.TTThanhPham_ID WHERE nk.id=@nk' @{ '@nk' = $PhieuId })
    $hang = Get-KKKeHoachHang $sp
    $id = Get-KKNextId 'LichSuLayCuon'
    $null = Invoke-KKScalar 'INSERT INTO LichSuLayCuon(id,KeHoachHang_ID,TTCuonDay_ID,SoLuong,NguoiThucHien) VALUES(@id,@h,@cd,@sl,''qa'')' @{
        '@id' = $id; '@h' = $hang; '@cd' = $cdId; '@sl' = $SoLuong }
    return $id
}

# Mot cuon le (TonCuonLe) lien ket nguon chan cua phieu; -CoLichSu them LichSuCat LoaiNguon='CUON_CHAN' (chuyen le hop le).
# -TtThanhPhamId (khac 0) ghi de TTThanhPham_ID cua reel de dung du lieu lineage hong (reel lech TTThanhPham voi nguon).
function Add-ChuyenLe([long]$PhieuId, [switch]$CoLichSu, [long]$TtThanhPhamId = 0) {
    $cdId = Get-KKCuonDayId $PhieuId
    $row = Invoke-KKScalar 'SELECT nk.TTThanhPham_ID || char(31) || cd.ChieuDai_1cuon || char(31) || tp.DanhSachSP_ID FROM TTCuonDay cd JOIN TTNhapKhoTP nk ON nk.id=cd.ThongTinNhapKho_ID JOIN TTThanhPham tp ON tp.id=nk.TTThanhPham_ID WHERE cd.id=@cd' @{ '@cd' = $cdId }
    $parts = $row.Split([char]31); $tpId = [long]$parts[0]; $quyCach = [long]$parts[1]; $sp = [long]$parts[2]
    if ($TtThanhPhamId -ne 0) { $tpId = $TtThanhPhamId }
    $leId = Get-KKNextId 'TonCuonLe'
    $null = Invoke-KKScalar 'INSERT INTO TonCuonLe(id,MaCuon,TTThanhPham_ID,TTCuonDay_ID,SoDau,SoCuoi) VALUES(@id,@ma,@tp,@cd,0,@qc)' @{
        '@id' = $leId; '@ma' = "KK-LE-$leId"; '@tp' = $tpId; '@cd' = $cdId; '@qc' = $quyCach - 1 }
    if ($CoLichSu) {
        $hang = Get-KKKeHoachHang $sp
        $nhomId = Get-KKNextId 'KeHoachCatNhom'
        $null = Invoke-KKScalar 'INSERT INTO KeHoachCatNhom(id,KeHoachHang_ID,TonCuonLe_ID) VALUES(@id,@h,@le)' @{ '@id' = $nhomId; '@h' = $hang; '@le' = $leId }
        $ctId = Get-KKNextId 'KeHoachCatChiTiet'
        $null = Invoke-KKScalar 'INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(@id,@n,1)' @{ '@id' = $ctId; '@n' = $nhomId }
        $lcId = Get-KKNextId 'LichSuCat'
        $null = Invoke-KKScalar @'
INSERT INTO LichSuCat(id,KeHoachCatChiTiet_ID,TonCuonLe_ID,LoaiNguon,ChieuDaiCat,SoDauTruoc,SoCuoiTruoc,SoDauCat,SoCuoiCat,
    SoDauSau,SoCuoiSau,HeSoChieu,MaQuetThucTe,NguoiThucHien)
VALUES(@id,@ct,@le,'CUON_CHAN',1,0,@qc,0,1,0,@qc1,1,@qr,'qa')
'@ @{ '@id' = $lcId; '@ct' = $ctId; '@le' = $leId; '@qc' = $quyCach; '@qc1' = $quyCach - 1; '@qr' = "QR-KK-$leId" }
    }
    return $leId
}
