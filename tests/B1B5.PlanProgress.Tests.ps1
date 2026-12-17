param([string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" $TestAssemblyPath

$type=$script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.XuatKho.LapKeHoachCatDay_DB',$true)
$read=$type.GetMethod('LayKeHoachTheoMa')
$path=$null
try {
    $path=New-ExecutionEditFixture
    # B2 doc ton co dau (TonKhoCoDau, dot kiem ke 2026-12-17) can cot LoaiNhapKho: ap migration kiem ke cho fixture.
    Invoke-EESql 'CREATE TABLE IF NOT EXISTS ConfigApp(id INTEGER PRIMARY KEY, Ten TEXT UNIQUE, GiaTri TEXT);'
    Invoke-EESql ([IO.File]::ReadAllText((Join-Path $PSScriptRoot '../database/Migration_KiemKe_20261217.sql')))
    Invoke-EESql @'
INSERT INTO DanhSachMaSP(id,Ten,Ma) VALUES(2,'Product B','QA-B');
INSERT INTO TTThanhPham(id,DanhSachSP_ID,MaBin) VALUES(11,2,'QA-B-LOT');
INSERT INTO TTNhapKhoTP(id,TTThanhPham_ID) VALUES(21,11);
INSERT INTO TTCuonDay(id,ThongTinNhapKho_ID,SoCuon,ChieuDai_1cuon,SoDau,SoCuoi) VALUES(32,21,1,500,0,500);
INSERT INTO TonCuonLe(id,MaCuon,TTThanhPham_ID,TTCuonDay_ID,SoDau,SoCuoi) VALUES(92,'QA-B-LOT',11,32,0,210);
UPDATE TonCuonLe SET SoCuoi=600 WHERE id=70;
INSERT INTO KeHoach(id,MaKeHoach,Users_id) VALUES(2,'QA-FIVE',1);
INSERT INTO KeHoachHang(id,KeHoach_ID,DanhSachMaSP_ID) VALUES(41,2,1),(42,2,2);
INSERT INTO KeHoachCatNhom(id,KeHoachHang_ID,TonCuonLe_ID) VALUES(70,41,70),(71,42,92);
INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES
 (100,70,100),(101,70,100),(102,71,100),(103,71,100),(104,71,100);
INSERT INTO LichSuCat(KeHoachCatChiTiet_ID,TonCuonLe_ID,LoaiNguon,ChieuDaiCat,SoDauTruoc,SoCuoiTruoc,SoDauCat,SoCuoiCat,SoDauSau,SoCuoiSau,HeSoChieu,MaQuetThucTe,NguoiThucHien,FlgXuatKho,NguoiXacNhanXuat,ThoiGianXuatKho) VALUES
 (100,70,'CUON_LE',80,0,800,800,720,0,720,1,'LE-001','worker',1,'editor','2026-12-12T00:00:00Z'),
 (101,70,'CUON_LE',120,0,720,720,600,0,600,1,'LE-001','worker',1,'editor','2026-12-12T00:00:00Z'),
 (102,92,'CUON_LE',95,0,500,500,405,0,405,1,'QA-B-LOT','worker',1,'editor','2026-12-12T00:00:00Z'),
 (103,92,'CUON_LE',105,0,405,405,300,0,300,1,'QA-B-LOT','worker',1,'editor','2026-12-12T00:00:00Z'),
 (104,92,'CUON_LE',90,0,300,300,210,0,210,1,'QA-B-LOT','worker',1,'editor','2026-12-12T00:00:00Z');
'@
    $context=$read.Invoke($null,@('QA-FIVE'))
    Assert-EE ($context.HoanThanh -and $context.SoKienYeuCau -eq 5 -and $context.SoKienDaXuat -eq 5) 'Five correct pieces complete a plan even when actual lengths differ'
    Assert-EE ((Get-EEScalar 'SELECT SUM(ChieuDaiCat) FROM LichSuCat') -eq 490) 'Fixture exports 490 actual meters against 500 planned'
    Invoke-EESql 'UPDATE LichSuCat SET TonCuonLe_ID=70 WHERE KeHoachCatChiTiet_ID=104'
    $context=$read.Invoke($null,@('QA-FIVE'))
    Assert-EE (-not $context.HoanThanh -and $context.SoKienDaXuat -eq 4 -and $context.SoKienDaThucHien -eq 4) 'Three A and two B cannot satisfy a plan for two A and three B'
    Assert-EE ((Get-EEScalar 'SELECT COUNT(*) FROM LichSuCat WHERE FlgXuatKho=1') -eq 5) 'Invalid distribution still has five flagged rows'
    Write-Output 'PASS: exact 5-item completion with length variance, and wrong 3A/2B distribution remains incomplete'
} finally {Close-ExecutionEditFixture $path}
