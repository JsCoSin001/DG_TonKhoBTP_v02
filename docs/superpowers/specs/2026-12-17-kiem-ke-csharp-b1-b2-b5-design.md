# THIẾT KẾ — TƯƠNG THÍCH KIỂM KÊ KHO, PHẦN C# (B1, B2, B5)

- Dự án: DG_TonKhoBTP_v02
- Ngày: 17/12/2026
- Trạng thái: **TRÌNH DUYỆT** — chưa viết code, chưa migration, chưa chạy kiểm thử.
- Căn cứ:
  - `HANDOFF_KiemKeKho_Android_FINAL_2026-12-16_B1-B5.md` (mục 2, 3, 5, 6, 14.1, 14.2, 14.5, 14.6) và phụ lục `PHU_LUC_HANDOFF_KiemKeKho_Schema_VanHanh_B1-B5.md`.
  - Đặc tả đang hiệu lực `docs/superpowers/specs/2026-12-11-b1-b5-design.md` (gọi tắt "đặc tả 11/12"). Chỗ nào bị quyết định mới thay thế thì ghi rõ ở mục 5.
  - Các quyết định của chủ nghiệp vụ trong trao đổi ngày 17/12 (Câu 1–7), ghi ở mục 5.
- Quy tắc ưu tiên: quyết định mới nhất của chủ nghiệp vụ thắng; sau đó đến handoff FINAL; sau đó đến đặc tả 11/12.

## 1. Mục đích và lý do

Tính năng Kiểm kê kho thành phẩm (KK1–KK5, làm sau) sẽ ghi **phiếu nhập điều chỉnh có dấu** (`LoaiNhapKho='KIEM_KE'`, `TTCuonDay.SoCuon` âm hoặc dương) để đưa tồn cuộn chẵn về số đếm thực tế, ví dụ nhập 49, đếm 45 thì ghi phiếu −4.

Mã C# hiện tại không đọc được loại phiếu này: nhiều truy vấn lọc `SoCuon > 0` hoặc kẹp `Math.Max(0, …)` từng nguồn (xem `LapKeHoachCatDay_DB.cs`, `BC_TonKho_DB.cs`, `TonDau_DB.cs`). Nếu có phiếu −4 thì B2 và B5 vẫn báo 49, B1 cho phép xóa phiếu gốc làm lệch kết quả kiểm kê, và người dùng có thể đang lập kế hoạch trong lúc kho đang đếm.

Đợt này làm cho ba chức năng C# **B1 (nhập kho), B2 (lập kế hoạch cắt dây), B5 (báo cáo tồn kho thành phẩm)** hiểu đúng phiếu có dấu, bảo vệ phiếu kiểm kê, và đọc cờ `KiemKeKho` để vô hiệu hóa chức năng khi đang kiểm kê. Chính các chức năng kiểm kê, Android và Laravel làm ở đợt sau.

## 2. Mục tiêu, ngoài phạm vi, phản mục tiêu

**Mục tiêu**
1. Có cấu trúc database (trên bản sao) cho phiếu KIEM_KE và cờ `KiemKeKho`.
2. Một quy tắc tính tồn có dấu duy nhất, dùng chung cho B1, B2, B5: 49 nhập, phiếu −4 thì mọi nơi báo 45.
3. B1: hiển thị loại phiếu; chặn sửa/xóa phiếu KIEM_KE và phiếu thường nằm trong nhóm đã kiểm kê (ở tầng ghi); không in tem từ phiếu âm.
4. B2: tính tồn thực tế, đặt trước, khả dụng, thiếu theo số có dấu ở mọi đường đọc và lúc lưu.
5. B5: tổng, chi tiết, Excel cùng một con số; chỉ tiêu hàng chờ xuất đọc kết quả kiểm kê hiệu lực.
6. Cờ `KiemKeKho = true` thì: tab Thành Phẩm của B1, màn hình lập kế hoạch cắt dây (B2), nhóm "Tồn kho TP" của B5 hiện thông báo và không hoạt động.
7. Xóa đường báo cáo tồn cũ không còn được gọi.

**Ngoài phạm vi (không làm trong đợt này)**
- Android và Laravel, kể cả `SimplePlanRepository.php::inventory`.
- B3 và B4 phía C# (`ExecutionEdit_DB.*`, xuất kho, in tem) ngoài việc **không làm hỏng** chúng.
- KK1–KK5: tạo đợt, quét, xác nhận, duyệt, xử lý lỗi; chức năng bật/tắt cờ; màn hình duyệt tồn kho.
- Mở rộng ba bảng audit `B2DieuChinh*` và `B3PhienBanDuLieu` (thuộc luồng ghi của KK4/KK5).
- Phân quyền; TODO-B2-THIEU-TON-SAU-KIEM-KE; chuyển hoặc phân loại dữ liệu cũ.
- Tạo phiếu KIEM_KE từ B1 (phiếu này sẽ do KK4/KK5 tạo; trong đợt này chỉ tạo bằng dữ liệu kiểm thử).

**Phản mục tiêu (làm xong mà vẫn coi là thất bại)**
- B1, B2, B5 hiển thị ba con số khác nhau cho cùng một nhóm.
- Còn đường nào xóa hoặc sửa được phiếu KIEM_KE, hoặc làm lệch nhóm đã kiểm kê, mà không bị chặn ở tầng ghi.
- Đưa cờ vào logic ghi dữ liệu của B1–B5 (cờ chỉ điều khiển giao diện).
- Số âm hợp lệ bị che bằng 0 hoặc bị báo là lỗi dữ liệu.
- Kéo phạm vi sang Laravel/Android.

## 3. Ràng buộc

- .NET Framework 4.8, C# 8, `Nullable` bật, SQLite qua `System.Data.SQLite`. Mở kết nối bằng `DB_Base.OpenConnection()`.
- File mã UTF-8 có BOM; giữ nguyên để không hỏng tiếng Việt. Văn bản giao diện và chú thích bằng tiếng Việt.
- Không có msbuild trong Git Bash: build bằng Developer PowerShell. Kiểm thử là các script PowerShell nạp `DG_TonKhoBTP_v02.exe` đã build (xem `CLAUDE.md`).
- **Không chạy ứng dụng hoặc kiểm thử với database production** (đường dẫn trong `Settings.URL`). Chỉ dùng bản sao. Không commit file `.db`.
- Các file đang có thay đổi chưa commit của chủ dự án: `MainForm.cs`, `UC_KeHoach.Designer.cs`, `UC_KeHoach.resx`, `UC_BCTonKho.Designer.cs`. Chỉ chèn tối thiểu vào `MainForm.cs`; **không sửa các file Designer và resx**.
- Không thêm bảng tem, bảng tồn vật hóa, bảng điều tra lỗi (handoff mục 1). Không thêm cột Lot chuẩn hóa trước khi xác minh cách tách Lot thực tế (handoff mục 3.5).
- Cờ chỉ ẩn/vô hiệu giao diện; không thêm điều kiện cờ vào logic nghiệp vụ; không khóa phiên đang mở (handoff mục 2, 14.6).

## 4. Các phương án đã cân nhắc

| Phương án | Nội dung | Ưu / nhược |
|---|---|---|
| P1 — theo bước nghiệp vụ | Làm trọn B1, rồi B2, rồi B5; mỗi bước tự sửa công thức tồn của nó | Dễ hiểu, nhưng ba nơi dễ lệch nhau; trái yêu cầu "dùng cùng công thức" (handoff 14.5, 14.6) |
| **P2 — theo tầng (chọn)** | Cấu trúc database → quy tắc tồn có dấu dùng chung → áp vào B1, B2, B5 → cờ → xóa đường cũ → kiểm thử tổng hợp | Một nguồn sự thật cho công thức; khớp phương án A đã duyệt (handoff phụ lục, mục 14) và quyết định Q19=B của đặc tả 11/12 |
| P3 — B5 trước | B5 chỉ đọc nên an toàn, làm trước | Kiểm chứng dễ, nhưng B1, B2 vẫn sai trong lúc chờ và B5 chưa có quy tắc chung |

Chọn P2 theo phương án A đã duyệt. Người dùng chưa chọn phương án này trong trao đổi 17/12: đây là lựa chọn của người viết tài liệu (xem mục 9).

## 5. Quyết định đã chốt

| # | Quyết định | Nguồn |
|---|---|---|
| D1 | Chỉ sửa C#. Laravel làm sau; trước khi đưa vào sản xuất bắt buộc Laravel đã đồng bộ (`SimplePlanRepository.php::inventory`, handoff 14.2). Chức năng bật/tắt cờ và màn duyệt tồn kho chưa làm; các màn hình chỉ **đọc** cờ. | Câu 1 = B + bổ sung của chủ nghiệp vụ |
| D2 | Chặn sửa/xóa: (a) mọi phiếu KIEM_KE; (b) cuộn có lịch sử phía sau (đã có `CoLichSuDownstream`); (c) **thêm**: phiếu thường thuộc nhóm (SP + Lot + quy cách) đã có phiếu KIEM_KE và **được nhập trước** phiếu KIEM_KE mới nhất của nhóm (so theo mã phiếu) thì **khóa mọi sửa và xóa** (phương án A, Câu 8b), kể cả ghi chú. Muốn sửa sai thì tạo phiếu điều chỉnh bổ sung (làm ở KK5, đợt sau). Chặn ở tầng ghi, không chỉ ẩn nút. **Phiếu thường nhập *sau* lần kiểm kê không bị khóa** (chủ nghiệp vụ, Câu 8): vẫn sửa/xóa theo quy tắc cũ (chỉ còn chặn khi cuộn đã có lịch sử phía sau). | Câu 2 = B; Câu 8, 8b = A; handoff 14.1 |
| D3 | Không chuyển, không phân loại dữ liệu cũ. Dữ liệu B1–B5 cũ sẽ được xóa trên bản sao do chủ dự án chỉ định (theo thủ tục reset đã có ở đặc tả 11/12 mục TK08). Cột `LoaiNhapKho` được ghi đúng loại tại lúc tạo phiếu. | Câu 3 (đổi quyết định) |
| D4 | Cờ: đọc từ `ConfigApp` (`Ten='KiemKeKho'`, `GiaTri` TEXT `true`/`false`). Đọc **mỗi lần** người dùng bấm, không lưu đệm. Thiếu dòng cờ thì coi là `false`. Thông báo: "Chức năng bị vô hiệu hoá do đang kiểm kê kho", hiển thị bằng `FrmWaiting.ShowGifAlert`. Vị trí kiểm tra ở mục 6.6. | Câu 4, 7 |
| D5 | Phạm vi chặn của B5: chỉ nhóm "Tồn kho TP". Báo cáo NVL Đồng và BTP sản xuất giữ nguyên. | Câu 7 = B |
| D6 | Xóa đường báo cáo tồn cũ (`btnXemTonKho_Click1` và `TonKhoExcelReport_DB`) sau khi xác nhận không còn nơi gọi. **Thay thế** quy định "không sửa đường `btnXemTonKho_Click1`" của đặc tả 11/12 mục TK02. | Câu 6 = A; handoff 14.5 |
| D7 | Không viết lại kho; kế thừa tính tồn hiện hành (đặc tả 11/12 Q19=B). | đặc tả 11/12 |
| D8 | Bản C# cũ gặp phiếu âm, `AppVersion`, migration đồng bộ: không cần xử lý vì chưa có ứng dụng chạy sản xuất. Vẫn nằm trong danh sách kiểm tra trước sản xuất (mục 8). | Câu 5 |

## 6. Thiết kế

### 6.1 Cấu trúc database (migration trên bản sao)

Tạo file SQL theo mẫu `Migration_B4_20261208.sql` (có bước kiểm tra trước: đủ thì áp, thiếu một phần thì dừng, đã có thì xác minh, không áp lại). Nội dung:
1. `ConfigApp`: thêm dòng `Ten='KiemKeKho'`, `GiaTri='false'` nếu chưa có (`Ten` là UNIQUE).
2. Tạo hai bảng `KiemKeKho` và `KiemKeKhoChiTiet` đúng mục 7.1, 7.2 của handoff FINAL (bao gồm CHECK trạng thái, unique `MaDot`, unique `(KiemKeKho_ID, KhoaDoiTuong)`, FK `RESTRICT`). Lý do tạo ngay: các cột liên kết của `TTNhapKhoTP` cần bảng cha, và B5 đọc kết quả kiểm kê hàng chờ xuất. Hai bảng này sẽ rỗng cho tới khi KK2–KK5 được làm.
3. `TTNhapKhoTP`: thêm `LoaiNhapKho` (SAN_XUAT / TON_DAU / KIEM_KE, mặc định SAN_XUAT), `KiemKeKho_ID`, `KiemKeKhoChiTiet_ID`, `MaLanXuLy`. Phiếu KIEM_KE bắt buộc có đủ ba cột liên kết; unique có điều kiện `(KiemKeKhoChiTiet_ID, MaLanXuLy)` chỉ cho phiếu KIEM_KE. Nếu SQLite không cho thêm ràng buộc nhiều cột bằng `ALTER`, dùng trigger hoặc dựng lại bảng, cách nào ít rủi ro hơn; phải bảo toàn FK, trigger, index và dữ liệu.
4. Index đề xuất liên quan đợt này: `TTCuonDay(ThongTinNhapKho_ID, ChieuDai_1cuon)`, `TTNhapKhoTP(TTThanhPham_ID)` (kiểm tra index hiện có trước), `KiemKeKhoChiTiet(KiemKeKho_ID, TrangThaiApDung)`.
5. Kiểm tra sau áp: `PRAGMA foreign_key_check`, `PRAGMA integrity_check`, `EXPLAIN QUERY PLAN` cho các truy vấn mới.

Không đụng: ba bảng `B2DieuChinh*`, `B3PhienBanDuLieu` và trigger của chúng (để KK4/KK5 làm cùng luồng ghi).

Bản sao đã có dữ liệu cũ sẽ mang `LoaiNhapKho='SAN_XUAT'` mặc định, loại này **không đáng tin** với phiếu tồn đầu cũ; chỉ dùng cho kiểm thử, in cảnh báo ở bước kiểm tra trước. Việc xóa dữ liệu cũ do chủ dự án thực hiện hoặc cho phép từng lần, trên bản sao, không phải trên database gốc.

**Hình dạng phiếu KIEM_KE** (căn cứ handoff mục 3.1, 5, 6; dùng để dựng dữ liệu kiểm thử và viết quy tắc đọc):
- Phiếu điều chỉnh **cuộn chẵn**: mỗi dòng kiểm kê và mỗi lần xử lý có chênh lệch tạo đúng **một** `TTNhapKhoTP` loại KIEM_KE, có **một** `TTCuonDay` thuộc đúng **một** quy cách. `SoCuon` có dấu (ví dụ −4), `ChieuDai_1cuon` dương (ví dụ 200), `SoDau` và `SoCuoi` NULL, `TTCuonDay_CD_ID` NULL. `TTNhapKhoTP.TongChieuDai` có dấu (−4 × 200 = −800). Số mét của phiếu = `SoCuon × ChieuDai_1cuon`. Không có chênh lệch thì không tạo phiếu.
- Phiếu gắn vào `TTThanhPham_ID` nhỏ nhất hợp lệ trong nhóm (kể cả khi Bin đó hết tồn). Việc này **không** có nghĩa Bin đó thiếu hay thừa hàng vật lý.
- Nhập đặc biệt **cuộn lẻ mới** (kiểm kê thấy cuộn lẻ chưa ghi nhận): một `TTCuonDay` có `SoCuon = 1`, có `SoDau`/`SoCuoi`, kèm một `TonCuonLe`. Trong đợt này chỉ cần dữ liệu thử cho dạng này, vì B1 không tạo nó.

### 6.2 Quy tắc tồn có dấu dùng chung

Một nơi duy nhất định nghĩa công thức (đoạn SQL dùng chung hoặc một lớp tĩnh nhỏ, người triển khai chọn hình thức nhỏ nhất; không dựng tầng kiến trúc mới):

- **Chẵn**, theo nhóm SP + Lot + quy cách:
  `R = SUM(TTCuonDay.SoCuon có dấu) − SUM(LichSuLayCuon.SoLuong) − COUNT(DISTINCT TonCuonLe_ID chuyển từ CUON_CHAN hợp lệ)`.
  Tổng hợp từng nguồn **trước** khi join để không nhân bản. Không lọc `SoCuon > 0` trước khi cộng. Không kẹp 0 từng nguồn. Không bù số âm giữa nhóm khác nhau. Không cộng bảng audit.
- **Pool B2** (SP + quy cách) = tổng các nhóm Lot đã tính có dấu.
  `khả dụng = max(0, thực tế − đặt trước)`; `thiếu = max(0, đặt trước − thực tế)`. Pool có tồn 0 nhưng còn đặt trước vẫn phải nhận diện (xem 14.2).
- **Lẻ**: `abs(SoCuoi − SoDau)` theo `TonCuonLe_ID`, không theo Lot. ACTIVE nếu > 0, HET nếu = 0.
- **Nhất quán chuyển lẻ**: đối chiếu `TTCuonDay`, `TonCuonLe` và `LichSuCat` loại `CUON_CHAN` trước khi tính số chuyển lẻ. Nhập lẻ trực tiếp ở B1 không phải chuyển lẻ. Nếu nguồn và lịch sử mâu thuẫn thì **báo lỗi/cảnh báo**, không tự chọn công thức (ví dụ handoff: 49 nhập, 10 lấy, 6 reel liên kết nguồn chẵn nhưng chỉ 5 có lịch sử: không công bố 33 hay 34).
- Cách đếm chuyển lẻ thống nhất là `COUNT(DISTINCT TonCuonLe_ID)` (đặc tả 11/12 mục TK01); hiện `LayTonKhoExcelMoi` còn dùng cách đếm khác, phải đổi cho khớp.
- **Tổng nhóm âm** (ví dụ phiếu −10 trên nhóm chỉ còn 5): B2 và B5 hiển thị số âm thật kèm cảnh báo "tồn thô âm"; khả dụng = 0 nên không tạo được cam kết mới; không chặn các thay đổi không làm tăng cam kết; không tự hiệu chỉnh (handoff mục 5, ca A13).
- Nguồn âm (từ phiếu KIEM_KE) hợp lệ để tính tồn nhưng **không** được dùng để cấp phát hoặc gợi ý nguồn cho kế hoạch; nguồn thường có số âm hoặc lineage hỏng vẫn cảnh báo.

### 6.3 B1 — nhập kho và tồn đầu

Hàm cần xem (tìm lại theo tên, số dòng trong handoff chỉ tham khảo): `NhapKho_DB.cs` (`TimKiemNhapKhoTheoNgay`, `TimKiemNhapKhoTheoMaBin`, `TimKiemNhapKho`, `LayNhapKhoTheoIds`, `LayThongTinCuonDay`, `CapNhatNhapKho`, `XoaMotDong`, `NhapKho`, `SourceRemainingCte`, `LayTTCuonDayConLaiTheoTTThanhPhamId`, `CapNhatTTCuonDayCDTheoTTThanhPhamId`) và `TonDau_DB.cs` (`DocLotTonDau`, các truy vấn tồn, xóa `TTThanhPham`).

1. **Ghi loại phiếu**: nhập thường ghi `SAN_XUAT`; tạo tồn đầu ghi `TON_DAU`. Phiếu kiểm kê **không** do B1 tạo. Kiểm tra `SoCuon < 0` hiện có ở nhập thường giữ nguyên.
2. **Hiển thị**: các hàm tìm kiếm trả thêm loại phiếu, số cuộn và mét có dấu, liên kết đợt/dòng kiểm kê. Phiếu KIEM_KE hiển thị là "Kiểm kê", số âm không bị trình bày như lỗi nhập sản xuất. Không thêm báo cáo mới.
3. **Chặn sửa/xóa** theo D2, trong cùng giao dịch ghi, bằng cách mở rộng chính hàm kiểm tra phía sau hiện có (`CoLichSuDownstream` và hàm `LayTrangThaiTTCuonDayDeSua`) thêm dấu hiệu "phiếu thường nhập trước phiếu KIEM_KE mới nhất của nhóm" (khóa toàn bộ sửa và xóa của phiếu đó; phiếu nhập sau không bị ảnh hưởng). Gồm cả việc xóa `TTThanhPham` cha (CASCADE `TTThanhPham → TTNhapKhoTP → TTCuonDay → TonCuonLe`) và đổi `MaBin` / sản phẩm / quy cách làm lệch nhóm. Thông báo lỗi nói rõ lý do và hướng dẫn "dùng phiếu điều chỉnh".
4. **`TonDau_DB.DocLotTonDau`**: chỉ dựng chi tiết từ phiếu `TON_DAU`; phiếu KIEM_KE không làm mất điều kiện "đúng một dòng". Không in tem từ phiếu âm hoặc phiếu điều chỉnh; không coi phiếu điều chỉnh là cuộn vật lý. Các truy vấn tồn đang lọc dương hoặc kẹp từng nguồn dùng quy tắc 6.2.
5. **Nguồn sản xuất**: phiếu KIEM_KE chẵn luôn có `TTCuonDay_CD_ID = NULL`, không làm giảm số đã nhập sản xuất, không mở lại `ChieuDaiSau`. Không suy loại nguồn cũ chỉ từ mốc hoặc FK NULL.

### 6.4 B2 — lập kế hoạch cắt dây

Hàm cần xem trong `LapKeHoachCatDay_DB.cs`: `TimGoiYAsync`, `LayKhoBatch`, `LayTonCuonChanTheoTTThanhPhamBatch`, `LayTonCuonChan`, `LayTonCuonChanTheoTTThanhPham`, `LamMoiTonChoCacDong`, `LuuKeHoachBatch`, `LuuDong`. Rà **toàn bộ đường đọc và kiểm tra khi lưu**, không chỉ lưới hiển thị.

1. Mọi nơi đang lọc `SoCuon > 0` hoặc `Math.Max(0, …)` từng nguồn chuyển sang quy tắc 6.2.
2. Tách rõ: tồn thực tế; đặt trước chưa thực hiện (lấy nguyên còn lại + nhóm cắt từ chẵn chưa thực hiện, không tính trùng nhóm đã chuyển lẻ); khả dụng; thiếu.
3. Hiển thị thiếu khi đặt trước > thực tế (ví dụ đặt trước 80, thực tế 70 thì thiếu 10, khả dụng 0). Pool tồn 0 mà còn đặt trước vẫn hiện.
4. Khi **sửa** kế hoạch, giữ quy tắc loại trừ chính kế hoạch đang sửa; không giải phóng đặt trước của kế hoạch khác.
5. **Lúc lưu**, kiểm tra lại trong giao dịch; không cho tạo cam kết mới vượt khả dụng. Kế hoạch cũ đang thiếu thì giữ nguyên, không tự sửa hoặc hủy. Việc cho sửa giảm một kế hoạch đang thiếu **không bị khóa vô lý**; cách cụ thể người triển khai kiểm chứng với logic hiện có (handoff 14.2).
6. Cuộn lẻ HET không được cấp phát mới.
7. **Tiến độ (`GanTienDoXuat`)**: giữ tiến độ lịch sử thực hiện/xuất; phân biệt kiện **thiếu** (tồn hiệu lực = 0 theo kết quả kiểm kê) với kiện còn chờ xuất. Phần đọc kết quả kiểm kê hiệu lực dùng chung với B5 (6.5) và rơi về lịch sử gốc khi chưa có dữ liệu kiểm kê.

### 6.5 B5 — báo cáo tồn kho thành phẩm

Hàm cần xem trong `BC_TonKho_DB.cs`: `WholeSql`, `ReadSelected`, `ReadProduct`, `LayTonKhoExcelMoi`, `LayChiTietTonAsync`, `ApplyReservations`, `WholeWaitingMetSql`, `PartialWaitingMetSql`, cùng model và xuất Excel.

1. Sửa **cả tổng hợp và chi tiết** (drill-down), không chỉ Excel tổng: phiếu KIEM_KE âm hợp lệ góp số âm; tổng theo nhóm Lot trước pool; chi tiết cộng lại bằng đúng tổng. Mọi đường (bảng, chi tiết `Frm_ChiTietTonKho`, Excel) dùng cùng kết quả cho cùng bộ lọc.
2. Số âm hợp lệ không báo lỗi giả; nguồn thường âm hoặc lineage hỏng vẫn cảnh báo.
3. Giữ năm chỉ tiêu và nhãn của đặc tả 11/12 (Tồn nguồn, Lưu kho, Tổng tồn, Đặt trước, Khả dụng). Khả dụng âm do thiếu đặt trước là chênh lệch cảnh báo, không phải tồn âm khả dụng.
4. **Chỉ tiêu hàng chờ xuất (`ChieuDaiLuuKho`)**: đọc kết quả kiểm kê hiệu lực gần nhất đã commit, theo `LichSuCat.id` hoặc `LichSuLayCuon.id`, bao gồm `LOI_TON_0` và `MAC_DINH_0`; không cộng vào tồn nguồn khả dụng; không cộng lại nguồn đã trừ. Chưa có dòng kiểm kê nào thì dùng lịch sử gốc (hành vi hiện tại). **Định nghĩa "hiệu lực"** (do người viết chốt từ handoff mục 8, 9): lấy dòng `KiemKeKhoChiTiet` mới nhất theo `KiemKeKho.ThoiGianDuyet` mà đợt ở trạng thái `DA_DUYET` hoặc `DA_DUYET_CO_LOI` và dòng có `TrangThaiApDung` là `DA_AP_DUNG` hoặc `LOI_TON_0`; dòng `CHO_DUYET` bỏ qua. Giá trị hiệu lực = 0 nếu `LOI_TON_0` hoặc `TrangThaiKiemDem = 'MAC_DINH_0'`, ngược lại là số liệu thực tế đã lưu (`ChieuDaiThucTe` cho đoạn cắt, `SoLuongThucTe` cho kiện nguyên). Viết thành hàm đọc thật và kiểm thử bằng dòng dựng tay, không làm bản giả; bảng rỗng thì rơi về lịch sử gốc. Ví dụ minh họa của handoff: nguồn 1000 m + chờ xuất 300 m đổi thành 280 m thì tổng 1300 chuyển thành 1280; nguồn không bị trừ lần hai.
5. Rà các bộ lọc hết tồn (`cbxKieuTon`), tìm kiếm, tổng mét và số cuộn theo quy cách cho khớp quy tắc 6.2.
6. **Xóa đường cũ** (D6): bỏ `btnXemTonKho_Click1` trong `UC_BCTonKho.cs`, bỏ `TonKhoExcelReport_DB.cs` và dòng `Compile Include` trong `.csproj`. Trước khi xóa, tìm toàn bộ nơi gọi trong dự án. Hiện thấy duy nhất: `UC_BCTonKho.cs` (chính hàm bị xóa), `BC_TonKho_DB.cs` (chỉ là chú thích), và `tests/UC_BCTonKho.Acceptance.cs` dòng 228 (bài kiểm thử gọi `LayTonKhoLo`/`LayTonKhoCuon`; phải sửa bài này). Nếu phát hiện nơi gọi khác thì dừng và báo.

### 6.6 Cờ `KiemKeKho` — vị trí kiểm tra

Thêm vào `ConfigApp_DB.cs` một hàm đọc cờ (tên do người triển khai đặt, ví dụ trả về `bool`): đọc `GiaTri` của `Ten='KiemKeKho'`, so sánh `true` không phân biệt hoa thường; thiếu dòng hoặc giá trị khác thì trả `false`. Cùng một hàm và một thông báo cho cả ba nơi dưới đây.

| Chức năng | Vị trí kiểm tra | Khi cờ = true |
|---|---|---|
| B1 — nhập kho thành phẩm | `UC_NhapKho`: sự kiện chọn trang của `tabThanhPham` (là `TabControl`). Trang cần chặn là `tabNhapTP` ("Thành Phẩm"). | Hủy việc chuyển trang, hiện thông báo; người dùng ở lại trang "Nguyên vật liệu" (`tabNhapNVL`, không bị ảnh hưởng). |
| B2 — lập kế hoạch cắt dây | `MainForm.btnXuatKho_Click` (nút "LẬP KH CẮT DÂY", mở `UC_LapKeHoachCatDay`): kiểm tra cờ **ngay sau** bước kiểm tra đăng nhập (`UserContext.IsAuthenticated`) và trước khi tạo màn hình. | Hiện thông báo, không mở màn hình. Đã được chủ nghiệp vụ xác nhận (Câu 9). |
| B5 — nhóm "Tồn kho TP" | `UC_BCTonKho.btnXemTonKho_Click` (cả khi tick "Xuất Excel") và `btnTaoBC_Khach_Click`. | Hiện thông báo, không chạy truy vấn. Nhóm "Báo cáo NVL Đồng" và "Báo cáo BTP" không bị chặn. |

Thông báo: nội dung "Chức năng bị vô hiệu hoá do đang kiểm kê kho", tiêu đề "THÔNG BÁO", biểu tượng cảnh báo, qua `FrmWaiting.ShowGifAlert` (đã dùng khắp dự án, ví dụ `UC_BCTonKho.cs`). Cờ không xuất hiện trong bất kỳ hàm của `*_DB.cs`.

Đã rà các đường vào khác (tìm toàn bộ lời gọi trong dự án): `UC_NhapKho` chỉ được tạo từ `MainForm`; `UC_NhapKhoTP` chỉ được tạo trong `UC_NhapKho` (trang Thành Phẩm); `Frm_NhapKhoTP_TheoNgay` mở từ `UC_NhapKhoTP`; `Frm_TaoTonDau` (tạo tồn đầu) mở từ `Frm_NhapKhoTP_TheoNgay`; `Frm_ChiTietTonKho` chỉ mở từ `UC_BCTonKho` (nhóm Tồn kho TP). Màn hình luôn mở ở trang Nguyên vật liệu nên sự kiện chọn trang luôn xảy ra khi người dùng sang Thành Phẩm. Vậy ba vị trí trong bảng là đủ.

Hành vi theo thiết kế: phiên đã ở trang Thành Phẩm hoặc đã mở màn hình trước khi cờ bật vẫn làm việc được cho đến lần bấm tiếp theo (khớp handoff mục 2: cờ chỉ ẩn giao diện, không khóa phiên đang mở).

**Đã chốt (Câu 9):** nút "LÊN KẾ HOẠCH" (`btnKeHoach_Click`, mở `UC_KeHoach`) là kế hoạch khác, **không** thuộc B2 và không bị khóa. Màn hình B2 thật là `UC_LapKeHoachCatDay`, mở từ nút "LẬP KH CẮT DÂY"; cờ được kiểm tra ngay sau bước kiểm tra đăng nhập. Hệ quả chấp nhận: khóa nút này cũng chặn đường vào C# của B3 và B4 (form `Frm_ChiTietThucHienKeHoach` mở từ chính màn hình này), khớp ý "cắt dây, xuất kho không hiển thị khi kiểm kê".

## 7. Thứ tự làm và kiểm thử

Mỗi bước theo TDD (viết kiểm thử thất bại trước, rồi sửa), chạy trên bản sao, ghi lại log kiểm chứng. Kế thừa các script hiện có trong `tests/` (`B1B5.Stock.Tests.ps1`, `LapKeHoachCatDay.*`, `UC_BCTonKho.*`, `TaoTonDau.Tests.ps1`, …), bổ sung dữ liệu có phiếu KIEM_KE. Dữ liệu mẫu hiện không có lịch sử lấy nguyên hoặc chuyển lẻ nên phải dựng.

| Bước | Việc | Điều kiện xong |
|---|---|---|
| 1 | Migration 6.1 trên bản sao; kiểm tra FK, integrity, index | Đủ/thiếu/đã có đều xử lý đúng; dữ liệu và trigger cũ còn nguyên |
| 2 | Quy tắc tồn có dấu 6.2 + kiểm thử độc lập bằng SQL | Các ca TC1–TC4 bên dưới đạt |
| 3 | B1 (6.3) | TC5–TC7 đạt |
| 4 | B2 (6.4) | TC8–TC10 đạt |
| 5 | B5 (6.5), kể cả xóa đường cũ | TC11–TC13 đạt; build thành công |
| 6 | Cờ (6.6) | TC14 đạt |
| 7 | Chạy lại toàn bộ kiểm thử B1–B5 hiện có | Không hồi quy |

**Ma trận nghiệm thu** (số liệu lấy từ handoff, là ví dụ minh họa, chưa chạy):

| TC | Tình huống | Kết quả mong đợi |
|---|---|---|
| 1 | Nhập 49 (7+20+20+2), phiếu KIEM_KE −4 | B2, B5 bảng, chi tiết, Excel: đều 45 |
| 2 | Kiểm 52 (phiếu +3) | Đều 52 |
| 3 | 49 nhập, phiếu −4, lấy nguyên 45 | Tồn nhóm 0 dù nguồn dương riêng còn 4; B2 không đề xuất nguồn còn 4 như khả dụng |
| 4 | Số âm hợp lệ | Không bị báo là lỗi nguồn; nguồn thường âm hoặc lineage hỏng vẫn có cảnh báo; 49 nhập, 10 lấy, 6 reel chuyển lẻ nhưng chỉ 5 có lịch sử: báo mâu thuẫn, không công bố 33 hoặc 34 |
| 5 | B1: sửa hoặc xóa phiếu KIEM_KE | Bị chặn ở tầng ghi (gọi thẳng hàm DB cũng bị chặn) |
| 6 | B1: xóa hoặc sửa bất kỳ trường nào (số cuộn, chiều dài, mã Bin, quy cách, ghi chú) của phiếu "2 cuộn" nhập trước phiếu −4 cùng nhóm | Bị chặn hoàn toàn với thông báo hướng dẫn phiếu điều chỉnh (Câu 8b = A); phiếu thuộc nhóm khác vẫn xóa được; phiếu thường nhập **sau** phiếu −4 vẫn sửa/xóa được nếu cuộn chưa có lịch sử phía sau |
| 7 | B1: hiển thị và tồn đầu | Cột loại phiếu đúng, −4 hiển thị là "Kiểm kê"; tồn đầu có thêm phiếu KIEM_KE vẫn tra cứu đúng; không in tem từ phiếu âm; xóa `TTThanhPham` cha không làm mất phiếu KIEM_KE |
| 8 | B2: đặt trước 80, thực tế 70 | Thiếu 10, khả dụng 0 |
| 9 | B2: pool tồn 0, đặt trước 15 | Vẫn nhận diện thiếu |
| 10 | B2: sửa giảm kế hoạch; cuộn HET | Không tính trùng đặt trước; cuộn HET không được cấp phát mới; dữ liệu cũ trước kiểm kê bị phát hiện lúc lưu |
| 11 | B5: tổng, chi tiết, Excel | Cùng 45 cho cùng bộ lọc |
| 12 | B5: hàng chờ xuất có kết quả kiểm kê, và chưa có | Có: đọc hiệu lực, không cộng vào tồn nguồn; chưa có: dùng lịch sử gốc |
| 13 | Xóa đường cũ | Build thành công, không còn tham chiếu, `UC_BCTonKho.Acceptance.cs` đã cập nhật |
| 14 | Cờ | Cờ true: tab Thành Phẩm, màn B2, nút "Báo cáo tồn (Bảng)" bị chặn và DB không đổi; trang NVL, NVL Đồng, BTP vẫn dùng được; cờ false hoặc thiếu dòng: không chặn |

## 8. Việc để lại cho người triển khai và điều kiện trước sản xuất

**Để người triển khai quyết (không cần hỏi lại):** tên hàm, tên cột phụ, hình thức chia sẻ quy tắc 6.2, cách thêm ràng buộc nhiều cột trên SQLite, nội dung chi tiết thông báo lỗi, cách nhận diện nhóm Lot bằng logic tách Lot hiện có (không thêm cột Lot chuẩn hóa), cách sửa giảm kế hoạch đang thiếu (kiểm chứng với logic hiện có).

**Cổng bắt buộc trước khi dùng sản xuất (hoãn, không làm đợt này):** Laravel đồng bộ công thức (`SimplePlanRepository.php`, `InventoryRepository.php`); B3 bảo vệ mốc kiểm kê khi sửa/hoàn tác; B4 đọc tồn hiệu lực và xử lý tem; đồng bộ migration cho mọi ứng dụng cùng dùng database; bản C# cũ không được chạy cùng DB đã có phiếu âm (`AppVersion`); chức năng bật/tắt cờ, KK1–KK5; đo thời gian khóa ghi SQLite. Handoff mục 14.6: không đưa kiểm kê vào sản xuất chỉ vì KK1–KK5 chạy được.

## 9. Các điểm do người viết tự quyết (chủ nghiệp vụ có thể sửa)

1. Chọn phương án P2 (theo tầng).
2. Tạo cả hai bảng `KiemKeKho`, `KiemKeKhoChiTiet` ngay trong migration của đợt này; hoãn phần mở rộng ba bảng audit.
3. Thiếu dòng cờ thì coi là `false`; đọc cờ mỗi lần bấm.
4. Trong `DocLotTonDau`, chỉ phiếu `TON_DAU` dựng chi tiết nhập.
5. Hàng chờ xuất ở B5 và B2 chưa có kiểm kê thì dùng lịch sử gốc.
6. Bản sao còn dữ liệu cũ mang loại mặc định SAN_XUAT (không đáng tin), chỉ dùng kiểm thử.
7. (Đã chốt với chủ nghiệp vụ) Vị trí cờ cho B2 ở `btnXuatKho_Click`, sau kiểm tra đăng nhập.
8. Định nghĩa "kết quả kiểm kê hiệu lực" ở 6.5 (mục 4) và quy tắc tổng nhóm âm ở 6.2.
9. (Đã chốt với chủ nghiệp vụ, Câu 8b = A) Phiếu thường nhập trước phiếu KIEM_KE mới nhất của nhóm bị khóa mọi sửa và xóa; "trước/sau" so theo mã phiếu. Việc nới khóa (sửa có kiểm soát) để lại cho KK5 nếu cần.
