# Tạo tồn đầu Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Nhập trực tiếp cuộn tồn đầu từ `Frm_TaoTonDau`, sử dụng trong B2/B3 và in lại tem theo tồn hiện tại.

**Architecture:** B1 ghi một nguồn `TTThanhPham`, một phiếu nhập và một dòng quy cách trong cùng giao dịch. Dùng các liên kết tồn và QR có sẵn để đọc lại từng cuộn. Mở rộng đường sửa và xóa phiếu hiện tại cho nguồn không có công đoạn sản xuất.

**Tech Stack:** WinForms, .NET Framework 4.8, C# 8, System.Data.SQLite, PrintHelper, Windows PowerShell.

**Spec:** `docs/superpowers/specs/2026-12-03-tao-ton-dau-design.md`

## Global Constraints

- Commit mốc giao diện `bb0b74d` tách riêng trước khi viết xử lý. Giữ thay đổi đang có trong `DatabaseHelper.cs` ngoài phạm vi commit.
- Mỗi LOT tạo một dòng quy cách. Cuộn chẵn có số lượng và chiều dài nguyên dương, hai mốc `NULL`. Cuộn lẻ có kích thước lô, số lượng `1`, chiều dài bằng trị tuyệt đối của chênh lệch hai mốc.
- Lưu chính xác `GhiChu = 'Tạo tồn đầu cho Nhập kho'`, `NhapKho = 1`, `Temp = 0`, `ChieuDaiSau = 0` trên `TTThanhPham`.
- `TD-<chuỗi số>/0-01-00` tự chọn Cuộn chẵn. Mã đầy đủ giữ nguyên. Chuỗi QR cuộn chẵn là `cuontp;<mã tra cứu>;<mét mỗi cuộn>;TD<ID>-<số thứ tự>`.
- Giữ mã nguồn B2/B3 và cấu trúc DB. In lại sau chuyển lẻ giữ nguyên QR B3 đã ghi nhận. Thiết lập SQLite thử nghiệm luôn chỉ tới DB tạm.

## Review Focus

- `0264772` giữ số `0` và chỉ tạo một mã ổn định. Ca A1.
- Cùng đoạn mã nhưng khác sản phẩm phải bị từ chối dù chiều dài khác nhau. Ca A2.
- QR của LOT A có thể chuyển lẻ trên nguồn FIFO LOT B. In lại vẫn dùng đúng QR và mốc hiện tại. Ca A3.
- Xóa nguồn chưa dùng có tham chiếu phải hoàn lại toàn bộ giao dịch. Ca B1.
- Gõ hoặc chọn lại LOT sau khi đã xem cuộn cũ phải hủy lựa chọn cuộn trước đó. Dùng kiểm tra form ca C1.

### Task A. Dữ liệu và QR của tồn đầu

**Files:** `Database/Kho/NhapKho_DB.TonDau.cs`, `Database/Kho/NhapKho_DB.cs`, `Models/Kho/NhapKhoTonDau.cs`, `DG_TonKhoBTP_v02.csproj` trong dự án chính. Test `tests/TaoTonDau.Tests.ps1`.

**Interfaces:** `NhapKho_DB.ChuanHoaMaBinTonDau(string, out bool)` trả mã đã chuẩn hóa và cờ mã số. `TaoTonDau(string, long, ThongTinCuonDay, string)` trả ID phiếu. `DocLotTonDau(string maBin)` tra nguyên mã và trả `NhapKhoTonDau` hoặc null. Mỗi `NhapKhoTonDauTem` có `RawQr`, `SoThuTu`, số mét và mốc hiện tại, trạng thái và `CoTheIn`.

- [x] Viết các ca A1, A2, A3 dùng assembly thật và DB tạm. Kiểm tra `0264772 → TD-0264772/0-01-00`, phiếu `4 × 400 m`, bốn QR, trùng mã, nguồn sai nhóm sản phẩm, lẻ `1350 → 1000`, và đọc QR ở nguồn B3 đã chuyển lẻ.
- [x] Chạy `powershell -NoProfile -ExecutionPolicy Bypass -File tests/TaoTonDau.Tests.ps1 -Suite Data` với assembly trước triển khai và xác nhận thiếu hành vi mới.
- [x] Tạo các hàm trên. Tra nhóm cuộn chẵn theo đoạn `-<mã>/`, trạng thái đã nhập và hai mốc trống. Đếm sản phẩm trước khi lọc chiều dài. Đọc lịch sử hiệu lực bằng chuỗi QR và số thứ tự thuộc ID nguồn phát hành.
- [x] Build Debug Any CPU và chạy lại `-Suite Data`. Kiểm tra quét bằng luồng B3 thật trên DB tạm.

### Task B. Sửa và xóa nguồn tồn đầu qua B1

**Files:** `Database/Kho/NhapKho_DB.cs`, `Database/Kho/NhapKho_DB.TonDau.cs`, `Models/Kho/NhapKho_Model.cs`, `UI/NghiepVuKhac/Kho/NhapKho/UC_NhapKhoTP.cs` và `Frm_DLCuon.cs`. Test `tests/TaoTonDau.Tests.ps1`.

**Interfaces:** Giữ `CapNhatNhapKho`, `XoaMotDong`, `LayThongTinCuonDay`. Trả cờ `LaTonDau` trên chi tiết đủ điều kiện để UI dùng `TTCuonDay_ID` khi `TTCuonDay_CD_ID` trống.

- [x] Viết ca B1 giữ liên kết và số mét chưa nhập của nguồn, sửa số lượng hoặc chiều dài trước khi dùng, khóa thay đổi nghiệp vụ khi QR đã dùng, chặn xóa có tham chiếu và xóa sạch một nguồn chưa dùng.
- [x] Chạy `-Suite Edit` với assembly sau Task A để xác nhận đường sửa nguồn trống chưa hoạt động.
- [x] Bổ sung nhận diện và nhánh bỏ phép đối chiếu dòng sản xuất chỉ cho nguồn tồn đầu. Giữ khóa lịch sử, nhóm kế hoạch và kiểm tra tồn của B1. Bảo toàn tổng mét lúc nhập, `ChieuDaiSau = 0` và `TTCuonDay_ID`. Khi xóa, xác minh các tham chiếu khác trước khi xóa `TTThanhPham` trong cùng giao dịch.
- [x] Build và chạy lại `-Suite Edit` cùng hồi quy `LapKeHoachCatDay.ChiTiet.Tests.ps1`.

### Task C. Form và in tem

**Files:** `Frm_TaoTonDau.cs`, `Frm_TaoTonDau.Designer.cs`, `Frm_NhapKhoTP_TheoNgay.cs` và `UC_NhapKhoTP.cs` trong `UI/NghiepVuKhac/Kho/NhapKho`. Test `tests/TaoTonDau.Tests.ps1`.

**Interfaces:** `Frm_TaoTonDau.DaLuu` báo cho màn nhập kho làm mới sau khi đóng. `cbxKichThuocLo` và danh sách cuộn dùng chung bố cục form đã thiết kế. Núm `btnIn` chuyển giữa **Lưu và in tem** và **In lại tem**.

- [x] Viết ca C1 kiểm tra form tạo mới, trạng thái mốc khi chọn chẵn và lẻ, chuyển sang tra lại bằng mã số, gán đúng mốc theo cuộn và xóa lựa chọn khi đổi LOT. Ca in dùng dữ liệu nhãn để kiểm tra QR và phần chữ.
- [x] Nối quyền mở form, gợi ý sản phẩm, chuẩn hóa và tra LOT, đọc kích thước và cuộn. Lưu trước khi gọi `PrintHelper.PrintLabel`. Khi in từ phiếu đã lưu, đọc lại cuộn theo đúng QR. Hủy in khi dữ liệu đã thay đổi và cuộn không còn đủ điều kiện.
- [x] Build, chạy `-Suite All` và đối chiếu diff. Commit xử lý trên `codex/tao-ton-dau` sau kiểm thử.

### Kết quả rà soát

- Đối chiếu ID nguồn khi sửa, xóa và in lại để phát hiện phiếu đã bị thay thế trong lúc form đang mở.
- Khi xóa nguồn tồn đầu, kiểm tra cả khóa ngoại và liên kết theo mã Bin trong `TTNVL`. Giữ phiếu nếu vẫn còn liên kết.
- Kiểm tra đường lưu rồi báo lỗi máy in bằng cấu hình máy in tạm thời. Kiểm tra truy vấn tồn B2 trên bản sao của `QLSX_v02.db` và bộ 23 ca quét QR B3.
