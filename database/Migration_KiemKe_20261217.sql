-- Migration cấu trúc Kiểm kê kho (phần C# B1, B2, B5) - 2026-12-17.
-- Spec: docs/superpowers/specs/2026-12-17-kiem-ke-csharp-b1-b2-b5-design.md mục 6.1;
-- DDL hai bảng theo handoff FINAL 2026-12-16 mục 7.1 và 7.2.
--
-- CHỈ ÁP LÊN BẢN SAO của database. KHÔNG áp lên database production.
-- Bước kiểm tra trước: chạy database/KIEM_TRA_SCHEMA_KIEMKE.sql (một câu SELECT trả "<đã có>/<cần>").
--   0/N      -> áp file này (fail-on-error; BEGIN IMMEDIATE ... COMMIT, lỗi bất kỳ thì ROLLBACK, DB không đổi).
--   1..N-1/N -> DỪNG, chẩn đoán trạng thái dở dang, không áp.
--   N/N      -> đã áp: chỉ xác minh (PRAGMA foreign_key_check, PRAGMA integrity_check), không áp lại.
-- Áp lần hai sẽ báo lỗi (bảng/cột đã tồn tại) và tự quay lui.
-- Chạy bằng công cụ dừng khi gặp lỗi đầu tiên (sqlite3 CLI với .bail on, hoặc script có kiểm lỗi từng lệnh);
-- nếu công cụ không dừng khi lỗi thì phải ROLLBACK thủ công.
--
-- CẢNH BÁO: bản sao còn dữ liệu cũ (B1-B5 trước đợt này) sẽ mang LoaiNhapKho='SAN_XUAT' mặc định cho mọi phiếu cũ,
-- kể cả phiếu tồn đầu. Nhãn này KHÔNG đáng tin với dữ liệu cũ; chỉ dùng bản sao đó để kiểm thử. Việc xóa dữ liệu cũ
-- do chủ dự án chỉ định/cho phép từng lần, trên bản sao.
--
-- Không đụng: B2DieuChinhLanLuu / B2DieuChinhSuKien / B2DieuChinhKetQua / B3PhienBanDuLieu và trigger của chúng.
-- Không dựng lại bảng nào: chỉ CREATE TABLE mới và ALTER TABLE ... ADD COLUMN.
-- Chỉ mục TTNhapKhoTP(TTThanhPham_ID): nếu bản sao đã có chỉ mục tương đương tên khác thì chỉ mục mới là bản trùng
-- vô hại (SQLite không cho DDL có điều kiện); xóa dòng IX_KK_Nhap_TP khỏi file này nếu muốn tránh trùng.
BEGIN IMMEDIATE;

-- 1. Đợt kiểm kê (handoff 7.1).
CREATE TABLE KiemKeKho(
    id INTEGER PRIMARY KEY,
    MaDot TEXT NOT NULL UNIQUE,
    NgayKiemKe TEXT NOT NULL,
    TrangThai TEXT NOT NULL DEFAULT 'DANG_KIEM_KE'
        CHECK (TrangThai IN ('DANG_KIEM_KE','DA_XAC_NHAN','DA_DUYET','DA_DUYET_CO_LOI','HUY')),
    ThoiGianBatDau TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
    ThoiGianXacNhan TEXT NULL,
    ThoiGianDuyet TEXT NULL,
    NguoiTao_ID INTEGER NOT NULL,
    NguoiDuyet_ID INTEGER NULL,
    NguoiTao TEXT NOT NULL,
    NguoiDuyet TEXT NULL,
    GhiChu TEXT NULL,
    PhienBan INTEGER NOT NULL DEFAULT 0
);

-- 2. Chi tiết đợt kiểm kê (handoff 7.2). Khóa ngoài RESTRICT: không xóa đợt còn dòng chi tiết.
CREATE TABLE KiemKeKhoChiTiet(
    id INTEGER PRIMARY KEY,
    KiemKeKho_ID INTEGER NOT NULL REFERENCES KiemKeKho(id) ON DELETE RESTRICT,
    LoaiDoiTuong TEXT NOT NULL
        CHECK (LoaiDoiTuong IN ('CUON_CHAN','CUON_LE','CHO_XUAT_CHAN','CHO_XUAT_LE','CHUA_DINH_DANH')),
    KhoaDoiTuong TEXT NOT NULL,
    DanhSachSP_ID INTEGER NULL,
    TTThanhPham_ID INTEGER NULL,
    TTCuonDay_ID INTEGER NULL,
    TonCuonLe_ID INTEGER NULL,
    LichSuCat_ID INTEGER NULL,
    LichSuLayCuon_ID INTEGER NULL,
    Lot TEXT NULL,
    MaBin TEXT NULL,
    MaCuon TEXT NULL,
    MaSP TEXT NULL,
    TenSP TEXT NULL,
    QuyCach INTEGER NULL,
    SoLuongHeThong INTEGER NULL,
    SoDauHeThong INTEGER NULL,
    SoCuoiHeThong INTEGER NULL,
    ChieuDaiHeThong INTEGER NULL,
    TrangThaiHeThong TEXT NULL,
    SoLuongThucTe INTEGER NULL
        CHECK (SoLuongThucTe IS NULL OR (typeof(SoLuongThucTe)='integer' AND SoLuongThucTe BETWEEN 0 AND 2147483647)),
    SoDauThucTe INTEGER NULL
        CHECK (SoDauThucTe IS NULL OR (typeof(SoDauThucTe)='integer' AND SoDauThucTe BETWEEN 0 AND 2147483647)),
    SoCuoiThucTe INTEGER NULL
        CHECK (SoCuoiThucTe IS NULL OR (typeof(SoCuoiThucTe)='integer' AND SoCuoiThucTe BETWEEN 0 AND 2147483647)),
    ChieuDaiThucTe INTEGER NULL
        CHECK (ChieuDaiThucTe IS NULL OR (typeof(ChieuDaiThucTe)='integer' AND ChieuDaiThucTe BETWEEN 0 AND 2147483647)),
    HeSoChieu INTEGER NULL CHECK (HeSoChieu IN (-1,1)),
    TrangThaiKiemDem TEXT NOT NULL DEFAULT 'CHUA_KIEM'
        CHECK (TrangThaiKiemDem IN ('CHUA_KIEM','DA_KIEM','MAC_DINH_0')),
    CachKiemDem TEXT NULL
        CHECK (CachKiemDem IN ('QUET_LAN_LUOT','NHAP_SO_LUONG','HIEU_CHINH_MOC')),
    QrDaQuetJson TEXT NOT NULL DEFAULT '[]',
    DuLieuNguonJson TEXT NOT NULL DEFAULT '{}',
    CanhBaoJson TEXT NOT NULL DEFAULT '[]',
    TrangThaiApDung TEXT NOT NULL DEFAULT 'CHO_DUYET'
        CHECK (TrangThaiApDung IN ('CHO_DUYET','DA_AP_DUNG','LOI_TON_0')),
    MaLoi TEXT NULL,
    NoiDungLoi TEXT NULL,
    NguoiKiemKe_ID INTEGER NULL,
    NguoiKiemKe TEXT NULL,
    ThoiGianKiemKe TEXT NULL,
    ThoiGianApDung TEXT NULL,
    GhiChu TEXT NULL,
    PhienBan INTEGER NOT NULL DEFAULT 0,
    UNIQUE (KiemKeKho_ID, KhoaDoiTuong)
);

-- 3. TTNhapKhoTP: loại phiếu + liên kết kiểm kê. Phiếu cũ nhận 'SAN_XUAT' (xem cảnh báo đầu file).
ALTER TABLE TTNhapKhoTP ADD COLUMN LoaiNhapKho TEXT NOT NULL DEFAULT 'SAN_XUAT'
    CHECK (LoaiNhapKho IN ('SAN_XUAT','TON_DAU','KIEM_KE'));
ALTER TABLE TTNhapKhoTP ADD COLUMN KiemKeKho_ID INTEGER NULL REFERENCES KiemKeKho(id);
ALTER TABLE TTNhapKhoTP ADD COLUMN KiemKeKhoChiTiet_ID INTEGER NULL REFERENCES KiemKeKhoChiTiet(id);
ALTER TABLE TTNhapKhoTP ADD COLUMN MaLanXuLy TEXT NULL;

-- Phiếu KIEM_KE bắt buộc đủ ba cột liên kết và dòng chi tiết phải thuộc đúng đợt (ALTER không thêm được CHECK nhiều cột).
CREATE TRIGGER TR_KK_Receipt_INSERT BEFORE INSERT ON TTNhapKhoTP
WHEN NEW.LoaiNhapKho = 'KIEM_KE' AND (
        NEW.KiemKeKho_ID IS NULL OR NEW.KiemKeKhoChiTiet_ID IS NULL OR NEW.MaLanXuLy IS NULL
        OR NOT EXISTS (SELECT 1 FROM KiemKeKhoChiTiet
                       WHERE id = NEW.KiemKeKhoChiTiet_ID AND KiemKeKho_ID = NEW.KiemKeKho_ID))
BEGIN
    SELECT RAISE(ABORT, 'KK_RECEIPT_LINK');
END;

CREATE TRIGGER TR_KK_Receipt_UPDATE BEFORE UPDATE ON TTNhapKhoTP
WHEN NEW.LoaiNhapKho = 'KIEM_KE' AND (
        NEW.KiemKeKho_ID IS NULL OR NEW.KiemKeKhoChiTiet_ID IS NULL OR NEW.MaLanXuLy IS NULL
        OR NOT EXISTS (SELECT 1 FROM KiemKeKhoChiTiet
                       WHERE id = NEW.KiemKeKhoChiTiet_ID AND KiemKeKho_ID = NEW.KiemKeKho_ID))
BEGIN
    SELECT RAISE(ABORT, 'KK_RECEIPT_LINK');
END;

-- Mỗi (dòng chi tiết, lần xử lý) chỉ có một phiếu KIEM_KE; phiếu loại khác không bị ràng buộc.
CREATE UNIQUE INDEX UX_KK_Receipt ON TTNhapKhoTP(KiemKeKhoChiTiet_ID, MaLanXuLy)
    WHERE LoaiNhapKho = 'KIEM_KE';

-- 4. Chỉ mục phục vụ truy vấn tồn có dấu và tiến độ đợt.
CREATE INDEX IX_KK_Nhap_TP ON TTNhapKhoTP(TTThanhPham_ID);
CREATE INDEX IX_KK_Detail_Status ON KiemKeKhoChiTiet(KiemKeKho_ID, TrangThaiApDung);

-- 5. Cờ kiểm kê (TEXT 'true'/'false'; chỉ ẩn/hiện UI). Không ghi đè nếu đã có dòng.
INSERT OR IGNORE INTO ConfigApp(Ten, GiaTri)
SELECT 'KiemKeKho', 'false'
WHERE NOT EXISTS (SELECT 1 FROM ConfigApp WHERE Ten = 'KiemKeKho');

CREATE INDEX IX_KK_Cuon_Nhap ON TTCuonDay(ThongTinNhapKho_ID, ChieuDai_1cuon);

COMMIT;
