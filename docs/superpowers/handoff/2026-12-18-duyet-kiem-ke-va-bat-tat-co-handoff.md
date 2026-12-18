# Handoff — Chức năng "Duyệt kiểm kê" và "Bật/tắt cờ KiemKeKho" (ứng dụng C#)

Ngày: 18/12/2026. Nhánh làm việc: `master` (commit gốc `cbbe334`). Đối tượng đọc: agent/phiên làm việc tiếp theo.

Tài liệu này nén lại mọi thứ cần biết để làm **hai chức năng** của ứng dụng C# `DG_TonKhoBTP_v02`:

1. **Màn hình duyệt kiểm kê** (KK4 và xử lý lỗi từng dòng KK5 phía C#).
2. **Chức năng bật/tắt cờ `KiemKeKho`** (độc lập với duyệt).

Nguồn gốc: hai tài liệu của chủ nghiệp vụ (ngày 16/12/2026): `HANDOFF_KiemKeKho_Android_FINAL_2026-12-16_B1-B5.md` và `PHU_LUC_HANDOFF_KiemKeKho_Schema_VanHanh_B1-B5.md` (để ở `C:\Users\NK-Group\Desktop\New folder\`), cộng với quyết định ngày 17–18/12/2026 trong phiên làm phần C# B1/B2/B5. Nếu tài liệu này khác hai tài liệu trên, **ưu tiên quyết định mới nhất của chủ nghiệp vụ** (mục 2 dưới đây), rồi đến handoff FINAL.

## 0. Việc đã làm, việc chưa làm, và những điều chưa quyết

**Đã có trên `master` (phần C# B1/B2/B5, đã gộp và đẩy lên máy chủ):**
- Migration cấu trúc: `database/Migration_KiemKe_20261217.sql` (kiểm tra trước bằng `database/KIEM_TRA_SCHEMA_KIEMKE.sql`). Tạo `KiemKeKho`, `KiemKeKhoChiTiet`, thêm 4 cột vào `TTNhapKhoTP`, trigger `TR_KK_Receipt_INSERT/UPDATE`, chỉ mục `UX_KK_Receipt`, và dòng `ConfigApp.KiemKeKho='false'`.
- Tồn có dấu (signed) cho B1, B2, B5; khóa phiếu B1; bộ lọc/nhãn tồn đầu; chặn giao diện theo cờ.
- Cờ chỉ **đọc**: `ConfigApp_DB.KiemKeKhoDangBat()` (`DG_TonKhoBTP_v02/Database/KeToan/VatTuKhac/ConfigApp_DB.cs`) và `KiemKeKhoGuard.ChanNeuKiemKe()` (`DG_TonKhoBTP_v02/UI/Helper/KiemKeKhoGuard.cs`). Cờ đọc DB mỗi lần, không lưu đệm.
- Báo cáo kết quả: `docs/superpowers/reports/2026-12-17-kiem-ke-csharp-ket-qua.md` (mục 4 là danh sách cổng trước sản xuất; mục 27–32 là quyết định ngày 18/12).
- Thiết kế và kế hoạch phần đó: `docs/superpowers/specs/2026-12-17-kiem-ke-csharp-b1-b2-b5-design.md`, `docs/superpowers/plans/2026-12-17-kiem-ke-csharp-b1-b2-b5.md`.

**Việc này (chưa làm):**
- Màn hình duyệt kiểm kê (xem, cảnh báo, duyệt toàn đợt, xử lý lỗi từng dòng).
- Chức năng bật/tắt cờ.
- Màn hình theo dõi thiếu tồn sau kiểm kê (`TODO-B2-THIEU-TON-SAU-KIEM-KE`) — xem mục 6.

**Không thuộc việc này:** Android (quét, đếm, KK1–KK3, lập kế hoạch cắt dây đơn giản, xác nhận xuất kho), Laravel API, B3/B4. Chỉ được làm sao cho **không phá** chúng.

**Phân công đã chốt (18/12/2026):** Android làm ba việc (lập kế hoạch cắt dây dạng đơn giản; xác nhận xuất kho; kiểm kê). C# làm (i) sửa mã để hỗ trợ ba việc đó thành một chuỗi công việc hoàn chỉnh — đã xong phần B1/B2/B5; (ii) **bật/tắt cờ và duyệt kiểm kê — đây là việc hiện tại**.

**Chưa quyết (phiên sau sẽ cung cấp):** dùng file nào để lưu code/model (tên file/lớp/thư mục cho phần duyệt và bật/tắt cờ). **Không tự chọn và không tạo file code trước khi được cho biết.** Giao diện màn hình duyệt do chủ dự án tự thiết kế (trên nhánh `master`); không tự vẽ giao diện, không sửa `.Designer.cs`/`.resx`.

## 1. Quy ước và rào chắn bắt buộc (từ `CLAUDE.md` và các phiên trước)

- Không bao giờ chạy ứng dụng hay kiểm thử trên CSDL thật (`Settings.URL`, `database/QLSX_v02.db`). Chỉ dùng bản sao hoặc fixture tạm. Không commit file `.db`, `bin/`, `obj/`, `.vs/`.
- Mở kết nối bằng `DB_Base.OpenConnection()` (bật `PRAGMA foreign_keys = ON`), không dùng `new SQLiteConnection`.
- **Cờ `KiemKeKho` chỉ được đọc ở `ConfigApp_DB.KiemKeKhoDangBat()` và lớp giao diện.** Không đưa điều kiện cờ vào logic nghiệp vụ `*_DB.cs` của B1–B5 (handoff FINAL mục 2 và phụ lục 3.4, 11). Hàm **ghi** cờ mới (bật/tắt) cũng thuộc `ConfigApp_DB`.
- Sửa `.Designer.cs`/`.resx` chỉ khi thật cần, tối thiểu; giữ UTF-8 có BOM và kiểu xuống dòng của từng file để tiếng Việt không hỏng.
- Không sửa: `QA_REPORT_FINAL/`, `docs/verification/`, `build-*.log` ở gốc, `README_RC01.md`, `OVERLAY_FILES.tsv`, `PACKAGE_SHA256.tsv`.
- Mọi thao tác ghi dữ liệu kiểm kê phải qua transaction (xem mục 4). Không giữ transaction ghi khi chờ người dùng bấm.
- Mã định danh, giao diện, chú thích, tài liệu viết tiếng Việt. Câu hỏi cho chủ dự án: hỏi tất cả trong một lần, theo thứ tự Câu hỏi → ví dụ → lựa chọn → đề xuất → giải thích → chốt; ví dụ rõ ràng, nếu câu hỏi có nhiều trường hợp thì nêu đúng trường hợp gây điểm xám; ưu tiên tiếng Việt, từ tiếng Anh phải giải thích trong ngoặc; không over-engineer.
- Commit: chỉ `git add -- <đường dẫn cụ thể>`, không `git add -A`; lời nhắn commit kết thúc bằng dòng đồng tác giả theo hướng dẫn của phiên. Không push/merge khi chưa được chủ dự án đồng ý.

## 2. Quyết định nghiệp vụ đã chốt (tóm tắt, không thay tài liệu gốc)

**Vòng đời đợt kiểm kê.** KK1 bắt đầu (Android: tạo đợt, bật cờ) → KK2 kiểm đếm → KK3 xác nhận danh sách → **KK4 duyệt toàn đợt** → **KK5 xử lý từng dòng lỗi**. Bật/tắt chế độ kiểm kê là chức năng **độc lập**, người dùng chủ động.

**Trạng thái đợt (`KiemKeKho.TrangThai`):** `DANG_KIEM_KE` → `DA_XAC_NHAN` → `DA_DUYET` hoặc `DA_DUYET_CO_LOI` → `DA_DUYET` khi hết lỗi; `HUY` cho hủy chủ động đợt chưa duyệt. Lỗi kỹ thuật khi duyệt thì **giữ `DA_XAC_NHAN`**. Một thời điểm chỉ có một đợt chưa duyệt (đề xuất chỉ mục unique có điều kiện — chưa có trong migration hiện tại). Đợt đã duyệt không xóa, không sửa số liệu gốc.

**Cờ `KiemKeKho` (ConfigApp, `Ten='KiemKeKho'`, `GiaTri` TEXT `'true'`/`'false'`):**
- Chỉ ẩn/hiện giao diện B1–B5. **Không khóa API/phiên đang mở.** Không phải khóa giao dịch.
- Bắt đầu kiểm kê → `true`. **Duyệt thành công (có hoặc không lỗi) → giữ nguyên `true`.** KK5 đang xử lý hay hết lỗi → giữ nguyên. **Không tự tắt** sau duyệt/hết lỗi.
- Chỉ tắt khi người dùng chủ động dùng chức năng bật/tắt (đây là chức năng cần làm).
- Không bắt buộc xử lý hết lỗi mới mở lại B1–B5. Điều kiện an toàn nghiệp vụ là KK4 đã commit toàn bộ mục tiêu.
- Hiện C# chặn bằng thông báo "Chức năng bị vô hiệu hoá do đang kiểm kê kho" qua `FrmWaiting.ShowGifAlert`, ở: tab Thành Phẩm của B1 (`UC_NhapKho.tabThanhPham`), B2 lập kế hoạch cắt dây, B5 nhóm "Tồn kho TP", nút `MainForm.btnXuatKho`.
- Câu cảnh báo cho phiên đang mở: nếu ứng dụng tắt cờ khi có phiên khác đang mở, phiên đó vẫn có thể ghi — cần kiểm tra phiên bản trước duyệt (mục 4).

**KK4 — Duyệt toàn đợt (một transaction, tất cả hoặc không gì cả):**
1. Đọc toàn phạm vi tồn hiện tại, tổng hợp bằng SQL và đối chiếu danh sách.
2. Kiểm tra logic; phân loại hợp lệ / lỗi / không kiểm; tính **mục tiêu** và **chênh lệch (delta)**.
3. Đối chiếu B2 còn hiệu lực (chẵn theo SP + quy cách; lẻ theo ID reel). Nếu thiếu: **cảnh báo trước khi ghi**, người dùng chọn **tiếp tục** hoặc **quay lại**. Không giữ transaction ghi khi chờ. Quay lại: không thay đổi gì. Tiếp tục: ghi tồn thực tế, **kế hoạch giữ nguyên**, B3 không vượt tồn thực tế. Cảnh báo không tự biến dòng hợp lệ thành lỗi; lưu cảnh báo trong `KiemKeKhoChiTiet.CanhBaoJson`, không thêm bảng riêng.
4. Mở **một** transaction ghi (`BEGIN IMMEDIATE`); kiểm tra lại nguồn, phiên bản, phạm vi, dự trữ và cảnh báo. Nếu có thay đổi → rollback và yêu cầu xác nhận lại.
5. Ghi delta, reel, tồn hiệu lực chờ xuất, chi tiết, đợt, audit, phiên bản — cùng transaction.
6. Kiểm tra hậu điều kiện toàn kho; COMMIT một lần hoặc ROLLBACK toàn bộ.

**Mục tiêu và delta.** Đạt = số thực tế; lỗi hoặc không kiểm kê = 0. `Delta = mục tiêu − tồn thô hiện tại`. Không reset rồi tạo lại; không đổi nguồn nhập gốc; không đổi nếu khớp (nhưng vẫn ghi audit). Không tạo tồn cho hàng đã xuất. Nếu không xác định được tồn cần đưa về 0 một cách an toàn → rollback toàn đợt.

**Ma trận cuộn chẵn** (tồn cũ, thực tế, kết quả → delta, tồn mới): 49,49,đạt → 0 (không phiếu), 49; 49,45,đạt → −4, 45; 49,52,đạt → +3, 52; 0,10,đạt → +10, 10; 49,45,lỗi → −49, 0; 49,NULL,không kiểm → −49, 0; 0,10,lỗi → 0 (không phiếu), 0.

**Cuộn lẻ và chờ xuất:** reel hiện hữu đúng → chỉ audit; reel hiệu chỉnh hợp lệ → cập nhật mốc cùng ID; reel thực tế 0/lỗi/không kiểm → giữ SoDau, SoCuoi=SoDau, `HET`; HET còn dây hợp lệ → mốc mới, `ACTIVE`; reel mới đủ điều kiện → nhập đặc biệt; thiếu reel có nguồn hợp lệ → khôi phục (không phiếu mới); chưa có tồn và lỗi → không tạo tồn; chờ xuất đúng/hiệu chỉnh → tồn hiệu lực theo thực tế; chờ xuất lỗi/không kiểm → tồn hiệu lực 0; đã xuất → không tự nhập lại.

**Tất cả hoặc không gì cả:** 900 đạt + 100 lỗi nghiệp vụ nếu mọi mục tiêu ghi an toàn → COMMIT toàn bộ, `DA_DUYET_CO_LOI` (900 theo thực tế, 100 về 0). Lỗi khi ghi dòng 999 hoặc lỗi audit → ROLLBACK toàn bộ, giữ `DA_XAC_NHAN` và danh sách đã xác nhận. Không commit từng đợt nhỏ; không có `LOI_CHUA_AP_DUNG_TON_0`. Mất phản hồi: tra `MaLanLuu`/kết quả trước khi thử lại. Lỗi nghiệp vụ ≠ lỗi giao dịch.

**KK5 — xử lý từng dòng lỗi (mỗi hành động một transaction riêng, không duyệt lại toàn kho):** xác minh nhóm chẵn → phiếu bổ sung phần tồn cũ chưa ghi nhận; reel hiện hữu hợp lệ → cập nhật mốc; reel mới hợp lệ → nhập đặc biệt; thiếu reel xác định nguồn → khôi phục; nguồn mơ hồ/chiều dài sai → giữ lỗi; chờ xuất hợp lệ → cập nhật tồn hiệu lực; đã xuất → không tự phục hồi; phát sinh mới → kiểm tra độc lập, không ghi đè/tính trùng; đợt mới hơn → kiểm tra xung đột, không phục hồi mù quáng; gửi lại → tra kết quả, không tạo phiếu trùng; lỗi DB → rollback riêng dòng đó. Ví dụ: 49 → duyệt lỗi tạo −49 → 0; B1 nhập mới 5 → 5; xác minh 45 cuộn cũ độc lập → phiếu +45 → 50. **Không đặt tồn thành 45.** Nếu chưa phân biệt được 45 với 5 mới thì giữ lỗi. Dòng 1/2 đã commit, dòng 3 thất bại → chỉ rollback dòng 3. Thành công → `DA_AP_DUNG`, audit, cập nhật trạng thái tổng hợp; hết lỗi → `DA_DUYET`. Không tự đổi `ConfigApp`.

**Quy tắc nhất quán chuyển lẻ (đã chốt):** đối chiếu `TTCuonDay`, `TonCuonLe` và `LichSuCat` loại `CUON_CHAN` trước khi tính số chuyển lẻ distinct. Cuộn nhập lẻ trực tiếp B1/KK không phải chuyển lẻ. Nếu nguồn và lịch sử mâu thuẫn → báo lỗi, **không** tự chọn công thức, không tạo lịch sử giả (ví dụ 49 nhập, 10 lấy, 6 reel liên kết chẵn nhưng chỉ 5 có lịch sử → không công bố 33 hay 34). Phải **dùng cùng một công thức** với B2/B3/B5 đã có trong code (mục 3).

**Hiểu biết nghiệp vụ về cuộn (chủ dự án, 18/12):** một chuỗi QR = một cuộn thật. Cuộn chẵn không theo dõi từng QR mà theo **số lượng nhóm cùng Lot và cùng chiều dài**; nhận biết bằng cấu trúc `cuontp;[lot];[chiều dài];[...]` và **không có trong `TonCuonLe`**. Cuộn chẵn trừ chỉ trừ số lượng; cuộn lẻ mặc định số lượng 1, chiều dài = |SoDau − SoCuoi|. QR không tìm thấy cuộn → giữ lỗi, không gán nguồn giả, không ảnh hưởng tồn, dùng khóa tạm ổn định theo chuỗi QR chính xác (xử lý chính ở KK2/KK3 Android).

**Giữ nguyên (đã quyết):** kiểm kê không chênh lệch thì không tạo phiếu `KIEM_KE` nên **không khóa** phiếu cũ của nhóm (Câu 1.A). Giữ 5 giá trị `LoaiDoiTuong` kể cả `CHUA_DINH_DANH` (Câu 4.A). Dữ liệu B1–B5 cũ được phép xóa và nhập lại; không cần chuyển dữ liệu cũ (Câu 5.A).

## 3. Cái đã có trong code để dùng lại (không viết lại)

| Cần | Đã có ở | Ghi chú |
|---|---|---|
| Kết nối | `DB_Base.OpenConnection()` / `OpenConnectionAsync()` | Bắt buộc dùng. |
| Đọc cờ | `ConfigApp_DB.KiemKeKhoDangBat()` | Chỉ `true` khi `GiaTri.Trim()` = "true" (không phân biệt hoa thường); thiếu dòng/NULL/khác = false; lỗi DB ném ra. |
| Chặn giao diện | `KiemKeKhoGuard.ChanNeuKiemKe()`, `HienThongBao` ghi đè được khi test | Dùng `FrmWaiting.ShowGifAlert`. |
| Tồn có dấu chẵn/lẻ, nhóm SP + Lot + quy cách, mâu thuẫn chuyển lẻ | `Database/Kho/TonKho/TonKhoCoDau.cs` | Nguồn công thức chung; nhóm mâu thuẫn không công bố số. |
| Báo cáo tồn và tồn hiệu lực chờ xuất | `Database/Kho/TonKho/BC_TonKho_DB.cs` (và các truy vấn `WholeWaitingMetSql`/`PartialWaitingMetSql`) | Hiệu lực = dòng `KiemKeKhoChiTiet` mới nhất theo `KiemKeKho.ThoiGianDuyet` của đợt `DA_DUYET`/`DA_DUYET_CO_LOI`; `ThoiGianDuyet` so sánh theo chữ nên **mọi nơi ghi phải dùng cùng định dạng ISO-8601 UTC**. |
| Đặt trước và thiếu của B2 | `Database/Kho/XuatKho/LapKeHoachCatDay_DB.cs` (`LayKeHoachTheoMa`, `LaySoKienThieuLayNguyen`) | `khả dụng = max(0, thực tế − đặt trước)`; `thiếu = max(0, đặt trước − max(0, thực tế))`; pool có nhóm mâu thuẫn thì `Thiếu = Đặt trước`. Hai chỗ có điều kiện ValidLink phải giữ giống nhau. |
| Khóa phiếu B1 | `Database/Kho/NhapKho/NhapKho_DB.cs` | Phiếu thường đã nhập **trước** phiếu `KIEM_KE` mới nhất của nhóm bị khóa. |
| Audit và phiên bản dữ liệu (mẫu cách ghi) | `Database/Kho/XuatKho/ExecutionEdit_DB.*.cs` (Save, Undo, Export…) — bảng `B2DieuChinhLanLuu`, `B2DieuChinhSuKien`, `B2DieuChinhKetQua`, `B3PhienBanDuLieu`; trigger cấm UPDATE/DELETE audit | Dùng làm mẫu; migration kiểm kê **chưa** mở rộng ba bảng này (xem mục 5). |
| Người thao tác | `UserContext.UserId`, `UserName`, `IsAuthenticated`, `HasRole(RoleNames.Admin)` | Mẫu kiểm tra quyền ở `Database/KeToan/KiemKe_DB.cs:409`. Phân quyền thật chưa chốt (mục 6). |

**Cẩn thận tên trùng:** `Database/DB_KiemKe.cs` và `Database/KeToan/KiemKe_DB.cs` là chức năng **kiểm kê tháng cũ** (`TTKiemKeThang`). Handoff nói rõ **không dùng `TTKiemKeThang`** cho chức năng này. Đừng nhập nhằng với tên mới.

**Công thức tồn nhóm chẵn (đã dùng nhất quán B1/B2/B5):** `R = SUM(SoCuon có dấu) − SUM(LichSuLayCuon.SoLuong) − COUNT(DISTINCT TonCuonLe_ID chuyển từ CUON_CHAN hợp lệ)`. Tổng hợp từng nguồn trước khi nối; không lọc `SoCuon>0` trước khi tổng; không kẹp tồn thô âm trước khi tính delta; không bù âm giữa nhóm khác nhau. Phiếu điều chỉnh chẵn: `SoCuon` có dấu, `ChieuDai_1cuon` dương, `SoDau/SoCuoi` NULL, `TTCuonDay_CD_ID` NULL; chọn `TTThanhPham_ID` nhỏ nhất hợp lệ của nhóm kể cả hết tồn; không sửa nguồn nhập gốc.

## 4. Yêu cầu kỹ thuật cho phần duyệt (từ handoff, cần kiểm chứng khi làm)

- **Kiểm soát đồng thời:** `PhienBan` trên `KiemKeKho` và `KiemKeKhoChiTiet`; kiểm tra phiên bản và dữ liệu nguồn **trong** transaction duyệt; nếu đổi giữa lúc chờ xác nhận → rollback, yêu cầu xác nhận lại.
- **Chống gửi lại:** `MaLanLuu` và dấu vân tay yêu cầu trong `B2DieuChinhLanLuu` (đề xuất mở rộng, mục 5). Mất phản hồi → tra kết quả trước khi thử lại.
- **Phiếu nhập đặc biệt:** `TTNhapKhoTP.LoaiNhapKho='KIEM_KE'`, bắt buộc `KiemKeKho_ID`, `KiemKeKhoChiTiet_ID`, `MaLanXuLy` (trigger đã kiểm); một phiếu mỗi dòng mỗi lần xử lý có chênh lệch (`UX_KK_Receipt`); `TTNhapKhoTP.TongChieuDai` = tổng mét có dấu (vd 4 nguồn 200 m, kiểm 45 → −800 m và `TTCuonDay.SoCuon = −4`). Phiếu đã áp dụng **không sửa/xóa qua B1**; sai thì tạo điều chỉnh bổ sung. Audit không tham gia cộng tồn.
- **`TTThanhPham` mới do kiểm kê:** `CongDoan=5`, `NhapKho=1`, `Temp=0`, `ChieuDaiSau=0`, `KhoiLuongSau=NULL`. Khi nhập đặc biệt toàn bộ cuộn lẻ sản xuất chưa nhập: `NhapKho=1`, `ChieuDaiSau=0`, `KhoiLuongSau=NULL` (không áp dụng cho điều chỉnh chẵn).
- **`TonCuonLe`:** giữ ID khi hiệu chỉnh; chiều dài `abs(SoCuoi−SoDau)`; `ACTIVE` nếu dương, `HET` nếu 0. Sửa một mốc → giữ chiều dài/hướng, tính mốc kia; sửa chiều dài → giữ SoDau, tính SoCuoi; HET hai mốc bằng nhau → phải xác nhận hướng +/−, không suy đoán; số nguyên không âm.
- **Loại sự kiện audit:** `KK_NHAP_DIEU_CHINH`, `KK_DIEU_CHINH_CUON_LE`, `KK_KHOI_PHUC_CUON_LE`, `KK_XAC_NHAN_TON`, `KK_DIEU_CHINH_CHO_XUAT`, `KK_XAC_NHAN_CHO_XUAT` (`KK_GHI_NHAN_LOI` là đề xuất). Không giả lập bằng `DOI_MOC`/`HOAN_TAC`. Audit bất biến.
- **`B3PhienBanDuLieu`:** cập nhật phiên bản FACTORY/SOURCE/REEL cùng transaction; kiểm tra trigger trước.
- **Thời gian:** ISO-8601 UTC dạng TEXT (migration dùng `strftime('%Y-%m-%dT%H:%M:%fZ','now')`).
- **`LOI_TON_0`** = tồn mục tiêu bằng 0 tại thời điểm duyệt, không khẳng định tồn hiện tại vẫn 0. Không có trạng thái "duyệt thành công từng phần". Giữ số liệu kiểm kê gốc trong snapshot/audit khi KK5 sửa kết quả.
- **Giữ nguyên:** kế hoạch B2, `LichSuCat`, `LichSuLayCuon` — **không sửa** bởi kiểm kê.
- **Bắt đầu:** `BEGIN IMMEDIATE`; `PRAGMA foreign_key_check` và `integrity_check` trên bản sao trước khi tin kết quả; đo thời gian khóa ghi SQLite (chưa đo).

## 5. Việc schema/migration chưa có (cần quyết ở phiên sau)

Migration hiện tại **chưa** bao gồm, nhưng handoff đề xuất:
- Mở rộng `B2DieuChinhLanLuu` (cột `LoaiNghiepVu` `EDIT_B3`/`KIEM_KE`, `KiemKeKho_ID`, `KeHoach_ID` cho phép NULL riêng kiểm kê, `MaLanLuu`, `DauVanTayYeuCau`) và `B2DieuChinhSuKien` (`KiemKeKhoChiTiet_ID`, mở `CHECK Loai` cho các loại `KK_*`). Hai bảng này có trigger cấm UPDATE/DELETE; muốn mở `CHECK` phải dựng lại bảng và **bảo toàn trigger, khóa ngoại, chỉ mục, dữ liệu cũ**. Migration kiểm kê hiện tại cố ý không đụng chúng.
- Chỉ mục unique có điều kiện "một đợt chưa duyệt tại một thời điểm".
- Chỉ mục `KiemKeKhoChiTiet(LichSuCat_ID)`, `(LichSuLayCuon_ID)` và `audit(Loai, DoiTuong, DoiTuong_ID)`.
- Mọi thay đổi schema = script SQL mới, áp lên **bản sao**, theo mẫu `KIEM_TRA_SCHEMA_*.sql` rồi `Migration_*.sql`; migration phải đồng bộ cho mọi ứng dụng dùng chung CSDL (Android/Laravel) **trước** khi phát sinh phiếu âm; không vận hành bản cũ cùng bản mới đã ghi phiếu kiểm kê.

## 6. Những điều chưa chốt, không tự quyết

- **Chức năng bật/tắt cờ:** nằm ở màn hình nào, ai được dùng (phân quyền "triển khai sau"), có cần xác nhận/ghi nhật ký không. Chức năng này không được thêm điều kiện cờ vào logic B1–B5.
- **Cảnh báo thiếu tồn trước duyệt (KK4 bước 3)** bắt buộc nằm trong phạm vi duyệt. **`TODO-B2-THIEU-TON-SAU-KIEM-KE`** (màn hình/chức năng riêng đối chiếu tồn sau kiểm kê với kế hoạch còn hiệu lực: nhóm SP/quy cách hoặc reel ID, lượng đặt trước, tồn, thiếu, kế hoạch liên quan; **không tự sửa/hủy kế hoạch**) chưa quyết là bảng/API/UI riêng — hỏi trước khi làm.
- **Thiếu của chính kế hoạch đang mở** (mở lại một kế hoạch đã lưu thì phần thiếu do chính nó giữ chưa hiện): đã hoãn sang chức năng duyệt này (Câu 2.C). Quyết cách hiển thị khi làm.
- Đợt cũ còn lỗi mà có đợt mới: "có thể có đợt mới; kiểm tra xung đột khi sửa lỗi cũ" — chi tiết kỹ thuật còn TODO.
- Phân quyền, chuẩn hóa Lot (không tự thêm cột Lot chuẩn hóa), idempotency, bảo vệ B1/B3 undo, tem B4, hiệu năng.
- **Cổng trước sản xuất (không được tuyên bố đã sẵn sàng):** đồng bộ công thức sang Laravel (`SimplePlanRepository.php`, `InventoryRepository.php`); B3 bảo vệ mốc kiểm kê khi sửa/hoàn tác (hoàn tác B3 xóa `LichSuCat`/`LichSuLayCuon`/`TonCuonLe` không kiểm tra kiểm kê); B4 đọc tồn hiệu lực và xử lý tem; đồng bộ migration; nâng `AppVersion`; KK1–KK5; đo khóa ghi SQLite; chạy bộ nghiệm thu giao diện và các bài trên bản sao dữ liệu thật; kiểm tay chuột/Ctrl+Tab ở tab Thành Phẩm; phiếu tồn đầu cũ bị gán nhãn `SAN_XUAT` (mất in lại tem). Chi tiết: báo cáo kết quả mục 4.

## 7. Cách kiểm thử (TDD, không có khung chạy test)

Kiểm thử là script PowerShell/Python trong `tests/`, nạp `DG_TonKhoBTP_v02.exe` đã build bằng reflection và gọi hàm `internal`/`public static` trên CSDL SQLite tạm. Một script đạt nếu thoát mã 0 và in `PASS`. Mẫu sẵn có: `tests/KiemKe.*.Tests.ps1`, `tests/KiemKe.TestSupport.ps1`, `tests/ExecutionEdit.TestSupport.ps1`, `tests/test_kiemke_migration.py`.

```powershell
# Build (MSBuild của Visual Studio, không có trên PATH của Git Bash)
& "C:\Program Files\Microsoft Visual Studio\18\Community\MSBuild\Current\Bin\MSBuild.exe" DG_TonKhoBTP_v02.sln /p:Configuration=Debug /p:Platform="Any CPU" /restore /p:RestorePackagesConfig=true /m /nologo /v:minimal

# Chạy một script (Windows PowerShell 5.1, KiemKe.Flag bắt buộc 5.1)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\KiemKe.Flag.Tests.ps1 -TestAssemblyPath .\DG_TonKhoBTP_v02\bin\Debug\DG_TonKhoBTP_v02.exe
```

Lưu ý đã gặp: MSBuild tăng dần có thể bỏ qua biên dịch nếu file chép vào giữ dấu thời gian cũ — đặt `LastWriteTime` mới rồi build lại. Khi chạy test `ExecutionEdit.*` trong worktree có thể cần liên kết `integrations/B3/vendor`. Bài `KiemKe.Flag` có ca `B2_va_B5_nut_bi_chan_khong_chay_truy_van_DB_khong_doi` từng quá hạn khi chạy ngay sau build (đã chạy lại đạt 3/3; nguyên nhân chưa xác định).

**Bộ hồi quy nên chạy trước/sau khi sửa (16 script, đều đạt trên `cbbe334`):** `KiemKe.SignedStock`, `KiemKe.B1Guard`, `KiemKe.B1View`, `KiemKe.B2`, `KiemKe.B5`, `KiemKe.WaitingExport`, `KiemKe.LegacyRemoved`, `KiemKe.Flag`, `UC_BCTonKho.Static`, `UC_BCTonKho.RowDetails`, `B1B5.Stock`, `TaoTonDau`, `Inventory.NewEdit`, `B1B5.Integration`, `LapKeHoachCatDay.ChiTiet`, `ExecutionEdit.Undo`.

**Ca nghiệm thu tối thiểu của chức năng này (handoff mục 15, 14.6):** 900/100 commit; lỗi dòng 999 hoặc lỗi audit rollback toàn bộ; B2 thiếu 10 cảnh báo trước ghi, quay lại không đổi, tiếp tục giữ kế hoạch; thay đổi lúc chờ xác nhận lại; KK5 dòng 1/2 commit, dòng 3 rollback; thử lại không trùng phiếu; 0 + 5 + 45 = 50 nếu độc lập; đợt mới hơn không ghi đè; chẵn 49→45, 49→52, 49−4−45=0 (không cấp phát âm, không cộng audit, không quét về 0, không đổi vẫn audit); lẻ sửa từng mốc/chiều dài, hai hướng, HET 1500→1700/1300, từ chối âm/thập phân; cờ true/false độc lập; migration bảo toàn dữ liệu/trigger/FK; mất mạng/đồng thời/commit không rõ kết quả; đo thời gian khóa ghi.

## 8. Bước tiếp theo đề xuất cho phiên sau

1. Chủ dự án cung cấp: tên file/lớp/thư mục lưu mã và mô hình; thiết kế giao diện màn hình duyệt (trên `master`).
2. Đọc spec/plan phần B1/B2/B5 và mục 2–4 ở trên rồi dùng `superpowers:brainstorming` hỏi các điểm xám mục 6 trong một lần.
3. Chốt phạm vi migration (mục 5), viết script migration mới và chạy trên bản sao.
4. Làm theo TDD: (a) ghi cờ; (b) xem trước duyệt + cảnh báo B2; (c) duyệt một transaction; (d) KK5 từng dòng; chạy bộ hồi quy 16 script sau mỗi bước.
