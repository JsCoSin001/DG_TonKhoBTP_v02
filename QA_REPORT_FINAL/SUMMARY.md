# Bàn giao B1–B5 RC01 trên Windows

Mã sản phẩm nằm trên nhánh `Thêm-chức-năng-sửa-thông-tin-B3-B4-ở-B2`. [SOURCE_VERSION.txt](SOURCE_VERSION.txt) ghi commit mã sản phẩm và SHA-256 bản build. [CHANGED_FILES.tsv](CHANGED_FILES.tsv) liệt kê file theo diff từ nhánh gốc. Các commit lưu cục bộ.

- Debug và Release x64 rebuild từ mã nguồn, mỗi bản có 0 lỗi và 1.208 cảnh báo biên dịch. [BUILD.log](BUILD.log)
- Runner đạt 27/27 bước. Bộ nghiệm thu B5 đạt 87/87 sau khi chạy lại riêng hai ca WinForms báo cáo sản xuất cũ với điều kiện chờ tải xong. Ma trận nghiệp vụ ghi 32 PASS, 4 PARTIAL và 4 BLOCKED. Các ca C# dùng fixture riêng, gồm rollback bắt buộc và tranh chấp phiên bản với PHP bridge cục bộ. [TEST_RESULTS.tsv](TEST_RESULTS.tsv)
- C# Release và SQL độc lập cùng đọc được 3.244.186 m nguồn, 33.701 m lưu, 3.277.887 m tổng, 2.144 m đặt trước và 3.242.042 m khả dụng. Đây là các số của bản mẫu kiểm thử có 175 lịch sử CUT mặc định chưa xuất. Bản mẫu giữ nguyên SHA-256, `integrity_check=ok` và không có vi phạm khóa ngoại. [oracle.json](SQL_EVIDENCE/oracle.json)
- Codec và dữ liệu tem đã qua kiểm thử. Giao diện chọn tem trên B2 được tạm dừng theo yêu cầu. Chưa chạy in vật lý, quét Android/Laravel hoặc reset dữ liệu. Hai harness cũ `Inventory.SaveFlow` và `ExecutionEdit.RealDatabase` cần các snapshot riêng theo điều kiện dữ liệu được mã hóa trong test. [Ma trận TC01–TC40](../docs/verification/b1-b5/RC01/TC_matrix.tsv)

[Danh sách lỗi và xử lý](issues.tsv) ghi các phát hiện trong build, kiểm thử và review độc lập. [Hướng dẫn nghiệm thu](../docs/verification/b1-b5/acceptance.md) có cách chạy lại và đối chiếu bằng bản sao riêng.
