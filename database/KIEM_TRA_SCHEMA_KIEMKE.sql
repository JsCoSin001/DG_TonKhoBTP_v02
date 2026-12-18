-- Chỉ đọc; chạy TRƯỚC và SAU Migration_KiemKe_20261217.sql (trên bản sao).
-- Trả một giá trị "<đã có>/<cần>" (N=12: 2 bảng + 4 cột TTNhapKhoTP + 2 trigger + 4 chỉ mục, đối chiếu theo tên).
--   0/12      -> áp Migration_KiemKe_20261217.sql.
--   1..11/12  -> DỪNG, chẩn đoán trạng thái dở dang, không áp.
--   12/12     -> đã áp: chạy thêm PRAGMA foreign_key_check; và PRAGMA integrity_check; để xác minh.
SELECT (
    (SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name IN ('KiemKeKho','KiemKeKhoChiTiet'))
  + (SELECT COUNT(*) FROM pragma_table_info('TTNhapKhoTP')
       WHERE name IN ('LoaiNhapKho','KiemKeKho_ID','KiemKeKhoChiTiet_ID','MaLanXuLy'))
  + (SELECT COUNT(*) FROM sqlite_master WHERE type = 'trigger'
       AND name IN ('TR_KK_Receipt_INSERT','TR_KK_Receipt_UPDATE'))
  + (SELECT COUNT(*) FROM sqlite_master WHERE type = 'index'
       AND name IN ('UX_KK_Receipt','IX_KK_Nhap_TP','IX_KK_Cuon_Nhap','IX_KK_Detail_Status'))
) || '/12' AS kiemke_schema;
