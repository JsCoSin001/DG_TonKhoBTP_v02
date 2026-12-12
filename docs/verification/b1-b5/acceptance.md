# Nghiệm thu B1–B5 trên Windows

## Chuẩn bị

1. Dùng Visual Studio/MSBuild với .NET Framework 4.8 Developer Pack, Windows PowerShell 5.1 x64, Python 3 và PHP có SQLite. Build từ nhánh phát triển hiện tại.
2. Sao chép `database/RC01_TEST/real-b4-test.db` sang thư mục kiểm thử riêng. Giữ nguyên file mẫu. Dùng `tests/verify_real_snapshot.py` đối chiếu SHA-256, schema, tồn và toàn vẹn. Tạo fixture mới cho bài kiểm thử có ghi dữ liệu.
3. Nếu chạy WinForms bằng tay, kiểm tra `Settings.URL` của tài khoản, cấu hình của bản build và đường dẫn SQLite thực tế ở máy nghiệm thu trước khi đăng nhập. Bản cấu hình trong repo trỏ ra ngoài workspace. Chọn bản sao riêng cho phiên nghiệm thu.
4. Trên DB kiểm thử chưa có B4, chạy kiểm tra schema. Có 0/8 cột thì áp `database/Migration_B4_20261208.sql` trên bản sao. Có 1–7/8 thì dừng để chẩn đoán. Có 8/8 thì kiểm tra kiểu, mặc định, ràng buộc và dữ liệu hiện hành. Script migration tự quản lý giao dịch của nó.

## Chạy lại bằng chứng

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\Run-B1B5-QA.ps1 -SourceRoot . -ReportDir .\QA_REPORT_RECHECK -ConfirmIsolated
py -3 docs/verification/b1-b5/RC01/handoff/tests/test_migration.py
py -3 tests/verify_real_snapshot.py database/RC01_TEST/real-b4-test.db
```

Runner tạo thư mục mới, build Debug từ nguồn và chạy các bài kiểm thử trong process riêng. Dùng `-ConfirmIsolated` cho phiên chạy test fixture đã kiểm tra đường dẫn. Dùng `tests/B1B5.RealSnapshot.Tests.ps1` để đối chiếu assembly Release x64 với JSON của `verify_real_snapshot.py --json` trên cùng bản sao. So hash sau khi chạy. Nhật ký và ma trận nằm tại [RC01](RC01/progress.md) và [TC_matrix.tsv](RC01/TC_matrix.tsv).

## Đối chiếu nghiệp vụ

1. Nhập cuộn lẻ 500 m, lập kế hoạch 200 m và thực hiện cắt. Đối chiếu theo thứ tự nguồn, lưu kho, tổng, đặt trước và khả dụng. Kỳ vọng `500/0/500/200/300` sau B2 và `300/200/500/0/300` sau B3.
2. Trong chi tiết thực hiện, nhập nháp B3 là 180 m. Chọn xuất và xác nhận. Kiểm tra B4 dùng 200 m đã lưu, B5 là `300/0/300/0/300`, tiến độ xuất tăng và bản nháp vẫn còn. Thử lưu B3, sau đó hủy xuất và lưu lại nháp. Đối chiếu `320/180/500/0/320` với kế hoạch vẫn 200 m.
3. Thử với cuộn nguồn đã hết nhưng có hàng lưu kho, dòng đặt trước thiếu nguồn và cuộn chẵn đã chuyển lẻ. So bảng, chi tiết và Excel theo cùng bộ lọc tại cùng thời điểm.
4. Trong **Chi tiết thực hiện**, bấm **In tem** trên từng dòng đã thực hiện. Mỗi lần bấm gửi một tem của đúng kiện. Kiểm tra dòng chưa thực hiện không có nút, nháp B3 không lên tem, kiện đã xuất yêu cầu lý do và hệ thống chặn in nếu kiện thay đổi trong lúc xác nhận. Hủy B4 giữ nguyên QR. Sửa chiều dài hoặc mốc B3 đổi nội dung QR. Hoàn tác làm tem xuất của lịch sử đó hết hiệu lực. Xác nhận trên máy in thực tế theo cấu hình của máy nghiệm thu.
5. Dùng [ma trận nghiệm thu](RC01/TC_matrix.tsv) để chạy những ca còn thiếu bằng chứng. Phân biệt runner C#, PHP bridge cục bộ, thiết bị in và Android thật.

Fixture có lịch sử cắt mặc định chưa xuất. Số lưu kho 33.701 m là trạng thái của bản mẫu đã di trú. Nghiệm thu thiết bị và liên ứng dụng phụ thuộc [AD01–AD08](RC01/TODO_ANDROID_LARAVEL.md).
