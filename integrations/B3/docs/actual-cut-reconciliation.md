# Đối chiếu cắt thực tế tại B2

B3 ghi nhận thực hiện theo chiều dài kế hoạch. Nếu đoạn đã cắt khác thực tế, sửa tại `Frm_ChiTietThucHienKeHoach` ở B2: nhập chiều dài thực tế và hai mốc còn lại, xác nhận lần đang kiểm tra, kiểm tra ngược lần trước nếu chưa khớp, xem ảnh hưởng rồi lưu với lý do. Kế hoạch giữ nguyên; đoạn 80 m thực tế có thể hoàn thành yêu cầu 100 m.

Sau quét QR, thông số cuộn ở B3 chỉ xem. Cuộn mới dùng 0–chiều dài QR/chiều thuận; cuộn lẻ dùng thông số hiệu lực trong DB. Client mới không gửi `end_value` hoặc `direction`; client cũ chỉ được gửi cặp trùng hoàn toàn thông số máy chủ. Đổi mốc/chiều bị từ chối với `REEL_PARAMETERS_READ_ONLY` (422).

Phiên B3 trước khi B2 sửa bị từ chối với `SOURCE_STATE_CHANGED` (409): chọn **Tải lại dữ liệu** trước khi tiếp tục. Lỗi mạng sau khi lưu cần đọc lại giao dịch, giữ nguyên token khi thử lại; không cắt thêm khi chưa rõ kết quả lần trước.

Sau khi B2 đã điều chỉnh mốc/chiều dài hoặc hoàn tác nguồn cuộn, một yêu cầu cắt mới bắt buộc gửi `source_version` từ lần quét/đọc lại mới nhất, kể cả khi mốc đã đổi rồi trở về giá trị cũ. Payload không có phiên bản chỉ còn được chấp nhận cho nguồn chưa được B2 điều chỉnh. Đọc lại giao dịch đã lưu bằng token cũ vẫn hoạt động.

Nếu tồn thực tế 330 m trong khi đã đặt trước 340 m, B2 vẫn lưu sự thật. B3 báo thiếu 10 m và khóa cắt với `RESERVATION_SHORTAGE` (409). Điều chỉnh kế hoạch tại B2 rồi tải lại dữ liệu B3; trạng thái khả dụng tự tính lại. Không sửa mốc ở B3 để tăng tồn.

Danh sách công việc có **Kế hoạch (m)** và **Thực tế (m)**. Mốc đã cắt lấy từ lịch sử hiệu lực sau điều chỉnh. Tiến độ vẫn dựa trên đoạn đã thực hiện, không tự tạo phần chờ do thực tế ngắn hơn kế hoạch.

Đây là gói cập nhật mã nguồn cho Laravel hiện hữu; triển khai đồng bộ bản B2 tương ứng. Không kèm `.env`, DB, vendor, node_modules, storage hoặc cache. Giữ cấu hình và phụ thuộc của hệ thống hiện có, xóa cache ứng dụng/trình duyệt theo quy trình triển khai. Tính năng không yêu cầu SQL mới; schema execution-edit hiện có vẫn bắt buộc. Không chạy lại migration trên DB thật một cách tự động.

Kết quả kiểm chứng tổng thể và danh sách lỗi PHPUnit có sẵn nằm trong kho mã nguồn B2, `docs/verification/2026-11-20-cut-reconciliation.md`. Các kiểm thử dùng chung B2/B3 cần chạy từ kho tích hợp, không chạy riêng bằng gói nguồn triển khai.
