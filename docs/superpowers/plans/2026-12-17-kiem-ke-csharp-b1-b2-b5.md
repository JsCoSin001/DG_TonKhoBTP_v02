# Tương thích Kiểm kê kho — phần C# (B1, B2, B5) — Kế hoạch triển khai

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Làm cho B1 (nhập kho), B2 (lập kế hoạch cắt dây), B5 (báo cáo tồn kho thành phẩm) hiểu phiếu điều chỉnh có dấu `KIEM_KE`, bảo vệ phiếu/nhóm đã kiểm kê ở tầng ghi, và đọc cờ `KiemKeKho` để vô hiệu hóa giao diện khi đang kiểm kê.

**Architecture:** Theo tầng (phương án P2): migration trên bản sao → một lớp tĩnh duy nhất `TonKhoCoDau` định nghĩa tồn có dấu theo nhóm (SP + Lot + quy cách) → B1, B2, B5 đều gọi lớp đó → cờ chỉ ở giao diện → xóa đường báo cáo cũ → chạy lại toàn bộ kiểm thử. Không thêm tầng kiến trúc mới.

**Tech Stack:** C# 8 / .NET Framework 4.8 (`Nullable` bật), WinForms, `System.Data.SQLite`, SQLite; kiểm thử là script PowerShell 5.1 nạp `DG_TonKhoBTP_v02.exe` đã build + Python 3 (`sqlite3`) cho SQL.

**Spec:** `docs/superpowers/specs/2026-12-17-kiem-ke-csharp-b1-b2-b5-design.md` (chủ nghiệp vụ duyệt 17/12/2026). Handoff gốc: `C:\Users\NK-Group\Desktop\New folder\HANDOFF_KiemKeKho_Android_FINAL_2026-12-16_B1-B5.md` và phụ lục cùng thư mục (mục 5 công thức, 7.1–7.2 DDL hai bảng kiểm kê). Executor đọc cả hai.

## Global Constraints

- Không chạy ứng dụng hoặc kiểm thử với database production (`Settings.URL`). Chỉ dùng bản sao / fixture tạm. Không commit file `.db`. Không xóa dữ liệu của chủ dự án; xóa dữ liệu cũ B1–B5 chỉ khi chủ dự án chỉ định bản sao.
- Không sửa file `.Designer.cs` và `.resx`. Bốn file đang có thay đổi chưa commit của chủ dự án: `MainForm.cs`, `UC_KeHoach.Designer.cs`, `UC_KeHoach.resx`, `UC_BCTonKho.Designer.cs`. Với `MainForm.cs` chỉ chèn tối thiểu (Task 9), không định dạng lại.
- File mã UTF-8 **có BOM**; chú thích và chữ giao diện bằng tiếng Việt. Mở kết nối bằng `DB_Base.OpenConnection()`.
- `.csproj` kiểu cũ: file `.cs` mới phải thêm dòng `<Compile Include=... />` trong `DG_TonKhoBTP_v02/DG_TonKhoBTP_v02.csproj`.
- Cờ `KiemKeKho` **không xuất hiện** trong bất kỳ hàm nào của `*_DB.cs` (chỉ ở UI). Không khóa phiên đang mở.
- Phạm vi: chỉ C#. Không Android, không Laravel, không B3/B4 (ngoài việc không làm hỏng), không KK1–KK5, không mở rộng ba bảng `B2DieuChinh*`/`B3PhienBanDuLieu`.
- Build: Developer PowerShell, `msbuild DG_TonKhoBTP_v02.sln /p:Configuration=Debug /restore`. Chạy một test: `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\<tên>.ps1`. Pass = exit 0 và in `PASS`.
- Commit: chỉ khi chủ dự án cho phép; luôn `git add -- <đường dẫn cụ thể>`, không `git add -A`. Thông điệp commit kết thúc bằng dòng `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`.
- Các quyết định giữ nguyên từ spec: tồn chẵn nhóm `R = SUM(SoCuon có dấu) − SUM(LichSuLayCuon.SoLuong) − COUNT(DISTINCT TonCuonLe_ID chuyển từ CUON_CHAN)`, không lọc `SoCuon>0`, không kẹp 0 từng nguồn; `khả dụng = max(0, thực tế − đặt trước)`; `thiếu = max(0, đặt trước − thực tế)`; lẻ `abs(SoCuoi−SoDau)`; thông báo cờ đúng chữ "Chức năng bị vô hiệu hoá do đang kiểm kê kho" qua `FrmWaiting.ShowGifAlert`.

**Quyết định của người lập kế hoạch (chủ dự án có thể sửa, nêu ở phần bàn giao):**
- Khóa Lot = đoạn "mã tra cứu" của `MaBin` (logic có sẵn ở `NhapKho_DB.LayMaQrCuonChanTonDau`: giữa dấu `-` cuối cùng đứng trước dấu `/` đầu tiên và dấu `/`); `MaBin` không có dạng này thì khóa Lot = toàn bộ `MaBin` đã cắt khoảng trắng.
- Tồn pool B2 / dòng gộp Excel B5 = **tổng có dấu** của các nhóm Lot (nhóm âm làm giảm pool, kèm cảnh báo; không nhóm nào "bù" nhóm khác). Nhóm "mâu thuẫn chuyển lẻ" không công bố số: pool coi khả dụng = 0 và báo mâu thuẫn.

## Review Focus

Các tình huống spec ngầm đòi nhưng không nêu thành ca nghiệm thu; mỗi dòng có test ở task sở hữu:
1. Bộ lọc "ẩn nhóm hết tồn" của B5 làm dòng KIEM_KE âm biến mất → chi tiết cộng lại ≠ tổng (Task 6).
2. `MaBin` không theo dạng `X-mã/..` (vd `LOT-A`, rỗng, không có dấu `-` trước `/`) vẫn ra khóa Lot xác định, không ném lỗi (Task 2).
3. Đổi `MaBin`/sản phẩm của `TTThanhPham` qua đường ngoài B1 (`DB_SanXuat.cs`) làm lệch nhóm đã kiểm kê (Task 3).
4. Giá trị cờ lạ: `TRUE`, ` true `, `True`, rỗng, `yes`, `1`, thiếu dòng → chỉ `true` (không phân biệt hoa thường, bỏ khoảng trắng) mới chặn; lỗi DB không bị nuốt (Task 9).
5. Nhóm đang âm: sửa **giảm** kế hoạch vẫn lưu được, **tăng** cam kết bị chặn, và kế hoạch cũ đang thiếu không bị tự sửa/hủy (Task 5).
6. Phiếu thường mới hơn phiếu KIEM_KE (cùng nhóm) vẫn sửa/xóa được, và xóa nó không làm lệch tồn kiểm kê (Task 3).

---

### Task 1: Migration cấu trúc kiểm kê (trên bản sao)

**Files:**
- Create: `database/Migration_KiemKe_20261217.sql`, `database/KIEM_TRA_SCHEMA_KIEMKE.sql`
- Create: `tests/test_kiemke_migration.py`
- Modify: `tools/Run-B1B5-QA.ps1` (thêm `test_kiemke_migration.py` vào danh sách test Python)

**Interfaces:**
- Produces (cho mọi task sau): bảng `KiemKeKho`, `KiemKeKhoChiTiet` đúng handoff 7.1/7.2; cột `TTNhapKhoTP.LoaiNhapKho TEXT NOT NULL DEFAULT 'SAN_XUAT' CHECK IN ('SAN_XUAT','TON_DAU','KIEM_KE')`, `KiemKeKho_ID`, `KiemKeKhoChiTiet_ID` (INTEGER NULL, FK), `MaLanXuLy TEXT NULL`; dòng `ConfigApp(Ten='KiemKeKho', GiaTri='false')`.

- [ ] **Step 1: Đọc schema thật (chỉ đọc).** Lấy DDL `ConfigApp` và `TTNhapKhoTP` từ `database/DG_v2_2025-11-10T05_35_28.868Z.sql` và `tests/base-schema.sql`; ghi lại cột NOT NULL của `ConfigApp` (fixture hiện **chưa có** bảng này). Không mở `database/QLSX_v02.db`.
- [ ] **Step 2: Viết test thất bại** `tests/test_kiemke_migration.py` (theo cấu trúc `tests/test_rc01_sql.py`: dựng SQLite tạm từ `tests/base-schema.sql` + `tests/Migration_B4_20261208.sql` + bảng `ConfigApp` giả + 1 phiếu cũ). Các hàm test:
  - `test_preflight_reports_zero_before_and_all_after` — `KIEM_TRA_SCHEMA_KIEMKE.sql` trả `0/N` trước, `N/N` sau (N = số cột + bảng mới); `test_preflight_reports_partial` (thêm tay 1 cột) trả `1..N-1/N`.
  - `test_apply_ok_and_integrity` — `PRAGMA foreign_key_check` rỗng, `integrity_check='ok'`, số trigger/index cũ không đổi, phiếu cũ còn nguyên và `LoaiNhapKho='SAN_XUAT'`.
  - `test_config_flag_inserted_false`; `test_loainhapkho_check_rejects_unknown` (`'X'` bị từ chối).
  - `test_kiemke_requires_three_links` — chèn `KIEM_KE` thiếu bất kỳ cột nào trong ba cột liên kết → lỗi; đủ ba cột → được.
  - `test_unique_line_and_attempt_only_for_kiemke` — trùng `(KiemKeKhoChiTiet_ID, MaLanXuLy)` của phiếu KIEM_KE → lỗi; nhiều phiếu `SAN_XUAT` cùng `NULL` → được.
  - `test_detail_unique_per_session` — trùng `(KiemKeKho_ID, KhoaDoiTuong)` → lỗi; xóa `KiemKeKho` còn dòng chi tiết → lỗi (RESTRICT); `MaDot` trùng → lỗi; `TrangThai` ngoài danh sách → lỗi.
  - `test_second_apply_fails_and_rolls_back` — áp lần hai báo lỗi và DB không đổi.
- [ ] **Step 3: Chạy** `py -3 tests/test_kiemke_migration.py` → FAIL (thiếu file SQL).
- [ ] **Step 4: Viết `Migration_KiemKe_20261217.sql`** theo mẫu `database/Migration_B4_20261208.sql` (`BEGIN IMMEDIATE … COMMIT`, comment đầu file nêu "chỉ áp lên bản sao; preflight 0/N áp, 1..N-1 dừng, N/N xác minh"). Dùng `ALTER TABLE … ADD COLUMN` (có `REFERENCES`, `CHECK`), trigger `BEFORE INSERT/UPDATE` bắt buộc ba cột liên kết khi `LoaiNhapKho='KIEM_KE'`, và `CREATE UNIQUE INDEX … ON TTNhapKhoTP(KiemKeKhoChiTiet_ID, MaLanXuLy) WHERE LoaiNhapKho='KIEM_KE'` — không dựng lại bảng. Thêm index: `TTCuonDay(ThongTinNhapKho_ID, ChieuDai_1cuon)`, `TTNhapKhoTP(TTThanhPham_ID)` (bỏ nếu đã có), `KiemKeKhoChiTiet(KiemKeKho_ID, TrangThaiApDung)`. `INSERT OR IGNORE` dòng cờ `false`. In cảnh báo trong comment: bản sao còn dữ liệu cũ mang `SAN_XUAT` mặc định, không đáng tin.
- [ ] **Step 5: Viết `KIEM_TRA_SCHEMA_KIEMKE.sql`** (một câu `SELECT` trả `"<đã có>/<cần>"` qua `pragma_table_info`/`sqlite_master`), thêm test vào `tools/Run-B1B5-QA.ps1`.
- [ ] **Step 6: Chạy lại** `py -3 tests/test_kiemke_migration.py` → PASS; chạy `py -3 tests/test_rc01_sql.py` và `py -3 tests/test_stock_sql.py` → vẫn PASS.
- [ ] **Step 7: Commit** (khi được phép): `git add -- database/Migration_KiemKe_20261217.sql database/KIEM_TRA_SCHEMA_KIEMKE.sql tests/test_kiemke_migration.py tools/Run-B1B5-QA.ps1`.

---

### Task 2: Quy tắc tồn có dấu dùng chung (`TonKhoCoDau`) + hỗ trợ kiểm thử

**Files:**
- Create: `DG_TonKhoBTP_v02/Database/Kho/TonKho/TonKhoCoDau.cs` (+ `<Compile Include>` ngay sau dòng `BC_TonKho_DB.cs` trong `.csproj`)
- Create: `tests/KiemKe.TestSupport.ps1`, `tests/KiemKe.SignedStock.Tests.ps1`

**Interfaces:**
- Consumes: schema Task 1.
- Produces (namespace `DG_TonKhoBTP_v02.Database.Kho.TonKho`, `internal static class TonKhoCoDau`):
  - `const string KhoaLotSql` — biểu thức SQL trên cột `tp.MaBin` (SQLite không tìm ngược: lấy `prefix = substr(m,1,instr(m,'/')-1)` rồi cắt đuôi sau dấu `-` cuối bằng `substr(prefix, length(rtrim(prefix, replace(prefix,'-','')))+1)`; thiếu `/`, thiếu `-` trước `/`, hoặc đoạn rỗng → `trim(m)`).
  - `string LayKhoaLot(string? maBin)` — cùng kết quả với `KhoaLotSql` (null → `""`).
  - `sealed class NhomTonChan { long SanPhamId; string Lot; long ChieuDai; long Nhap; long DaLay; long DaChuyenLe; long SoReelLienKet; bool CoNguonThuongAm; bool MauThuanChuyenLe; long? Ton; }` — `Ton = Nhap − DaLay − DaChuyenLe`, `null` khi `MauThuanChuyenLe` (số reel liên kết nguồn chẵn của nhóm ≠ số reel có lịch sử `LichSuCat.LoaiNguon='CUON_CHAN'`). `CoNguonThuongAm` = có `TTCuonDay.SoCuon<0` thuộc phiếu **không** phải KIEM_KE.
  - `List<NhomTonChan> DocNhomTonChan(SQLiteConnection conn, SQLiteTransaction? tx, long? sanPhamId)` — chỉ nguồn chẵn (`SoDau IS NULL AND SoCuoi IS NULL`) của `TTThanhPham.NhapKho=1 AND Temp=0`; tổng hợp từng nguồn **trước** khi join.
  - `sealed class TonPool { long SanPhamId; long? ChieuDai; long ThucTe; bool CoMauThuan; bool CoNhomAm; List<string> CanhBao; }`
  - `Dictionary<(long SanPhamId, long ChieuDai), TonPool> TinhPoolTheoQuyCach(IEnumerable<NhomTonChan>)` và `Dictionary<long, TonPool> TinhPoolTheoSanPham(IEnumerable<NhomTonChan>)` — `ThucTe` = tổng có dấu của các nhóm có `Ton != null`.
  - `(long ThucTe, long DatTruoc, long KhaDung, long Thieu) TinhKhaDung(long thucTe, long datTruoc)` và hàm bọc `TonPool` → nếu `CoMauThuan` thì `KhaDung = 0`.
- `tests/KiemKe.TestSupport.ps1` (dot-source `ExecutionEdit.TestSupport.ps1`) cung cấp: `New-KiemKeFixture` (gọi `New-ExecutionEditFixture`, tạo `ConfigApp` giả nếu thiếu, áp `database/Migration_KiemKe_20261217.sql`), `Add-NhomChan -SpId -MaBin -QuyCach -SoCuon [-Loai SAN_XUAT|TON_DAU] [-Ngay]` → trả id phiếu (tạo `TTThanhPham` với `NhapKho=1, Temp=0`), `Add-PhieuKiemKe -TtThanhPhamId -QuyCach -SoCuon <có dấu> [-MaDot]` (tạo `KiemKeKho`/`KiemKeKhoChiTiet` khi cần; `TongChieuDai = SoCuon×QuyCach`), `Set-KiemKeFlag [bool]`, `Invoke-Oracle <sql>`. Dùng id ≥ 9000 để không đụng `seed.sql`.

- [ ] **Step 1: Viết test thất bại** `KiemKe.SignedStock.Tests.ps1` (gọi qua reflection `BindingFlags Static,NonPublic`). Mỗi ca đối chiếu với một câu SQL **độc lập** viết ngay trong test:
  - `TC1_49_nhap_phieu_am_4_ra_45`: bốn phiếu SAN_XUAT 7+20+20+2 (quy cách 200, cùng Lot) + KIEM_KE −4 → `Ton == 45`.
  - `TC2_phieu_duong_3_ra_52`.
  - `TC3_lay_nguyen_45_ra_0_du_nguon_duong_con_4` — `Ton == 0` và pool `ThucTe == 0`; `TinhKhaDung(0, 0).KhaDung == 0`.
  - `TC4a_nguon_thuong_am_co_canh_bao` — nguồn SAN_XUAT `SoCuon=-1` → `CoNguonThuongAm`; nguồn KIEM_KE âm **không** bật cờ.
  - `TC4b_mau_thuan_chuyen_le_khong_cong_bo` — 49 nhập, 10 lấy, 6 reel liên kết nhưng 5 có lịch sử → `MauThuanChuyenLe` và `Ton == null`; pool `CoMauThuan`, `KhaDung == 0`.
  - `Nhom_am_hien_so_am_that` — nhóm 5 cuộn, phiếu −10 → `Ton == -5`, pool `ThucTe == -5`, `CoNhomAm`, `TinhKhaDung(-5, 0) == (-5,0,0,0)`, `TinhKhaDung(70,80) == (70,80,0,10)`.
  - `Khoa_Lot_song_song_SQL_va_C#` (Review Focus 2): với `E1-265081/5-03-00`→`265081`, `TD-123/0-01-00`→`123`, `LOT-A`→`LOT-A`, `ABC/1-2`→`ABC/1-2`, `-/x`→`-/x`, `""`/null→`""`, `  X-9/1  `→`9`: kết quả `LayKhoaLot` bằng kết quả `KhoaLotSql` chạy trên SQLite.
  - `Cung_Lot_khac_Bin_gop_mot_nhom` — hai Bin `E1-265081/5-03-00` và `E1-265081/6-01-00` cùng một nhóm.
- [ ] **Step 2: Build** rồi chạy test → FAIL (chưa có lớp).
- [ ] **Step 3: Implement** `TonKhoCoDau` theo chữ ký trên (thân hàm: một truy vấn gộp theo `(SP, KhoaLotSql, ChieuDai_1cuon)` với ba tổng riêng, mỗi tổng là sub-select đã `GROUP BY` trước khi join).
- [ ] **Step 4: Chạy** `KiemKe.SignedStock.Tests.ps1` → PASS.
- [ ] **Step 5: Commit** (khi được phép): `TonKhoCoDau.cs`, `.csproj`, hai file test.

---

### Task 3: B1 — ghi đúng loại phiếu và chặn sửa/xóa ở tầng ghi

**Files:**
- Modify: `DG_TonKhoBTP_v02/Database/Kho/NhapKho/NhapKho_DB.cs` (`NhapKho` ~1103 ghi `SAN_XUAT`; `CapNhatNhapKho`; `XoaMotDong`), `TonDau_DB.cs` (`TaoTonDau` ghi `TON_DAU`), `DG_TonKhoBTP_v02/Database/DB_SanXuat.cs` (câu `UPDATE TTThanhPham SET DanhSachSP_ID=…, MaBin=…` ~dòng 668)
- Test: `tests/KiemKe.B1Guard.Tests.ps1`

**Interfaces:**
- Consumes: `TonKhoCoDau.KhoaLotSql`, fixture Task 2.
- Produces (trong `NhapKho_DB`, namespace `DG_TonKhoBTP_v02.Database.ChatLuong`):
  - `internal static string? LyDoKhoaKiemKe(SQLiteConnection conn, SQLiteTransaction? tran, long idNhapKho)` — `null` nếu tự do. Khóa khi (a) `LoaiNhapKho='KIEM_KE'`; hoặc (b) phiếu thường mà trong nhóm (SP + `KhoaLotSql` + `ChieuDai_1cuon` của **bất kỳ** dòng `TTCuonDay` của phiếu) có phiếu KIEM_KE với `id` **lớn hơn** `id` phiếu này. Thông báo tiếng Việt, có cụm "phiếu điều chỉnh".
  - `internal static void ChanNeuTTThanhPhamBiKhoa(SQLiteConnection conn, SQLiteTransaction tran, long ttThanhPhamId)` — ném `InvalidOperationException` nếu bất kỳ phiếu nào của `TTThanhPham` đó thuộc diện khóa ở trên.

- [ ] **Step 1: Viết test thất bại** (Review Focus 3, 6 nằm trong đây). Dựng: Lot L1 gồm phiếu P1 (7), P2 (20), P3 (20), P4 (2, "2 cuộn") nhập theo thứ tự, rồi KIEM_KE −4 (K), rồi phiếu P5 (5 cuộn, mới hơn K); Lot L2 khác có phiếu riêng. Các hàm test:
  - `TC5_sua_xoa_phieu_KIEM_KE_bi_chan`: `CapNhatNhapKho(K,…)` và `XoaMotDong(K)` ném lỗi; số dòng `TTNhapKhoTP`/`TTCuonDay` không đổi.
  - `TC6_phieu_truoc_kiem_ke_khoa_moi_sua_xoa`: `XoaMotDong(P4)`, `CapNhatNhapKho` đổi số cuộn / chiều dài / **chỉ ghi chú** của P1..P4 đều ném lỗi chứa "phiếu điều chỉnh".
  - `TC6_nhom_khac_van_xoa_duoc`: phiếu của L2 xóa được.
  - `TC6_phieu_sau_kiem_ke_van_sua_xoa_duoc`: sửa ghi chú, sửa số cuộn và `XoaMotDong(P5)` thành công (cuộn chưa có lịch sử phía sau); sau xóa, `Ton` nhóm L1 = 45 − 0 (không đổi do P5 không thuộc phần đã kiểm).
  - `Phieu_sau_van_bi_chan_neu_co_lich_su_phia_sau`: thêm `LichSuLayCuon` cho P5 → xóa bị chặn bởi `CoLichSuDownstream` cũ.
  - `Doi_MaBin_san_pham_qua_DB_SanXuat_bi_chan`: gọi hàm `DB_SanXuat` chứa câu `UPDATE … MaBin` cho `TTThanhPham` của P1 → ném lỗi; với `TTThanhPham` chưa nhập kho → vẫn chạy.
  - `Ghi_dung_loai_phieu`: `NhapKho(...)` tạo `SAN_XUAT`; `TaoTonDau(...)` tạo `TON_DAU`.
- [ ] **Step 2: Chạy** → FAIL.
- [ ] **Step 3: Implement** hai hàm khóa; gọi `LyDoKhoaKiemKe` ngay sau khi đọc `ttThanhPhamIdThucTe`/`ttThanhPhamId` trong `CapNhatNhapKho` và `XoaMotDong` (cùng giao dịch, trước mọi `UPDATE`/`DELETE`). Đọc kỹ `DB_SanXuat.cs` quanh dòng 572 và 668 và các nơi gọi; chỉ chặn khi câu lệnh **đổi** sản phẩm/`MaBin` và `TTThanhPham` đã có `TTNhapKhoTP`. Rà `grep` mọi `UPDATE TTThanhPham` / `DELETE FROM TTThanhPham` khác (kể cả SQL nhiều dòng); nếu còn đường nào đổi `MaBin`/`DanhSachSP_ID`/xóa mà chưa bọc, bọc bằng `ChanNeuTTThanhPhamBiKhoa` hoặc dừng và báo. Thêm cột `LoaiNhapKho` vào hai câu `INSERT INTO TTNhapKhoTP` (`SAN_XUAT` / `TON_DAU`).
- [ ] **Step 4: Chạy** test Task 3 → PASS; chạy `TaoTonDau.Tests.ps1`, `Inventory.NewEdit.Tests.ps1`, `Inventory.SaveFlow.Tests.ps1` → không hồi quy.
- [ ] **Step 5: Commit** (khi được phép).

---

### Task 4: B1 — hiển thị, tồn đầu, tem và kiểm tra tồn có dấu

**Files:**
- Modify: `NhapKho_DB.cs` (`TimKiemNhapKhoHeader`, `TaoBangKetQuaNhapKhoRong`, `TimKiemNhapKho`, `LayNhapKhoTheoIds`, `KiemTraTonCuonChanSauThayDoi`), `TonDau_DB.cs` (`LaPhieuTonDau`, `DocLotTonDau`, `DocTemCuonChanTonDau`, `KiemTraQuyCachTonDauSauThayDoi`), `UI/NghiepVuKhac/Kho/NhapKho/UC_NhapKhoTP.cs` (không sửa Designer)
- Test: `tests/KiemKe.B1View.Tests.ps1`

**Interfaces:**
- Consumes: `TonKhoCoDau.DocNhomTonChan`, `TinhPoolTheoSanPham`, `TinhPoolTheoQuyCach`; fixture Task 2.
- Produces: các `DataTable` trả về có thêm cột `loaiNhapKho` (`SAN_XUAT`/`TON_DAU`/`KIEM_KE`), `loaiPhieu` (`"Sản xuất"`/`"Tồn đầu"`/`"Kiểm kê"`), `kiemKeKho_ID`, `kiemKeKhoChiTiet_ID`; `soMet` và `ct_SoCuon` giữ dấu.

- [ ] **Step 1: Viết test thất bại** (TC7):
  - `Header_co_cot_loai_phieu`: `TimKiemNhapKhoTheoMaBin` trả `loaiPhieu='Kiểm kê'` và `soMet=-800` cho phiếu K (−4×200); `TaoBangKetQuaNhapKhoRong()` có cùng tập cột.
  - `DocLotTonDau_van_dung_khi_co_phieu_kiem_ke`: LOT tồn đầu (`TaoTonDau`) rồi `Add-PhieuKiemKe` gắn cùng `TTThanhPham` → `DocLotTonDau(maBin)` vẫn trả `LaTonDau=true`, `ChiTietNhap` lấy từ phiếu `TON_DAU`, không ném "đúng một dòng".
  - `Khong_in_tem_tu_phieu_kiem_ke`: nhóm chỉ có phiếu KIEM_KE dương (+3) → `Tem` không có mục `CoTheIn=true` nào do phiếu này; phiếu âm không sinh tem.
  - `Phieu_kiem_ke_khong_dong_vao_nguon_san_xuat`: sau `Add-PhieuKiemKe`, `TTThanhPham.ChieuDaiSau` không đổi và kết quả `TimKiemNhapKhoTheoNgay` (nguồn `TTCuonDay_CD` còn lại) không đổi (phiếu KIEM_KE có `TTCuonDay_CD_ID = NULL`).
  - `Xoa_TTThanhPham_cha_khong_mat_phieu_kiem_ke`: `XoaMotDong` phiếu tồn đầu của LOT có KIEM_KE bị chặn (Task 3) và cả hai phiếu còn nguyên.
  - `Kiem_tra_sau_thay_doi_dung_ton_co_dau`: sản phẩm có tồn thô −2 (do KIEM_KE) và **không** có kế hoạch giữ chỗ → sửa phiếu mới hơn không bị chặn; có kế hoạch giữ 3 cuộn và thực tế 1 → bị chặn (cũng khi thực tế âm).
- [ ] **Step 2: Chạy** → FAIL.
- [ ] **Step 3: Implement.** Thêm cột vào bốn truy vấn header. `LaPhieuTonDau`: `SoPhieu` chỉ đếm phiếu `LoaiNhapKho<>'KIEM_KE'`. `DocLotTonDau`: truy vấn `chiTiet` thêm `AND nk.LoaiNhapKho='TON_DAU'`. `DocTemCuonChanTonDau`: biến `coTonChan` thêm `AND nk.LoaiNhapKho<>'KIEM_KE'` (không áp cho `CoMaCuonChanMoHo`). `KiemTraTonCuonChanSauThayDoi`: `tonThucTe` lấy từ `TinhPoolTheoSanPham` (có dấu, bỏ `if (tonThucTe < 0) tonThucTe = 0`), điều kiện ném lỗi đổi thành `datTruoc > 0 && tonThucTe < datTruoc`; `KiemTraQuyCachTonDauSauThayDoi`: `conLai` lấy từ `TinhPoolTheoQuyCach` cho `(SP, chieuDai)`. Rà `SoCuon\s*>\s*0|MAX\(0|Math\.Max\(0` trong ba file `NhapKho_DB.cs`, `TonDau_DB.cs`, `NhapKhoNVL_DB.cs`; với mỗi vị trí ghi vào mô tả commit "công thức tồn → đổi" hoặc "nguồn sản xuất `TTCuonDay_CD` → giữ". `UC_NhapKhoTP.LoadNhapKhoVaoGrid`: thêm cột `colLoaiPhieu` bằng mã (sau `InitializeComponent`), đổ `loaiPhieu`.
- [ ] **Step 4: Chạy** `KiemKe.B1View.Tests.ps1`, `TaoTonDau.Tests.ps1`, `Inventory.*.Tests.ps1`, `B1B5.PrintLabels.Tests.ps1` → PASS.
- [ ] **Step 5: Commit** (khi được phép).

---

### Task 5: B2 — tồn có dấu, thiếu, kiểm tra lúc lưu

**Files:**
- Modify: `DG_TonKhoBTP_v02/Database/Kho/XuatKho/LapKeHoachCatDay_DB.cs` (`TimGoiYAsync` ~199, khối tồn đầy đủ ~1650–1830, `LayTonCuonChanTheoTTThanhPhamBatch`, `LayTonCuonChan`, `LayTonCuonChanTheoTTThanhPham`, `LamMoiTonChoCacDong`, `LuuKeHoachBatch`, `LuuDong`, `KiemTraXoaDong`), `Models/Kho/XuatKho/LapKeHoachCatDay_Model.cs`, `UI/NghiepVuKhac/Kho/XuatKho/UC_LapKeHoachCatDay.cs` (hiển thị, không sửa Designer)
- Test: `tests/KiemKe.B2.Tests.ps1`

**Interfaces:**
- Consumes: `TonKhoCoDau.*` (Task 2).
- Produces: `FullInventorySnapshot.TonThucTe` (int) **có dấu**; thêm `bool CoMauThuan`; `LapKeHoachCatDay_GridRow` thêm `int Thieu => Math.Max(0, DatTruoc − TonThucTe)` (chỉ dòng cuộn chẵn) và `bool CanhBaoTonAm`; `TonKhaDung` giữ `Math.Max(0, …)`.

- [ ] **Step 1: Viết test thất bại** — dùng fixture có kế hoạch ACTIVE (`KeHoach`, `KeHoachHang`, `KeHoachHangQuyCachCuonChan`):
  - `TC8_dat_truoc_80_thuc_te_70_thieu_10_kha_dung_0`: dòng lưới có `TonThucTe=70, DatTruoc=80, Thieu=10, TonKhaDung=0`.
  - `TC9_pool_ton_0_dat_truoc_15_van_nhan_dien`: 49 nhập, KIEM_KE −4, lấy 45, kế hoạch giữ 15 → dòng vẫn xuất hiện với `Thieu=15`.
  - `TC3_goi_y_khong_de_xuat_nguon_con_4`: `TimGoiYAsync(TenSanPham)` không trả sản phẩm khi nhóm `Ton=0` dù nguồn dương riêng còn 4.
  - `TC10_sua_giam_ke_hoach_dang_thieu_van_luu_duoc`: kế hoạch giữ 80 (thiếu 10) sửa còn 75 → `LuuKeHoachBatch` thành công; sửa lên 90 → bị chặn; kế hoạch cũ không bị đổi khi lưu kế hoạch khác. (Review Focus 5)
  - `TC10_cuon_HET_khong_cap_phat_moi`: `TonCuonLe` `HET` không đưa vào lựa chọn mới.
  - `TC10_kiem_tra_lai_trong_giao_dich_khi_luu`: giữa lúc mở lưới và lúc lưu, chèn phiếu KIEM_KE −5 → lưu phần vượt khả dụng bị chặn.
  - `Nhom_am_khong_tu_dieu_chinh`: nhóm `Ton=-5` hiển thị −5 + `CanhBaoTonAm`, `TonKhaDung=0`; không dòng nào bị ghi.
  - `Mau_thuan_chuyen_le_chan_cam_ket_moi`: `CoMauThuan` → khả dụng 0 và có cảnh báo.
- [ ] **Step 2: Chạy** → FAIL.
- [ ] **Step 3: Implement.** Mọi hàm đọc tồn cuộn chẵn trong file (liệt kê trên) gọi `TonKhoCoDau`; bỏ `Math.Max(0, imported − taken − converted)` (3 chỗ), `CASE WHEN cd.SoCuon > 0`, `cd.SoCuon>0`, và nhánh `continue; // isolate malformed source` theo từng nguồn (nay xét theo nhóm). Hàm đọc theo `TTThanhPham` (Bin) trả tồn của **nhóm Lot chứa Bin đó**, không phải riêng Bin. Cuộn nguồn có số âm (KIEM_KE) không được dùng để gợi ý/cấp phát. Dòng lưới: đặt `Thieu`; ô "tồn còn lại" ở `UC_LapKeHoachCatDay.cs` ~dòng 757 hiện "Thiếu N" khi `Thieu > 0`. Giữ nguyên rule loại trừ chính kế hoạch đang sửa.
- [ ] **Step 4: Chạy** `KiemKe.B2.Tests.ps1`, `LapKeHoachCatDay.ChiTiet.Tests.ps1`, `LapKeHoachCatDay.NguoiCat.Tests.ps1`, `B1B5.PlanProgress.Tests.ps1`, `Inventory.*.Tests.ps1` → PASS.
- [ ] **Step 5: Commit** (khi được phép).

---

### Task 6: B5 — tổng, chi tiết và Excel cùng một con số

**Files:**
- Modify: `DG_TonKhoBTP_v02/Database/Kho/TonKho/BC_TonKho_DB.cs` (`WholeSql`, `ReadProduct`, `FilterRows`, `LayTonKhoExcelTheoLoc`, `ConvertedReelCountSql`), `Models/Kho/TonKho/BCTonKho_Model.cs`
- Test: `tests/KiemKe.B5.Tests.ps1`

**Interfaces:**
- Consumes: `TonKhoCoDau.KhoaLotSql`, `LayKhoaLot`.
- Produces: `BCTonKho_DongTon` thêm `string KhoaLot`, `bool LaNguonKiemKe`; `WholeSql` trả thêm cột `nk.LoaiNhapKho` ở **cuối** danh sách cột (giữ nguyên thứ tự các cột cũ vì test SQL đối chiếu theo vị trí). Giữ nguyên tên và tính chất **chỉ SELECT** của tám hằng `*Sql` mà `tests/UC_BCTonKho.Static.ps1` kiểm tra.

- [ ] **Step 1: Viết test thất bại** (mẫu theo `B1B5.Stock.Tests.ps1`, hàm `Test-Totals`):
  - `TC11_tong_chi_tiet_excel_deu_45`: 49 nhập + KIEM_KE −4 → `LayTonKhoExcelTheoLoc(true,false)`, `LayChiTietTonAsync` và tổng các dòng chi tiết cùng `ChieuDaiTonThucTe` tương ứng 45 × quy cách; không dòng nào `LaBatThuong` vì số âm hợp lệ.
  - `TC2_kiem_52_deu_52`.
  - `Loc_het_ton_khong_lam_mat_dong_am` (Review Focus 1): nhóm 49/−4/lấy 45 (tổng 0, nguồn dương còn 4) với `gomHetTon=false` → tổng các dòng chi tiết hiển thị bằng đúng tổng nhóm (không hiện +4 mà ẩn −4); nhóm hết sạch (tổng 0 và không dòng bất thường) bị ẩn cả nhóm; `gomHetTon=true` hiện đủ.
  - `Nhom_am_co_canh_bao_ton_tho_am`: nhóm `Ton=-5` → dòng/cảnh báo chứa "tồn thô âm"; khả dụng báo cáo = 0 và không hiện như "tồn âm khả dụng".
  - `Nguon_thuong_am_va_lineage_hong_van_canh_bao` và `Mau_thuan_49_10_6_5_bao_mau_thuan`.
  - `Dem_chuyen_le_dung_COUNT_DISTINCT` (Excel không đếm khác tìm kiếm khi một cuộn có hai `LichSuCat` CUON_CHAN).
  - `Bo_loc_cbxKieuTon_va_tong_met_theo_quy_cach_khop` — tổng mét/ số cuộn theo quy cách của Excel = tổng chi tiết.
- [ ] **Step 2: Chạy** → FAIL.
- [ ] **Step 3: Implement.** `ReadProduct`: `SoLuong` giữ dấu; dòng `SoLuong < 0` chỉ bị `DanhDauLoi` khi `LaNguonKiemKe == false`; sau khi đọc, tính tổng theo `(SanPhamId, KhoaLot, ChieuDaiConLai)` và đánh dấu "Tồn thô âm" cho cả nhóm khi tổng < 0, "mâu thuẫn chuyển lẻ" khi `TonKhoCoDau` báo. `FilterRows`: quyết định ẩn/hiện **theo nhóm** (hiện cả nhóm khi `gomHetTon`, có dòng bất thường, hoặc tổng mét nhóm + lưu kho > 0). `LayTonKhoExcelTheoLoc`: bỏ cảnh báo `con < 0` cho nguồn KIEM_KE, giữ `soCuonGop = con` có dấu, đổi `ConvertedReelCountSql` đúng `COUNT(DISTINCT TonCuonLe_ID)` như `DuplicateConversionSql`; **giữ nguyên** điều kiện `cd.SoCuon>0` trong `ConvertedReelCountSql` và `PartialSql` (nó loại nguồn `SoCuon=0` của dữ liệu cũ còn liên kết `TonCuonLe`, xem chú thích trong `LayTonKhoExcelTheoLoc`). `ApplyReservations`: `Math.Max(0, source.SoLuong)` giữ nguyên (không cấp đặt chỗ vào nguồn âm).
- [ ] **Step 4: Chạy** `KiemKe.B5.Tests.ps1`, `B1B5.Stock.Tests.ps1 -TestAssemblyPath …`, `B1B5.Export.Tests.ps1`, `UC_BCTonKho.RowDetails.Tests.ps1`, `UC_BCTonKho.Static.ps1` → PASS. (Không chạy `UC_BCTonKho.Acceptance.ps1` ở task này; xử lý ở Task 8.)
- [ ] **Step 5: Commit** (khi được phép).

---

### Task 7: Kết quả kiểm kê hiệu lực → hàng chờ xuất (B5) và tiến độ (B2)

**Files:**
- Modify: `TonKhoCoDau.cs` (thêm bộ đọc), `BC_TonKho_DB.cs` (`WholeWaitingMetSql`, `PartialWaitingMetSql` và chỗ dùng), `LapKeHoachCatDay_DB.cs` (`GanTienDoXuat` và dữ liệu đưa vào), `LapKeHoachCatDay_Model.cs`
- Test: `tests/KiemKe.WaitingExport.Tests.ps1`

**Interfaces:**
- Produces: `enum LoaiLichSuXuat { LichSuLayCuon, LichSuCat }`; `sealed class KetQuaKiemKeHieuLuc { decimal GiaTri; bool LaThieu; }`; `IReadOnlyDictionary<(LoaiLichSuXuat Loai, long Id), KetQuaKiemKeHieuLuc> TonKhoCoDau.DocKetQuaKiemKeHieuLuc(SQLiteConnection conn, SQLiteTransaction? tx)`. Hiệu lực = dòng `KiemKeKhoChiTiet` (`LoaiDoiTuong` `CHO_XUAT_CHAN`→`LichSuLayCuon_ID`, `CHO_XUAT_LE`→`LichSuCat_ID`) mới nhất theo `KiemKeKho.ThoiGianDuyet` của đợt `DA_DUYET`/`DA_DUYET_CO_LOI`, có `TrangThaiApDung IN ('DA_AP_DUNG','LOI_TON_0')`; bỏ `CHO_DUYET`. `GiaTri = 0` (và `LaThieu = true`) nếu `LOI_TON_0` hoặc `TrangThaiKiemDem='MAC_DINH_0'`; ngược lại `ChieuDaiThucTe` (đoạn cắt) hoặc `SoLuongThucTe × ChieuDai_1cuon` (kiện nguyên). `LapKeHoachCatDay_GridRow` thêm `int SoKienThieu`.

- [ ] **Step 1: Viết test thất bại** (dựng tay dòng `KiemKeKho`/`KiemKeKhoChiTiet`):
  - `TC12_co_ket_qua_doc_hieu_luc_khong_cong_vao_ton_nguon`: nguồn 1000 m + chờ xuất 300 m, kết quả hiệu lực 280 m → tổng 1300 thành 1280, tồn nguồn vẫn 1000 (không trừ lần hai).
  - `TC12_chua_co_ket_qua_dung_lich_su_goc`: bảng kiểm kê rỗng → số liệu bằng hành vi hiện tại (cả `B1B5.Stock.Tests.ps1`).
  - `Hieu_luc_chon_dot_moi_nhat_va_bo_CHO_DUYET`; `LOI_TON_0_va_MAC_DINH_0_ra_0_va_LaThieu`; `Dot_CHO_DUYET_bi_bo_qua`.
  - `B2_tien_do_tach_kien_thieu_khoi_cho_xuat`: kiện đã thực hiện, chưa xuất, hiệu lực = 0 → `SoKienThieu=1`, phần "Chờ" không tính kiện này; chưa có kiểm kê → `SoKienThieu=0`, hành vi cũ.
- [ ] **Step 2: Chạy** → FAIL.
- [ ] **Step 3: Implement** bộ đọc (không bản giả: đọc bảng thật; bảng rỗng → từ điển rỗng). Trong B5, thay hai hằng `*WaitingMetSql` bằng biểu thức có `COALESCE((giá trị hiệu lực), giá trị lịch sử gốc)` — vẫn là sub-select thuần `SELECT` để `UC_BCTonKho.Static.ps1` đạt.
- [ ] **Step 4: Chạy** test Task 7, `B1B5.Stock.Tests.ps1`, `B1B5.PlanProgress.Tests.ps1`, `UC_BCTonKho.Static.ps1` → PASS.
- [ ] **Step 5: Commit** (khi được phép).

---

### Task 8: Xóa đường báo cáo tồn cũ

**Files:**
- Modify: `UI/NghiepVuKhac/Kho/TonKho/UC_BCTonKho.cs` (xóa `btnXemTonKho_Click1` ~832), `DG_TonKhoBTP_v02.csproj` (xóa dòng `Compile Include="Database\Kho\TonKho\TonKhoExcelReport_DB.cs"`), `Database/Kho/TonKho/BC_TonKho_DB.cs` (sửa chú thích nhắc `TonKhoExcelReport_DB`), `tests/UC_BCTonKho.Acceptance.cs` (bỏ ca `13-03`)
- Delete: `DG_TonKhoBTP_v02/Database/Kho/TonKho/TonKhoExcelReport_DB.cs`
- Test: `tests/KiemKe.LegacyRemoved.Tests.ps1`

**Interfaces:** không có hàm mới. `TonKhoExcelExporter` (thư mục `Printer`) và `BaoCaoTonKhoLo_DB` **giữ nguyên** (ca `13-04` và nút Word vẫn dùng chúng).

- [ ] **Step 1: Viết test thất bại**: `Khong_con_tham_chieu_legacy` (đọc mọi `*.cs`, `*.csproj`, `*.ps1` trong `DG_TonKhoBTP_v02/` và `tests/`, loại thư mục `bin`/`obj`: không còn `TonKhoExcelReport_DB`, `LayTonKhoLo`, `LayTonKhoCuon`, `btnXemTonKho_Click1`), và `Designer_khong_noi_Click1` (sao chép nội dung kiểm tra, không sửa Designer).
- [ ] **Step 2: `grep` toàn repo** như bước tìm nơi gọi; nếu thấy nơi gọi nào ngoài danh sách ở spec 6.5 mục 6 → **dừng và báo** chủ dự án.
- [ ] **Step 3: Chạy** test → FAIL. **Step 4: Xóa** đúng các mục trên; kiểm tra các `using` còn dùng; build `Debug` thành công.
- [ ] **Step 5: Chạy** `KiemKe.LegacyRemoved.Tests.ps1` và `UC_BCTonKho.Acceptance.ps1` → PASS (ca `13-03` không còn).
- [ ] **Step 6: Commit** (khi được phép).

---

### Task 9: Cờ `KiemKeKho` ở ba điểm giao diện

**Files:**
- Create: `DG_TonKhoBTP_v02/UI/Helper/KiemKeKhoGuard.cs` (+ `<Compile Include>` trong `.csproj`)
- Modify: `Database/KeToan/VatTuKhac/ConfigApp_DB.cs`, `UI/NghiepVuKhac/Kho/NhapKho/UC_NhapKho.cs`, `MainForm.cs` (`btnXuatKho_Click`, chèn tối thiểu), `UI/NghiepVuKhac/Kho/TonKho/UC_BCTonKho.cs` (`btnXemTonKho_Click`, `btnTaoBC_Khach_Click`)
- Test: `tests/KiemKe.Flag.Tests.ps1`

**Interfaces:**
- Produces: `ConfigApp_DB.KiemKeKhoDangBat()` (`internal static bool`) — đọc `GiaTri` của `Ten='KiemKeKho'` bằng `DB_Base.OpenConnection()` mỗi lần gọi; `true` chỉ khi sau `Trim()` bằng `true` không phân biệt hoa thường; thiếu dòng/NULL/giá trị khác → `false`; lỗi DB **không** bị nuốt.
- Produces: `KiemKeKhoGuard` (`internal static class`, cùng namespace với `FrmWaiting`; cờ chỉ ở lớp UI này): `static Action<string> HienThongBao` (mặc định gọi `FrmWaiting.ShowGifAlert(msg, "THÔNG BÁO", "warning")`, test thay bằng bản ghi nhận) và `static bool ChanNeuKiemKe()` — nếu `ConfigApp_DB.KiemKeKhoDangBat()` thì gọi `HienThongBao("Chức năng bị vô hiệu hoá do đang kiểm kê kho")` và trả `true`.

- [ ] **Step 1: Viết test thất bại** (TC14 + Review Focus 4):
  - `Doc_co_cac_gia_tri`: `true`/`TRUE`/` true `/`True` → `true`; `false`/rỗng/`yes`/`1`/`NULL`/không có dòng → `false`; bảng `ConfigApp` bị xóa → ném lỗi.
  - `Doc_moi_lan_khong_dem`: đổi cờ giữa hai lần gọi → kết quả đổi ngay.
  - `Co_khong_nam_trong_DB_layer`: quét mọi `Database/**/*_DB.cs` (trừ `ConfigApp_DB.cs`) không chứa `KiemKeKho'` hoặc `KiemKeKhoDangBat`.
  - `UC_NhapKho_chan_tab_Thanh_Pham`: dựng `UC_NhapKho` (cách dựng WinForms trong `tests/ExecutionEdit.UI.Tests.ps1`), cờ `true`, gửi sự kiện chọn trang `tabNhapTP` → `Cancel=true`, trang hiện tại vẫn là `tabNhapNVL`, `UC_NhapKhoTP` không được khởi tạo thêm; cờ `false` → cho chọn. Test gán `KiemKeKhoGuard.HienThongBao` bằng bản ghi nhận lần gọi để không mở hộp thoại modal.
  - `B2_va_B5_nut_bi_chan_khong_chay_truy_van_DB_khong_doi`: cờ `true` → `btnXemTonKho_Click` (cả khi tick Excel) và `btnTaoBC_Khach_Click` không gọi `BC_TonKho_DB`; hash DB không đổi; nhóm NVL Đồng/BTP (`btnTonDong`, `btnBCSX`) vẫn chạy.
  - `MainForm_btnXuatKho_kiem_tra_dang_nhap_truoc_roi_toi_co`: kiểm tra tĩnh thứ tự trong mã: `UserContext.IsAuthenticated` rồi `ChanNeuKiemKe()` rồi mới tạo `UC_LapKeHoachCatDay`.
- [ ] **Step 2: Chạy** → FAIL.
- [ ] **Step 3: Implement.** `UC_NhapKho`: gắn `tabThanhPham.Selecting += …` trong mã (constructor, sau `InitializeComponent`), không sửa Designer; khi `e.TabPage == tabNhapTP && ChanNeuKiemKe()` thì `e.Cancel = true`. `MainForm.btnXuatKho_Click`: thêm đúng một dòng `if (KiemKeKhoGuard.ChanNeuKiemKe()) return;` (kèm `using` nếu cần) ngay sau khối kiểm tra đăng nhập; không đụng phần chưa commit khác của file. `UC_BCTonKho`: thêm dòng chặn ở đầu hai handler (trước khi vô hiệu nút).
- [ ] **Step 4: Chạy** test Task 9 và `UC_BCTonKho.Static.ps1` → PASS.
- [ ] **Step 5: Commit** (khi được phép): chỉ các file trên; **không** `git add` các `.Designer.cs`/`.resx` đang chỉnh của chủ dự án. Với `MainForm.cs` dùng `git add -p` để chỉ lấy hai dòng của mình.

---

### Task 10: Chạy lại toàn bộ và kiểm tra không hồi quy

**Files:**
- Test: không tạo file; chạy các script có sẵn và các script `KiemKe.*` mới. Ghi kết quả vào một thư mục báo cáo **mới** ngoài `QA_REPORT_FINAL/` và `docs/verification/`.

- [ ] **Step 1: Build sạch** `msbuild DG_TonKhoBTP_v02.sln /p:Configuration=Debug /restore /t:Rebuild` → 0 lỗi.
- [ ] **Step 2: Chạy** `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\Run-B1B5-QA.ps1 -SourceRoot . -ReportDir .\QA_REPORT_KIEMKE_01 -ConfirmIsolated` (thư mục chưa tồn tại); thêm các script `tests/KiemKe.*.Tests.ps1` vào danh sách chạy của runner nếu chưa có.
- [ ] **Step 3: Đối chiếu ma trận nghiệm thu** spec mục 7 (TC1–TC14): mỗi ca ghi tên test đã chứng minh nó và kết quả thật; ca nào chưa có test đạt thì nói rõ là chưa xác minh.
- [ ] **Step 4: Rà cổng trước sản xuất** (spec mục 8) và báo lại cho chủ dự án các việc còn hoãn (Laravel, B3/B4, đồng bộ migration, `AppVersion`, bật/tắt cờ, KK1–KK5, đo khóa ghi SQLite). Không tuyên bố "sẵn sàng sản xuất".
- [ ] **Step 5: Commit** (khi được phép): chỉ thư mục báo cáo mới nếu chủ dự án muốn lưu.
