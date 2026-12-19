# Thiết kế: Duyệt kiểm kê kho thành phẩm và bật/tắt cờ `KiemKeKho` (C#)

- Ngày: 2026-12-19. Trạng thái: **chờ chủ dự án duyệt**.
- Nguồn: `docs/superpowers/handoff/2026-12-18-duyet-kiem-ke-va-bat-tat-co-handoff.md` (gọi tắt "handoff"), `docs/superpowers/specs/2026-12-17-kiem-ke-csharp-b1-b2-b5-design.md`, handoff FINAL và phụ lục ở tài liệu gốc của chủ dự án, và các quyết định chủ dự án chốt trong các buổi trao đổi ngày 18–19/12/2026.
- **Thiết kế này thay thế handoff ở những chỗ khác nhau.** Các chỗ thay thế được ghi rõ ở mục 12.

## 1. Mục đích

Kho thành phẩm đã có phần kiểm kê phía C# cho B1, B2, B5: tồn có dấu, phiếu nhập `KIEM_KE`, đọc cờ, chặn giao diện khi đang kiểm kê. Còn thiếu hai việc để chạy trọn một lần kiểm kê:

1. **Bật/tắt cờ `KiemKeKho`**, dùng luôn làm công tắc **bắt đầu** một lần kiểm kê (tạo đợt).
2. **Duyệt kiểm kê.**
   - KK4: duyệt toàn đợt trong **một** giao dịch, đưa tồn về đúng số kiểm kê.
   - KK5: sau khi duyệt, sửa **từng dòng lỗi**, mỗi dòng một giao dịch riêng.

Mục tiêu: sau khi duyệt, tồn trên máy khớp hiện trường. Mọi thay đổi đều có nhật ký bất biến, không ghi trùng khi bấm lại, và không làm sai dữ liệu B1–B5.

## 2. Phạm vi

**Trong phạm vi:**
- Nhóm "Kiểm kê" `grbxKiemKe` trên `UC_BCTonKho`.
- Form `Frm_DS_LoiKiemKe`.
- Các hàm dữ liệu cho hai màn hình trên.
- Hàm ghi cờ.
- Một script migration mới và script kiểm tra schema đi kèm.
- Các test PowerShell mới.

**Ngoài phạm vi:**
- Ứng dụng Android (chỉ ghi yêu cầu ở mục 4.2) và Laravel.
- Màn hình theo dõi thiếu tồn sau kiểm kê (`TODO-B2-THIEU-TON-SAU-KIEM-KE`).
- Nút Hủy đợt.
- B3: bảo vệ mốc kiểm kê khi hoàn tác. B4: đọc tồn hiệu lực và xử lý tem.
- Đồng bộ công thức tồn sang Laravel. Nâng `AppVersion`.

**Không được để xảy ra** (dù chức năng chạy được):
- Tồn sai hoặc phiếu bị ghi trùng.
- Kế hoạch bị xóa mà tồn không được cập nhật, hoặc ngược lại.
- Điều kiện cờ lọt vào logic `*_DB` của B1–B5.
- Duyệt dựa trên dữ liệu đã cũ mà không phát hiện.
- Tự chọn công thức khi nguồn và lịch sử mâu thuẫn.

## 3. Ràng buộc (rào chắn của chủ dự án)

- **Cơ sở dữ liệu:**
  - Không chạy ứng dụng hoặc test trên CSDL thật (`Settings.URL`, `database/QLSX_v02.db`). Chỉ dùng bản sao hoặc fixture tạm.
  - Không commit `.db`, `bin/`, `obj/`, `.vs/`.
  - Mở kết nối bằng `DB_Base.OpenConnection()`.
- **Cờ `KiemKeKho`:**
  - Chỉ đọc ở `ConfigApp_DB.KiemKeKhoDangBat()` và lớp giao diện.
  - Hàm ghi cờ đặt ở `ConfigApp_DB`.
  - Không đưa điều kiện cờ vào `*_DB` của B1–B5.
- **Giao dịch:**
  - Duyệt dùng một giao dịch `BEGIN IMMEDIATE`, tất cả hoặc không gì cả.
  - Không giữ giao dịch trong lúc chờ người dùng xác nhận. Phải kiểm tra lại dữ liệu bên trong giao dịch.
  - Duyệt thành công **không** tự tắt cờ, kể cả khi đã sửa hết lỗi.
  - KK5: mỗi dòng một giao dịch.
- **Công thức tồn:**
  - Dùng đúng công thức tồn có dấu và quy tắc nhất quán chuyển lẻ trong `TonKhoCoDau.cs`.
  - Nguồn và lịch sử mâu thuẫn thì báo lỗi, không tự chọn công thức, không tạo lịch sử giả.
  - Thời gian ghi theo ISO-8601 UTC: `strftime('%Y-%m-%dT%H:%M:%fZ','now')`.
- **Schema:** mọi thay đổi là script migration mới, chỉ áp lên bản sao, có script `KIEM_TRA_SCHEMA_*` đi kèm. Phải bảo toàn trigger, khóa ngoại, chỉ mục và dữ liệu cũ.
- **Ngôn ngữ và định dạng file:** mã định danh, chú thích, giao diện, tài liệu viết tiếng Việt. Mã nguồn UTF-8 có BOM, giữ kiểu xuống dòng của từng file.
- **Không sửa:**
  - `.Designer.cs`, `.resx`, `.csproj`;
  - `QA_REPORT_FINAL/`, `docs/verification/`, `build-*.log` ở gốc, `README_RC01.md`, `OVERLAY_FILES.tsv`, `PACKAGE_SHA256.tsv`.
- **Vị trí mã:**
  - Hàm dữ liệu ở `Database/Kho/TonKho/BaoCaoKiemKeKho_DB.cs`.
  - Model ở `Models/Kho/TonKho/BaoCaoKiemKeKho_Model.cs`.
  - Luồng thao tác ở lớp giao diện.
- **File mới:** không tạo file mới ngoài danh sách đã được cho phép (mục 10).
- **Git:** commit bằng `git add -- <đường dẫn>`. Không push, không gộp nhánh, không xóa nhánh/worktree. Không tuyên bố "sẵn sàng sản xuất".

## 4. Vai trò của Android và C#

### 4.1. Phân vai (đã chốt)

| Việc | Ai | Cách làm |
|---|---|---|
| Bắt đầu một lần kiểm kê | C# | Tích `cbxKhoaKK`. Hệ thống tạo đợt hoặc tiếp tục đợt (mục 5). |
| Quét lấy số thực tế | Android | Chỉ ghi dữ liệu thực tế vào `KiemKeKhoChiTiet`. |
| Kết thúc việc quét | C# | Bấm `btnDuyetKK`. Sau khi duyệt, Android không quét vào đợt đó được nữa. |
| Xác nhận và thay đổi tồn | C# | Duyệt (KK4) và sửa dòng lỗi (KK5). |
| Mở lại kho | C# | Bỏ tích `cbxKhoaKK`. |

Hệ quả:
- **Android không tạo đợt, không đổi trạng thái đợt, không có nút "hoàn tất".**
- Trạng thái `DA_XAC_NHAN` không còn được dùng. Giá trị này vẫn để trong ràng buộc `CHECK` để không phải dựng lại bảng.
- Nếu C# gặp một đợt ở `DA_XAC_NHAN` (dữ liệu cũ) thì xử lý như `DANG_KIEM_KE`. *(Đây là quyết định của tôi, không phải chủ dự án chốt.)*

### 4.2. Yêu cầu cho Android

Phần này ghi lại để làm ứng dụng Android sau này. Android dùng chung CSDL và chung bảng `users`.

1. Chỉ được quét khi cờ `KiemKeKho` = `true` **và** có một đợt `DANG_KIEM_KE`. Kiểm tra trước **mỗi** lần ghi. Đợt đã duyệt hoặc đã hủy thì từ chối và báo cho người quét.
2. Lưu **tên đăng nhập cho từng mã QR** trong `KiemKeKhoChiTiet.QrDaQuetJson`. Mỗi phần tử có dạng:
   ```json
   {"Qr":"<chuỗi QR chính xác>","NguoiKiemKe_ID":12,"NguoiKiemKe":"<username>","ThoiGian":"2026-12-19T02:15:00.000Z"}
   ```
   Hai cột `NguoiKiemKe_ID`/`NguoiKiemKe` của dòng chỉ ghi người quét gần nhất. Bộ lọc theo người kiểm kê đọc từ `QrDaQuetJson`.
3. Mỗi mã QR chỉ được tính **một lần** trong một đợt. Nếu QR đã có người khác quét thì báo cho người quét sau, ví dụ "Cuộn này đã được A quét".
4. Cuộn chẵn ghi một dòng cho mỗi nhóm SP + Lot + quy cách. `SoLuongThucTe` là số QR đã quét của nhóm, và phải bằng số phần tử trong `QrDaQuetJson`.
5. **Android phân giải QR** theo phụ lục handoff mục 7.1:
   - Thứ tự tra: hàng chờ xuất trước, sau đó QR chính xác trong `TonCuonLe` (kể cả `HET`), rồi `B3QrSuDung`, cuối cùng là nhóm chẵn.
   - Mỗi QR thuộc **đúng một** đối tượng. QR bất thường (đã lấy nguyên, đã chuyển lẻ, thuộc SP/Lot khác, đã xuất, không tìm thấy) thành **dòng riêng** của đối tượng đó và **không** được tính vào số của nhóm chẵn.
   - Android ghi các cột: `LoaiDoiTuong`, `KhoaDoiTuong`, và cột ID tương ứng (`DanhSachSP_ID`, `TTThanhPham_ID`, `Lot`, `MaBin`, `QuyCach` cho chẵn; `TonCuonLe_ID` cho lẻ; `LichSuLayCuon_ID`/`LichSuCat_ID` cho chờ xuất); số thực tế; `HeSoChieu` khi cuộn lẻ có hai mốc bằng nhau.
   - C# kiểm tra lại khi tìm kiếm và khi duyệt. Nếu không khớp với dữ liệu thì dòng thành lỗi, không tự sửa phân loại.
6. **Quy ước `KhoaDoiTuong`** *(đây là quyết định của tôi; Android phải dùng đúng các dạng này)*:
   - `CUON_CHAN`: `CHAN:<DanhSachSP_ID>:<khóa Lot theo TonKhoCoDau.LayKhoaLot>:<QuyCach>`.
   - `CUON_LE` đã có trong hệ thống: `LE:<TonCuonLe_ID>`.
   - `CUON_LE` chưa có trong hệ thống, và `CHUA_DINH_DANH`: `QR:<chuỗi QR chính xác>`.
   - `CHO_XUAT_CHAN`: `CXC:<LichSuLayCuon_ID>`.
   - `CHO_XUAT_LE`: `CXL:<LichSuCat_ID>`.

   Lúc duyệt, C# dùng đúng quy ước này cho dòng "không ai quét", nên không thể trùng khóa với dòng Android đã ghi. Lot của Android phải chuẩn hóa bằng cùng quy tắc với `TonKhoCoDau.LayKhoaLot`.

## 5. Vòng đời đợt và cờ

### 5.1. Đợt

- **Mỗi ngày tối đa một đợt.** Mã đợt dạng `KK-yyyy-MM-dd`, ví dụ `KK-2026-12-19`. `MaDot UNIQUE` chặn việc trùng. `NgayKiemKe` ghi dạng `yyyy-MM-dd`.
- **Chỉ tạo được đợt cho ngày hôm nay.** Một tháng có thể có nhiều đợt.
- Tại một thời điểm có tối đa **một** đợt chưa duyệt (`DANG_KIEM_KE`/`DA_XAC_NHAN`). Chỉ mục `UX_KK_Active` ở mục 9 đảm bảo điều này.
- Luồng trạng thái:
  - `DANG_KIEM_KE` → `DA_DUYET` hoặc `DA_DUYET_CO_LOI`.
  - `DA_DUYET_CO_LOI` → `DA_DUYET` khi không còn dòng `LOI_TON_0`.
  - `DANG_KIEM_KE` → `HUY` chỉ xảy ra khi tạo đợt mới (mục 5.2).
  - Lỗi kỹ thuật khi duyệt: hủy toàn bộ, đợt vẫn ở `DANG_KIEM_KE`.
- Đợt ở `DA_DUYET_CO_LOI` mà chỉ còn lỗi "không sửa được" thì **giữ nguyên trạng thái đó mãi mãi**.
  - Điều này không ảnh hưởng số liệu: tồn chờ xuất coi `DA_DUYET` và `DA_DUYET_CO_LOI` như nhau (`TonKhoCoDau.cs:245`).
  - Không chặn việc tạo đợt sau: `UX_KK_Active` chỉ xét các đợt chưa duyệt.
- **Đợt sửa được lỗi:** đợt X sửa được khi thỏa cả hai điều kiện:
  - X đang ở `DA_DUYET_CO_LOI`;
  - không có đợt nào khác **không bị hủy** mang `NgayKiemKe` lớn hơn X (hòa thì so `id`).

  Các đợt còn lại chỉ xem. Ví dụ:
  - Trong lúc có một đợt mới hơn đang kiểm kê, đợt cũ chỉ xem.
  - Nếu đợt mới hơn đó bị hủy, đợt cũ sửa được trở lại.
  - Khi một đợt sau đã được duyệt, đợt cũ chỉ xem vĩnh viễn. Tạo đợt mới không cảnh báo gì về lỗi còn lại của đợt cũ.

### 5.2. `cbxKhoaKK` (`Checked` luôn bằng giá trị cờ)

**Khi mở màn hình:**
- `cbxKhoaKK.Checked = ConfigApp_DB.KiemKeKhoDangBat()`. Gán giá trị này **không** được kích hoạt sự kiện tích/bỏ tích.
- `dtDotKiemKe` đặt sẵn là hôm nay.

**Tích (từ tắt sang bật).** Gọi D là ngày đang chọn ở `dtDotKiemKe`. Hệ thống tìm đợt **không bị hủy** của ngày D:

| Trường hợp | Kết quả |
|---|---|
| D có đợt `DANG_KIEM_KE`/`DA_XAC_NHAN` | **Tiếp tục** đợt đó: hỏi (H1), chọn Có thì bật cờ. |
| D có đợt `DA_DUYET`/`DA_DUYET_CO_LOI` | Hỏi (H1). Chọn Có thì bật cờ, không tạo đợt, rồi báo "Chức năng kiểm kê tạm dừng do ngày dd/MM/yyyy đã kiểm kê". Android không quét được. |
| D không có đợt, và D ≠ hôm nay | Báo "Chỉ tạo được đợt kiểm kê cho ngày hôm nay". Ô tích trở về chưa tích, cờ không đổi. |
| D không có đợt, D = hôm nay, và còn một đợt khác chưa duyệt (ngày E) | Hỏi (H2). Chọn Không thì ô tích trở về chưa tích. Chọn Có thì hỏi tiếp (H1). Chọn Có lần nữa thì ghi **trong một giao dịch**: hủy đợt E, tạo đợt hôm nay `DANG_KIEM_KE`, bật cờ. |
| D không có đợt, D = hôm nay, không còn đợt nào chưa duyệt | Hỏi (H1). Chọn Có thì trong một giao dịch: tạo đợt hôm nay và bật cờ. |
| Ngày hôm nay chỉ có một đợt đã `HUY` | Báo "Ngày dd/MM/yyyy đã có đợt bị huỷ, không tạo lại được". Ô tích trở về chưa tích. *(Trường hợp hiếm. Đây là quyết định của tôi.)* |

**Bỏ tích (từ bật sang tắt):**
- Nếu còn đợt chưa duyệt: hỏi (H3). Chọn Không thì giữ tích. Chọn Có thì tắt cờ. **Đợt không bị hủy.**
- Nếu không còn đợt chưa duyệt: tắt cờ, không hỏi.

**Ghi thất bại** (lỗi CSDL, hoặc máy khác vừa tạo đợt nên vi phạm `UX_KK_Active`/`MaDot`): ô tích trở về trạng thái trước đó, báo lỗi, đọc lại cờ và đợt.

**Nội dung các hộp hỏi (đã chốt):**
- (H1) "Khi kiểm kê được bật, các chức năng của kho sẽ bị dừng. Tiếp tục?"
- (H2) "Đợt kiểm kê ngày dd/MM/yyyy chưa duyệt sẽ bị huỷ, dữ liệu đã quét không được tính. Tiếp tục?"
- (H3) "Đợt kiểm kê ngày dd/MM/yyyy chưa được duyệt. Tắt kiểm kê sẽ mở lại các chức năng kho. Tiếp tục?"

**Những việc không làm:**
- Không ghi nhật ký đổi cờ.
- Hủy đợt chỉ đổi `KiemKeKho.TrangThai='HUY'`, tăng `PhienBan`, và ghi chú lý do vào `GhiChu`. Dữ liệu quét giữ nguyên để xem.

## 6. Màn hình `UC_BCTonKho`, nhóm Kiểm kê

### 6.1. Quyền

- `grbxKiemKe` **ẩn** nếu người dùng không có quyền `Admin` hoặc `WH` (`UserContext.HasRole`).
- Mọi hàm ghi ở lớp DB kiểm tra lại người thao tác: đã đăng nhập, `users.is_active`, và có quyền `Admin` hoặc `WH`. Mẫu là phần kiểm tra người thao tác trong `ExecutionEdit_DB.Save.cs`.
- Các control kiểm kê **không** gọi `KiemKeKhoGuard.ChanNeuKiemKe()`, vì chúng phải chạy được trong lúc cờ đang bật.

### 6.2. `cbxNguoiKK`

- Danh sách gồm "Tất cả", cộng người dùng còn hoạt động có quyền `WH`, cộng bất kỳ ai đã quét trong đợt đang chọn (đọc từ `QrDaQuetJson`). Hiện **tên đăng nhập**.
- Có thể dùng lại câu truy vấn lấy người theo quyền ở `LapKeHoachCatDay_DB.cs:93`.
- Chọn "Tất cả" thì được thao tác. Chọn một người thì **chỉ xem**: `btnDuyetKK` bị vô hiệu, ô tích bị khóa.

### 6.3. `btnTimKiemKK`

Tìm đợt **không bị hủy** của ngày `dtDotKiemKe`. Không có thì báo "Ngày dd/MM/yyyy không có đợt kiểm kê" và xóa lưới. *(Ngày chỉ có đợt đã hủy cũng báo như vậy. Đây là quyết định của tôi.)*

Dữ liệu hiện lên `grvShowBaoCao`:

- **Đợt chưa duyệt, chọn "Tất cả":** tính trực tiếp từ hai nguồn.
  - Các dòng Android đã ghi trong `KiemKeKhoChiTiet`.
  - **Toàn bộ phạm vi tồn hiện tại** chưa có dòng nào được quét. Gồm: nhóm cuộn chẵn có tồn ≠ 0, cuộn lẻ `ACTIVE`, hàng chờ xuất chẵn/lẻ có tồn > 0. Các đối tượng này hiện là dòng **không ai quét**.
- **Đợt chưa duyệt, chọn một người:** chỉ hiện các dòng có QR do người đó quét. Cuộn chẵn hiện **số QR của người đó**. Không hiện dòng không ai quét.
- **Đợt đã duyệt:** hiện đúng các dòng đã ghi trong `KiemKeKhoChiTiet` lúc duyệt. Lúc duyệt, các dòng "không ai quét" đã được ghi thêm vào bảng (mục 7.3). Không tính lại theo tồn hiện tại.

### 6.4. Lưới `grvShowBaoCao` ở chế độ kiểm kê

**Cột** (tạo bằng code, lần lượt):

| Cột | Nội dung |
|---|---|
| Chọn | Ô tích |
| Tên SP | |
| Mã SP | |
| Mã QR | Cuộn chẵn để trống |
| Kiểu | "Cuộn chẵn", "Cuộn lẻ", "Chờ xuất chẵn", "Chờ xuất lẻ", "Chưa định danh" |
| Số lượng cuộn | Dòng không ai quét hiện dạng `0 (hệ thống 49)` |
| Chiều dài cuộn | |
| Số đầu | |
| Số cuối | |

**Màu nền:**
- **Đỏ nhạt:** dòng lỗi. Trước duyệt là lỗi phát hiện sẵn; sau duyệt là `LOI_TON_0`.
- **Vàng nhạt:** dòng không ai quét.
- Không thêm cột kết quả.
- Nên cho xem nội dung lỗi khi rê chuột lên dòng đỏ. *(Người làm tự quyết.)*

**Ô tích** (chỉ ở đợt chưa duyệt, chế độ "Tất cả"):
- **Dòng lỗi sẵn** (loại 3–7 ở mục 8.2, phát hiện lúc tìm kiếm): ô tích bị khóa, luôn là lỗi.
- **Dòng đã quét, hợp lệ:** tích là đạt, đưa tồn về số thực tế. Bỏ tích thì thành lỗi "Người duyệt bỏ tích", tồn về 0.
- **Dòng không ai quét:** tích là chấp nhận tồn về 0, kết quả `DA_AP_DUNG` + `MAC_DINH_0`. Bỏ tích thì thành lỗi "Không ai quét", tồn về 0, và dòng vào danh sách lỗi.
- `cbxCheckAll` đặt trạng thái cho mọi ô không bị khóa.

**Dùng chung lưới với báo cáo tồn:**
- Khi vào chế độ kiểm kê, tạo lại toàn bộ cột.
- Chặn `OnInventoryReportCellContentClick` (nút "Xem") chạy trên dòng kiểm kê.
- Chạy lại báo cáo tồn thông thường thì trả lại cột cũ.

### 6.5. `btnDuyetKK`

Chỉ bấm được khi `cbxNguoiKK` = "Tất cả". Hành vi theo trạng thái đợt đang tìm:

| Trạng thái đợt | Hành vi |
|---|---|
| `DANG_KIEM_KE` (hoặc `DA_XAC_NHAN`) | Duyệt (mục 7). Cờ phải đang bật; nếu không thì báo "Chỉ duyệt được khi đang bật kiểm kê". *(Câu chữ do tôi đề xuất.)* |
| `DA_DUYET_CO_LOI` | Mở `Frm_DS_LoiKiemKe`. Nếu đợt sửa được (mục 5.1) thì cho sửa; nếu không thì chỉ xem. |
| `DA_DUYET` | Nút bị vô hiệu. Chỉ xem trên lưới. |

## 7. Duyệt toàn đợt (KK4)

### 7.1. Luồng trên giao diện

1. Kiểm tra cờ đang bật.
2. Gọi **đọc trước** `DocTruocDuyet(đợt, danh sách khóa dòng bỏ tích)`. Bước này chỉ đọc, không giữ giao dịch, và trả về:
   - kết quả từng dòng: đạt / lỗi / không quét, mục tiêu, chênh lệch;
   - danh sách nhóm mâu thuẫn;
   - danh sách dòng kế hoạch bị thiếu;
   - **dấu phiên bản**: chuỗi băm của toàn bộ dữ liệu đầu vào đã dùng để tính.
3. Nếu có nhóm mâu thuẫn chuyển lẻ (`TonKhoCoDau` không công bố số): **không duyệt**.
   - Báo "Không duyệt được: N nhóm có dữ liệu nguồn mâu thuẫn (SP-B / L07, …)" và tô đỏ các dòng đó.
   - Phải sửa dữ liệu nguồn rồi duyệt lại.
4. Nếu có dòng bị bỏ tích: hỏi "Có N dòng bỏ tích sẽ đưa tồn về 0 và chuyển vào danh sách lỗi. Tiếp tục?" *(Câu chữ do tôi đề xuất.)*
5. Nếu có kế hoạch thiếu tồn: hỏi "Nếu tiếp tục, kế hoạch một số SP sẽ bị xoá. Tiếp tục?". Chọn Không thì **không ghi gì**.
6. Gọi **ghi** `Duyet(yêu cầu)` với: đợt, danh sách khóa bỏ tích, dấu phiên bản, `MaLanLuu` (GUID tạo một lần cho lần bấm này), cờ "đồng ý xóa kế hoạch".
7. Sau khi ghi:
   - Kết quả "Dữ liệu đã thay đổi": báo "Dữ liệu đã thay đổi, vui lòng tìm kiếm lại" rồi tải lại.
   - Thành công: tải lại lưới. Nếu có dòng lỗi thì **tự mở `Frm_DS_LoiKiemKe`**, không hiện hộp thông báo nào. Không có lỗi thì không hiện gì thêm. *(Phần "không có lỗi" là quyết định của tôi.)*

### 7.2. Ghi (một giao dịch `BEGIN IMMEDIATE`)

1. Kiểm tra `MaLanLuu`:
   - Đã có trong `B2DieuChinhLanLuu`, cùng dấu yêu cầu: trả lại kết quả cũ, không ghi gì.
   - Đã có nhưng khác dấu: báo lỗi.
2. Kiểm tra người thao tác. Kiểm tra đợt vẫn ở `DANG_KIEM_KE`/`DA_XAC_NHAN`.
3. **Tính lại toàn bộ** như bước đọc trước, rồi so dấu phiên bản. Khác thì hủy giao dịch và trả "Dữ liệu đã thay đổi".
4. Có nhóm mâu thuẫn: hủy giao dịch. Có kế hoạch thiếu mà chưa đồng ý xóa: hủy giao dịch.
5. Xóa kế hoạch: với mỗi dòng thiếu, gọi hàm xóa phần chưa thực hiện (mục 10.2) cho **mọi** kế hoạch đang giữ đối tượng đó.
   - Cuộn chẵn: theo SP + quy cách.
   - Cuộn lẻ: theo `TonCuonLe_ID`.
   - Công thức thiếu: `thiếu = max(0, đặt trước − max(0, thực tế mới))` (`TonKhoCoDau.TinhKhaDung`).
6. Ghi tồn theo mục tiêu cho từng đối tượng (mục 7.3).
7. Cập nhật `KiemKeKhoChiTiet`:
   - Ghi thêm dòng cho các đối tượng không ai quét (`TrangThaiKiemDem='MAC_DINH_0'`).
   - Mỗi dòng: `TrangThaiApDung` (`DA_AP_DUNG`/`LOI_TON_0`), `MaLoi`, `NoiDungLoi`, `ThoiGianApDung`, `PhienBan+1`.
   - Lưu cảnh báo kế hoạch vào `CanhBaoJson`.
8. Cập nhật `KiemKeKho`:
   - `TrangThai`: `DA_DUYET_CO_LOI` nếu có ít nhất một dòng `LOI_TON_0`, ngược lại `DA_DUYET`.
   - `ThoiGianDuyet`, `ThoiGianXacNhan` (bằng thời điểm duyệt), `NguoiDuyet_ID`, `NguoiDuyet`, `PhienBan+1`.
9. Ghi nhật ký:
   - Một dòng `B2DieuChinhLanLuu` (`LoaiNghiepVu='KIEM_KE'`).
   - Mỗi đối tượng một `B2DieuChinhSuKien`, với `TruocJson`/`SauJson`.
   - Một dòng `B2DieuChinhKetQua`.
   - Tăng `B3PhienBanDuLieu` (FACTORY/SOURCE/REEL) cho các đối tượng bị đổi.
10. **Kiểm tra sau khi ghi:** tính lại tồn của mọi đối tượng đã đổi, phải đúng bằng mục tiêu. Sai thì hủy toàn bộ giao dịch.
11. COMMIT một lần. Lỗi ở bất kỳ bước nào thì hủy toàn bộ giao dịch.

### 7.3. Mục tiêu và cách ghi theo loại đối tượng (theo handoff mục 2)

**Mục tiêu:** dòng đạt = số thực tế; dòng lỗi hoặc không ai quét = 0. **Chênh lệch** = mục tiêu − tồn thô hiện tại. Không đưa về 0 rồi tạo lại, không đổi nguồn nhập gốc.

- **Cuộn chẵn** (nhóm SP + Lot + quy cách, tồn `R` theo `TonKhoCoDau`):
  - Chênh lệch ≠ 0: ghi phiếu `TTNhapKhoTP` `LoaiNhapKho='KIEM_KE'` (`KiemKeKho_ID`, `KiemKeKhoChiTiet_ID`, `MaLanXuLy` = `MaLanLuu`), kèm `TTCuonDay` với `SoCuon` = chênh lệch (có dấu).
    - `ChieuDai_1cuon` = quy cách (dương). `SoDau`/`SoCuoi`/`TTCuonDay_CD_ID` để NULL. `TongChieuDai` = chênh lệch × quy cách.
    - Gắn vào `TTThanhPham_ID` nhỏ nhất hợp lệ của nhóm, kể cả khi nhóm đã hết tồn.
  - Chênh lệch = 0: không ghi phiếu, chỉ ghi nhật ký `KK_XAC_NHAN_TON`.
  - Ma trận kiểm thử (tồn cũ, thực tế, kết quả → phiếu, tồn mới):

    | Tồn cũ | Thực tế | Kết quả | Phiếu | Tồn mới |
    |---|---|---|---|---|
    | 49 | 49 | đạt | không | 49 |
    | 49 | 45 | đạt | −4 | 45 |
    | 49 | 52 | đạt | +3 | 52 |
    | 0 | 10 | đạt | +10 | 10 |
    | 49 | 45 | lỗi | −49 | 0 |
    | 49 | không quét | không kiểm | −49 | 0 |
    | 0 | 10 | lỗi | không | 0 |

- **Cuộn lẻ** (`TonCuonLe`, giữ nguyên `id`):

  | Tình huống | Cách ghi | Nhật ký |
  |---|---|---|
  | Khớp | Không đổi | `KK_XAC_NHAN_TON` |
  | Hiệu chỉnh hợp lệ | Cập nhật mốc | `KK_DIEU_CHINH_CUON_LE` |
  | Lỗi / không quét / thực tế 0 | Giữ `SoDau`, đặt `SoCuoi=SoDau`, `HET` | |
  | Cuộn `HET` còn dây hợp lệ | Mốc mới, `ACTIVE` | |
  | Chưa có tồn mà bị lỗi | Không tạo tồn | |

- **Cuộn lẻ chưa có trong `TonCuonLe`:** làm đúng các trường hợp C1–C10 ở phụ lục handoff mục 7.4.
  - **C1, hoàn toàn mới:** tạo `TTThanhPham` (`CongDoan=5, NhapKho=1, Temp=0, ChieuDaiSau=0, KhoiLuongSau=NULL`), phiếu `KIEM_KE`, `TTCuonDay` số lượng 1, và `TonCuonLe`.
  - **C2, đã có `TTThanhPham` chưa nhập kho:** dùng lại `TTThanhPham` đó (vì `MaBin` là duy nhất), rồi nhập đặc biệt toàn bộ.
  - **C3, có nguồn nhập lẻ duy nhất nhưng thiếu cuộn:** khôi phục `TonCuonLe` theo nguồn cũ, không tạo phiếu. Nhật ký `KK_KHOI_PHUC_CUON_LE`.
  - **C4 và C5:** C4 có nguồn sản xuất xác định thì liên kết `TTCuonDay_CD_ID`. C5 thật sự không có nguồn thì để NULL.
  - **C6–C10:** nguồn mơ hồ, chiều dài nguồn khác thực tế, xung đột B3/B4/nhật ký, không xác minh được toàn bộ, hoặc nguồn chẵn thiếu căn cứ chuyển lẻ. Các trường hợp này giữ lỗi: loại 4 nếu chỉ sai mốc hoặc chiều dài, loại 5 nếu không xác định được nguồn.

- **Chờ xuất chẵn/lẻ:** không ghi phiếu.
  - Tồn hiệu lực đọc từ dòng `KiemKeKhoChiTiet` mới nhất theo `ThoiGianDuyet` (`TonKhoCoDau.cs:238-266`).
  - `LOI_TON_0` hoặc `MAC_DINH_0` cho giá trị 0. Ngược lại dùng `SoLuongThucTe` (kiện) hoặc `ChieuDaiThucTe` (mét).
  - Nhật ký: `KK_DIEU_CHINH_CHO_XUAT` / `KK_XAC_NHAN_CHO_XUAT`.
  - Hàng đã xuất thì không tự nhập lại.

## 8. `Frm_DS_LoiKiemKe` (KK5)

### 8.1. Nội dung

- Lưới `grvDsLoi_DuyetKiemKe` hiện **mọi lỗi nghiệp vụ** của đợt, tức các dòng có `MaLoi IS NOT NULL`.
- `MaLoi` được giữ lại sau khi sửa, nên dòng đã sửa vẫn hiện với trạng thái "Đã sửa".
- Lỗi kỹ thuật không có ở đây, vì đã hủy giao dịch.
- `panel2` giữ nguyên. Toàn bộ cột tạo bằng code:

| # | Cột | Xem/Nhập | Dùng cho |
|---|---|---|---|
| 1 | STT | xem | mọi dòng |
| 2 | Kiểu | xem | mọi dòng |
| 3 | Tên SP | xem | mọi dòng |
| 4 | Mã SP | xem | mọi dòng |
| 5 | LOT/Qr | xem | Cuộn chẵn, chờ xuất chẵn: Lot. Còn lại: mã QR |
| 6 | Nội dung lỗi | xem | mọi dòng |
| 7 | Kiểm kê | xem | Số đếm lúc kiểm kê; trống nếu không ai quét |
| 8 | Tồn hiện tại | xem | Tính lúc mở form. Không có ở dòng chưa định danh |
| 9 | Số thực tế | **nhập** | Cuộn chẵn (cuộn), chờ xuất chẵn (kiện), chờ xuất lẻ (m) |
| 10 | Số đầu | xem; **nhập** riêng ở cuộn lẻ mới | Cuộn lẻ |
| 11 | Số cuối | **nhập** (tự tính Chiều dài) | Cuộn lẻ |
| 12 | Chiều dài | **nhập** (tự tính Số cuối) | Cuộn lẻ |
| 13 | Hướng (Thuận/Nghịch) | **nhập**, chỉ mở khi cần | Cuộn lẻ |
| 14 | Ghi chú | nhập, **không bắt buộc** | Mọi dòng trừ chưa định danh |
| 15 | Sửa | nút | Dòng loại 1–4 |
| 16 | Trạng thái | xem | "Lỗi" / "Không sửa được" / "Đã sửa" |

- Ô không dùng cho loại dòng đó thì khóa và tô xám.
- Dòng đã sửa thì khóa cả dòng.
- Đợt không sửa được (mục 5.1) thì khóa mọi ô nhập và nút Sửa.
- Sửa được kể cả khi cờ đang **tắt**.

### 8.2. Các loại lỗi và cách xử lý (đã chốt)

| # | Nội dung lỗi | Khi nào | Tồn sau duyệt | Xử lý |
|---|---|---|---|---|
| 1 | Người duyệt bỏ tích | Dòng đã quét, bị bỏ tích | 0 | Cuộn chẵn / chờ xuất: nhập Số thực tế. Cuộn lẻ: nhập Số cuối hoặc Chiều dài. Sau đó bấm Sửa. |
| 2 | Không ai quét | Dòng vàng bị bỏ tích | 0 | Như loại 1 |
| 3 | Số Android ghi cho cuộn lẻ bị mâu thuẫn | Ví dụ đầu 1000, cuối 1300, chiều dài 500 | 0 (`HET`) | Nhập Số cuối hoặc Chiều dài → Sửa |
| 4 | Cuộn lẻ chưa có trong hệ thống | QR là cuộn lẻ nhưng không đủ điều kiện nhập đặc biệt lúc duyệt | không có | Nhập Số đầu và Số cuối (điền sẵn từ số Android ghi) → Sửa → nhập đặc biệt |
| 5 | Không tìm thấy cuộn theo QR | Dòng `CHUA_DINH_DANH` | không ảnh hưởng | **Không sửa được.** Hàng thật thì nhập kho ở B1. |
| 6 | Cuộn đã xuất kho nhưng vẫn quét thấy | | không ảnh hưởng | **Không sửa được.** Nếu xuất nhầm thì hoàn tác ở B3. |
| 7 | Lot cuộn chẵn chưa từng nhập kho | Không có `TTThanhPham` nào của nhóm | không ảnh hưởng | **Không sửa được.** Nhập kho ở B1. |

- Lỗi loại 5–7 giữ `LOI_TON_0` mãi mãi. Không có nút "Đóng lỗi".
- Mã lỗi (`MaLoi`) đặt dạng chữ hoa không dấu, ví dụ `BO_TICH`, `KHONG_AI_QUET`, `MOC_MAU_THUAN`, `CUON_LE_MOI`, `CHUA_DINH_DANH`, `DA_XUAT`, `LOT_CHUA_NHAP`. *(Tên mã do người làm tự đặt.)*

### 8.3. Cách tính khi nhập

- **Cuộn chẵn:** người dùng nhập **số cuộn đếm được trên kệ bây giờ**. `chênh lệch = Số thực tế − Tồn hiện tại`.
  - Ví dụ: Mã 01 có tồn hiện tại 5 (đã nhập 10, xuất 5 sau duyệt). Đếm được 25. Hệ thống ghi phiếu **+20**, tồn thành 25.
  - Chênh lệch có thể âm.
  - Chênh lệch bằng 0 thì không ghi phiếu, nhưng dòng vẫn thành "Đã sửa".
  - *Thay cho cách "nhập số cuộn cũ đã xác minh" của handoff.*
- **Chờ xuất:** tồn hiệu lực mới = Số thực tế. Ghi vào `SoLuongThucTe` (chẵn) hoặc `ChieuDaiThucTe` (lẻ) của dòng, và đặt `TrangThaiKiemDem='DA_KIEM'`.
- **Cuộn lẻ có trong hệ thống:** **Số đầu giữ cố định**, giống khi cắt dây (`CatDay_DB.cs:580-582`).
  - Nhập Số cuối: Chiều dài = |Số cuối − Số đầu|, hướng suy ra từ hai mốc.
  - Nhập Chiều dài: Số cuối = Số đầu ± Chiều dài, theo hướng hiện tại.
  - Ô **Hướng** chỉ mở khi hai mốc bằng nhau (cuộn `HET`, kể cả cuộn vừa bị đưa về `HET` lúc duyệt) **và** người dùng nhập Chiều dài. Khi đó bắt buộc chọn Thuận (số tăng dần) hoặc Nghịch (số giảm dần).
  - Hai ô Số cuối và Chiều dài điền sẵn theo trạng thái hiện tại trên máy. Người dùng chỉ sửa **một** trong hai ô.
  - Kết quả: cập nhật mốc, giữ nguyên `id`. Chiều dài > 0 thì `ACTIVE`, bằng 0 thì `HET`.
- **Cuộn lẻ mới (loại 4):** Số đầu và Số cuối đều nhập được, điền sẵn `SoDauThucTe`/`SoCuoiThucTe`. Chiều dài = |cuối − đầu|, phải > 0.
  - Khi bấm Sửa, hệ thống chạy lại đúng các điều kiện C1–C10 (mục 7.3) với mốc mới.
  - Nếu vẫn không đủ điều kiện thì báo lý do và giữ lỗi.
- **Chỉ nhận số nguyên ≥ 0.** Số cuối tính ra bị âm thì từ chối.
- Giữ lại số kiểm kê gốc: cột "Kiểm kê" lấy giá trị gốc lúc duyệt. Số gốc nằm trong nhật ký (`TruocJson` của sự kiện duyệt).

### 8.4. Luồng bấm Sửa

1. Gọi **đọc trước** cho dòng đó. Kết quả gồm: tồn hiện tại, chênh lệch, kế hoạch bị thiếu, dấu phiên bản (phiên bản dòng + tồn hiện tại của đối tượng).
2. Hỏi: "<LOT/Qr>: tồn X → Y (ghi thêm ±Z <cuộn/kiện/m>). Đồng ý?"
3. Nếu làm thiếu tồn cho kế hoạch: hỏi "Nếu tiếp tục, kế hoạch một số SP sẽ bị xoá. Tiếp tục?". Chọn Không thì không ghi gì.
4. **Ghi** trong một giao dịch `BEGIN IMMEDIATE`, dùng `MaLanLuu` riêng cho lần sửa này:
   - kiểm tra lại người thao tác, đợt còn sửa được, dòng vẫn `LOI_TON_0`, dấu phiên bản;
   - xóa kế hoạch nếu cần;
   - ghi phiếu hoặc cập nhật mốc / tồn hiệu lực;
   - dòng chuyển `DA_AP_DUNG`, `PhienBan+1`;
   - ghi nhật ký. Ghi chú lưu vào `GhiChu` của sự kiện.
   - Nếu không còn dòng `LOI_TON_0` nào thì đợt chuyển `DA_DUYET`. **Không đổi cờ.**
5. Dữ liệu đã thay đổi: báo "Dữ liệu đã thay đổi" và tải lại dòng. Lỗi ở dòng này chỉ hủy giao dịch của dòng này.

## 9. Schema: `database/Migration_KiemKe_Duyet_20261219.sql`

Áp lên **bản sao**, sau `Migration_KiemKe_20261217.sql`. Trước khi áp, chạy `database/KIEM_TRA_SCHEMA_KIEMKE_DUYET.sql` (đếm số mục đã có trên tổng số mục):
- 0/N: áp.
- Từ 1 đến N−1 trên N: dừng, chẩn đoán.
- N/N: chỉ xác minh.

Migration tự quản giao dịch, gặp lỗi đầu tiên thì dừng.

1. **Dựng lại `B2DieuChinhLanLuu`:**
   - Thêm `LoaiNghiepVu TEXT NOT NULL DEFAULT 'EDIT_B3' CHECK (LoaiNghiepVu IN ('EDIT_B3','KIEM_KE'))`.
   - Thêm `KiemKeKho_ID INTEGER NULL REFERENCES KiemKeKho(id)`.
   - `KeHoach_ID` cho phép NULL, kèm `CHECK (LoaiNghiepVu='KIEM_KE' OR KeHoach_ID IS NOT NULL)` và `CHECK (LoaiNghiepVu<>'KIEM_KE' OR KiemKeKho_ID IS NOT NULL)`.
   - Dữ liệu cũ nhận `EDIT_B3`.
2. **Dựng lại `B2DieuChinhSuKien`:**
   - Mở `CHECK Loai` thêm `KK_NHAP_DIEU_CHINH`, `KK_DIEU_CHINH_CUON_LE`, `KK_KHOI_PHUC_CUON_LE`, `KK_XAC_NHAN_TON`, `KK_DIEU_CHINH_CHO_XUAT`, `KK_XAC_NHAN_CHO_XUAT`, `KK_GHI_NHAN_LOI`. *(Thêm `KK_GHI_NHAN_LOI` để ghi các dòng lỗi lúc duyệt là quyết định của tôi.)*
   - Thêm `KiemKeKhoChiTiet_ID INTEGER NULL REFERENCES KiemKeKhoChiTiet(id)`.
   - Giữ `AUTOINCREMENT` cùng giá trị trong `sqlite_sequence`.
3. **Bảo toàn khi dựng lại hai bảng:**
   - toàn bộ dữ liệu;
   - chỉ mục `IX_B2SuKien_Cuon`;
   - 6 trigger cấm sửa/xóa (`TR_B2LanLuu_*`, `TR_B2SuKien_*`, `TR_B2KetQua_*`);
   - khóa ngoại từ `B2DieuChinhSuKien`/`B2DieuChinhKetQua` tới `MaLanLuu`.

   Cách làm: tắt `foreign_keys` → tạo bảng mới → chép dữ liệu → xóa bảng cũ → đổi tên → tạo lại chỉ mục/trigger → `PRAGMA foreign_key_check` → bật lại `foreign_keys`.
4. **Chỉ mục:**
   - `CREATE UNIQUE INDEX UX_KK_Active ON KiemKeKho((1)) WHERE TrangThai IN ('DANG_KIEM_KE','DA_XAC_NHAN')`.
   - `KiemKeKhoChiTiet(LichSuCat_ID)`, `KiemKeKhoChiTiet(LichSuLayCuon_ID)`.
   - `B2DieuChinhSuKien(Loai, DoiTuong, DoiTuong_ID)`.
5. Không đổi `KiemKeKho`/`KiemKeKhoChiTiet`, ngoài việc thêm chỉ mục.

**Cổng trước sản xuất** (ngoài phạm vi, chỉ ghi lại): migration phải đồng bộ cho mọi ứng dụng dùng chung CSDL (Android, Laravel, cầu nối B3 PHP) **trước** khi phát sinh phiếu kiểm kê.

## 10. Cách xây dựng

### 10.1. Các cách đã cân nhắc cho việc xóa kế hoạch trong cùng giao dịch (chủ dự án chọn A)

- **A. (chọn)** Tách phần thân của `LapKeHoachCatDay_DB.XoaDong` thành một hàm `internal static` nhận `(conn, tx, …)`, đặt ngay trong `LapKeHoachCatDay_DB.cs`.
  - `XoaDong` cũ mở giao dịch rồi gọi hàm mới, nên hành vi B2 không đổi.
  - Giao dịch duyệt và giao dịch sửa gọi hàm mới.
  - Ưu: chỉ một nơi giữ quy tắc xóa, có test hồi quy `LapKeHoachCatDay.ChiTiet`.
- **B.** Chép năm hàm xóa sang `BaoCaoKiemKeKho_DB.cs`. Không đụng file B2, nhưng có hai bản giống nhau, dễ lệch theo thời gian.
- **C.** Gọi `XoaDong` trước rồi mới mở giao dịch duyệt. Sai yêu cầu "tất cả hoặc không gì cả": lỗi ở dòng 999 thì kế hoạch đã mất mà tồn không đổi.

### 10.2. Phân bổ mã

| File | Nội dung |
|---|---|
| `ConfigApp_DB.cs` | Hàm ghi cờ (`'true'`/`'false'`), có bản nhận `(conn, tx)`. `UPDATE … WHERE Ten='KiemKeKho'`, số dòng bị ảnh hưởng ≠ 1 thì ném lỗi. |
| `LapKeHoachCatDay_DB.cs` | Chỉ tách hàm theo 10.1. Không thêm điều kiện cờ. |
| `BaoCaoKiemKeKho_DB.cs` | Đọc danh sách đợt và người kiểm kê; tìm kiếm; bắt đầu/tiếp tục/hủy đợt kèm bật cờ; tắt cờ (gọi `ConfigApp_DB`); đọc trước và ghi duyệt; đọc danh sách lỗi; đọc trước và ghi sửa từng dòng. Phép tính mục tiêu/chênh lệch nằm ở đây, vì phải tính lại bên trong giao dịch. |
| `BaoCaoKiemKeKho_Model.cs` | Dòng hiển thị, yêu cầu/kết quả đọc trước và ghi, dòng lỗi, dấu phiên bản. |
| `UC_BCTonKho.cs` | Luồng màn hình: quyền, nạp cờ, `cbxNguoiKK`, tìm kiếm, cột, màu, ô tích, các hộp hỏi, gọi duyệt, mở form lỗi. |
| `Frm_DS_LoiKiemKe.cs` | Cột, khóa ô, tính thử Số cuối/Chiều dài/Hướng, các hộp hỏi, gọi sửa. |

- Mẫu cách làm (đọc trước/ghi, `MaLanLuu`, dấu yêu cầu, nhật ký): `ExecutionEdit_DB.*.cs`.
- Không sửa `.Designer.cs`, `.resx`, `.csproj`. Vì vậy file test mới không phải file C# và không cần khai báo.

### 10.3. File mới được phép (chủ dự án đồng ý 19/12)

- `docs/superpowers/specs/2026-12-19-duyet-kiem-ke-va-bat-tat-co-design.md` (file này)
- `docs/superpowers/plans/2026-12-19-duyet-kiem-ke-va-bat-tat-co.md`
- `database/Migration_KiemKe_Duyet_20261219.sql`
- `database/KIEM_TRA_SCHEMA_KIEMKE_DUYET.sql`
- `tests/KiemKe.Duyet.Tests.ps1`, `tests/KiemKe.SuaLoi.Tests.ps1`, `tests/KiemKe.CoKhoa.Tests.ps1`

Ngoài ra chỉ được **sửa** `tests/KiemKe.TestSupport.ps1`, để áp thêm migration mới vào fixture.

## 11. Kiểm thử (TDD: viết test trước, chạy trên fixture tạm)

**`KiemKe.CoKhoa`:**
- Ghi cờ true/false. Đọc lại bằng `KiemKeKhoDangBat` cho cùng kết quả.
- Tạo đợt hôm nay `KK-yyyy-MM-dd`. Tiếp tục đợt đang kiểm kê.
- Ngày khác hôm nay mà không có đợt thì từ chối. Ngày đã duyệt thì bật cờ mà không tạo đợt.
- Hủy đợt cũ chưa duyệt khi tạo đợt mới, cùng giao dịch với việc bật cờ.
- Bỏ Khoá không hủy đợt.
- Hai lần tạo đợt cùng lúc thì một lần bị chặn.
- Người không có quyền thì bị từ chối.
- B1–B5 không chứa điều kiện cờ.

**`KiemKe.Duyet`:**
- Ma trận cuộn chẵn ở mục 7.3.
- Cuộn lẻ:
  - sửa mốc, sửa chiều dài, cả hai hướng;
  - `HET` 1500 → 1700/1300;
  - lỗi thì đưa về `HET` mà vẫn giữ `SoDau`;
  - nhập đặc biệt cuộn mới; khôi phục cuộn.
- Chờ xuất: đạt, lỗi, không quét.
- Đợt 900 đạt + 100 lỗi: ghi một lần, đợt thành `DA_DUYET_CO_LOI`.
- Lỗi ở dòng 999 hoặc lỗi nhật ký: hủy toàn bộ, đợt giữ `DANG_KIEM_KE`.
- Nhóm mâu thuẫn chặn duyệt.
- Kế hoạch thiếu 10:
  - chưa đồng ý xóa: không ghi gì;
  - đồng ý: xóa phần chưa thực hiện ở mọi kế hoạch giữ đối tượng, trong cùng giao dịch;
  - lỗi sau khi đã xóa: kế hoạch còn nguyên.
- Dữ liệu đổi giữa lúc đọc trước và lúc ghi: hủy giao dịch.
- Gửi lại cùng `MaLanLuu`: không ghi trùng phiếu.
- Dòng không ai quét được ghi thêm vào bảng.
- Kiểm tra sau khi ghi.
- Thời gian theo ISO UTC.
- Cờ không bị tự tắt.

**`KiemKe.SuaLoi`:**
- 0 → nhập 10, xuất 5 → đếm 25 → +20 = 25.
- Chênh lệch âm. Chênh lệch 0 thì không có phiếu nhưng dòng vẫn "Đã sửa".
- Cuộn lẻ sửa Số cuối / Chiều dài. Hướng bắt buộc khi hai mốc bằng nhau. Từ chối số âm và số thập phân.
- Cuộn lẻ mới. Loại 5–7 bị từ chối.
- Dòng 1 và 2 ghi thành công, dòng 3 lỗi: chỉ hủy dòng 3.
- Gửi lại không ghi trùng.
- Đợt không sửa được bị từ chối:
  - có đợt mới hơn đang kiểm kê;
  - có đợt mới hơn đã duyệt;
  - đợt mới hơn bị hủy thì đợt cũ sửa được trở lại.
- Sửa được khi cờ tắt.
- Hết lỗi thì đợt chuyển `DA_DUYET` và cờ giữ nguyên.
- Còn lỗi loại 5–7 thì đợt giữ `DA_DUYET_CO_LOI`.
- Làm thiếu kế hoạch thì xóa trong cùng giao dịch.

**Migration (dùng Python, theo mẫu `tests/test_kiemke_migration.py`):**
- Kiểm tra số mục 0/N và N/N.
- Bảo toàn dữ liệu, trigger, khóa ngoại, chỉ mục, giá trị `sqlite_sequence`.
- Nhật ký vẫn bất biến.
- `ExecutionEdit` vẫn ghi được với `LoaiNghiepVu` mặc định.

**Hồi quy:** 16 script ở handoff mục 7, chạy sau mỗi bước, cộng 3 script mới.

## 12. Chỗ thay thế handoff

| Handoff nói | Thiết kế này |
|---|---|
| Kế hoạch B2 giữ nguyên khi thiếu tồn | Hỏi. Chọn Có thì xóa phần chưa thực hiện của dòng thiếu ở mọi kế hoạch, cùng giao dịch. Chọn Không thì không ghi gì. Áp dụng cho cả KK4 và KK5. |
| Android tạo đợt (KK1) và chốt danh sách (KK3) | C# tạo đợt khi tích Khoá. Bấm Duyệt là chốt. Không dùng `DA_XAC_NHAN`. |
| KK5 cuộn chẵn: nhập số cuộn cũ đã xác minh (+45) | Nhập số đếm được trên kệ bây giờ. Hệ thống tự tính chênh lệch với tồn hiện tại. |
| Sửa chiều dài thì giữ `SoDau`; sửa một mốc thì giữ chiều dài | Số đầu luôn cố định. Sửa Số cuối thì tính lại chiều dài; sửa Chiều dài thì tính lại Số cuối. |
| Lỗi kỹ thuật giữ `DA_XAC_NHAN` | Giữ `DANG_KIEM_KE` |

## 13. Phần để người làm tự quyết

- Tên hàm, tên lớp model, tên mã lỗi.
- Cách băm dấu phiên bản. Điều kiện bắt buộc: dấu phải bao gồm mọi dữ liệu đầu vào ảnh hưởng tới mục tiêu, chênh lệch hoặc kế hoạch thiếu.
- Cách gom câu truy vấn cho nhanh với khoảng 1.000 dòng. Đo thời gian khóa ghi và ghi lại.
- Chú thích nội dung lỗi khi rê chuột trên lưới chính.
- Bố cục `TruocJson`/`SauJson` của nhật ký.
