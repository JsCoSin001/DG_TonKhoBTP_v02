# RC01 execution ledger
- T01/T02: SQL baseline and migration validated on copies; C# baseline/legacy compatibility NOT_RUN.
- T03: stock SQL 9/9; C# NOT_RUN.
- T04/T05a/T05b/T06/T07/T08: candidate C# integrated; build/tests NOT_RUN. B2/B4 embedded SQL tests 6/6. No claim of compiled implementation.
- T09: existing B1/B2 guards retained after source inspection; regression NOT_RUN.
- T10: handoff and AD01–08 TODO; integrated Windows, Android and printer acceptance NOT_RUN.
- Ruling: continue candidate beyond Windows test gate at explicit user request; delegate tests, do not claim C# TDD RED/GREEN.
- Ruling: temporary context menu with checkable labels and reason text for exported reprint, no permanent Designer control; concrete interaction is candidate for user review, not separately approved. If undesirable revert/change UI, not data model.
- Ruling: no inventing legacy missing whole QR or a separate B2 QR absent in existing format. Warn/unavailable; no new template or audit.
- Ruling: exclude old bundled sample DB from deliverable; use test copy. No reset. No Git repository/commit; changes compared to input ZIP. Self-review only, no independent reviewer in authoring environment.

- Handoff update: owner delegated all further C# development and QA to Codex; prior QA-only restriction superseded. No additional product code changes in overlay.

## Chạy trên Windows ngày 12/12/2026

| Gói | Kết quả và bằng chứng |
|---|---|
| WP01 · T01–T02 | Xác minh 69 mục SHA-256 của overlay trước khi sửa. Rebuild Debug và Release x64. Migration thử trạng thái 0/8, 1–7/8 và 8/8, lỗi giữa giao dịch và khả năng lặp lại. C# từ chối schema thiếu cột. Kiểm thử JSON ledger trước/sau một vòng B4. |
| WP02 · T03–T04 | Đối chiếu nguồn vật lý chẵn/lẻ và LOT trong B5. Dữ liệu sai liên kết hiện cảnh báo và không cộng tồn sang sản phẩm khác. Kiểm thử WinForms, xuất XLSX và đọc lại năm giá trị số. Đối chiếu tổng C# Release với truy vấn SQL độc lập trên bản sao RC01. |
| WP03 · T05–T06 | Kiểm tra quyền, nguồn hợp lệ ở cả hai chiều B4, trạng thái trước ghi, rollback và bảo vệ B3 khi đoạn cắt phụ thuộc đã xuất trên kế hoạch khác. WinForms kiểm tra Yes/No, nội dung kiện đã lưu, nháp cùng kiện và nháp độc lập. |
| WP04 · T07 | Kiểm thử 5 kiện đủ theo đúng sản phẩm với 490 m thực tế so với 500 m kế hoạch. Phân bố sai 3A/2B không hoàn thành. Hủy xuất làm giảm tiến độ. Bản ghi lấy nguyên thiếu quy cách không được dùng để hoàn tất kế hoạch. |
| WP05 · T08 | So codec QR RFC3986, dữ liệu CUT và tem nguồn trên fixture. QR đổi sau sửa B3, giữ nguyên sau hủy B4 và mất khỏi danh sách tem xuất sau Undo. Chủ dự án chọn tạm dừng giao diện chọn tem, nên gỡ điểm mở menu B2 khỏi overlay. In vật lý và Android chưa nghiệm thu. |
| WP06 · T09–T10 | Kiểm tra thao tác tạo tồn đầu, chặn xóa nguồn có phụ thuộc và xóa phần kế hoạch chưa thực hiện. Dùng fixture SQLite sinh riêng và bản sao read-only. Rà cả nhánh bằng reviewer độc lập. Giữ AD01–AD08 trong phạm vi TODO. |

- Ruling: B5 dùng quan hệ cuộn vật lý với TTCuonDay để chống đếm trùng khi mất lịch sử chuyển chẵn-lẻ. Dữ liệu tồn đầu cũ có `SoCuon=0` giữ phép tính cuộn lẻ. Bản mẫu xác nhận 108 dòng loại này.
- Ruling: Script sản xuất `Inventory.SaveFlow.Tests.ps1` có điều kiện về các ID và giá trị của snapshot cũ. Lần thử với bản mẫu RC01 cho 5 ca đạt và 13 lỗi do các tiền điều kiện dữ liệu không khớp. Kết quả này không đủ để nghiệm thu script đó hoặc kết luận lỗi B1–B5. Ca B1/B2 trong `B1B5.Integration.Tests.ps1` dùng fixture đúng.
- Ruling: Kịch bản cũ `ExecutionEdit.RealDatabase.Tests.ps1` yêu cầu bản chưa migration có đúng 4 lịch sử cắt và 3 lịch sử lấy nguyên. Bản mẫu RC01 đã có schema và có 175/0. Nghiệm thu đọc dữ liệu RC01 dùng `B1B5.RealSnapshot.Tests.ps1` cùng oracle SQL. Ca ghi/rollback trên fixture riêng.
- Ruling: Hai kiểm thử WinForms cho nhánh báo cáo sản xuất cũ trong harness B5 cần chờ lưới nhận DataSource và form chờ đóng trên STA. Hai ca chạy lại riêng đều đạt. Bằng chứng tổng hợp là 87/87, gồm 85/87 trong lượt đầy đủ và 2/2 chạy lại.
- Reviewer rà từ `7dd6cf8` tới `5ecb2f5`. Các phát hiện chính gồm lineage khi hủy B4, schema thiếu, tiến độ B2 sai liên kết, B5 sai chủ nguồn, lỗi tải lại sau commit và menu in chưa duyệt. Các bản sửa được lưu ở các commit sau lượt rà.
- Báo cáo trên máy nằm trong `QA_REPORT_FINAL`. Ma trận [TC_matrix.tsv](TC_matrix.tsv) ghi từng ca và mức bằng chứng. Các đầu vào nhạy cảm như bản sao SQLite không được đưa vào commit.

## In từng kiện trong Chi tiết thực hiện

Chủ dự án đã duyệt vị trí mới trong `Frm_ChiTietThucHienKeHoach`. Cột **Tem** có nút **In tem** ở dòng đã thực hiện. Nút chỉ gửi một tem theo loại và ID lịch sử của dòng được bấm, lấy từ dữ liệu đã lưu. In lại kiện đã xuất cần lý do và đọc lại dữ liệu sau khi xác nhận. Menu chọn nhiều tem tại B2 vẫn tạm dừng.

Bằng chứng cục bộ trong `QA_REPORT_FINAL/Print-single-row-*`: rebuild Debug/Release x64, WinForms với bộ nhận lệnh in kiểm thử, codec QR và tích hợp B1–B5. Không có lượt in vật lý.
