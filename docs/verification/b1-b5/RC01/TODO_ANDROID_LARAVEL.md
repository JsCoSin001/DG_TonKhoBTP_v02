# TK09 – TODO Android/Laravel (không sửa trong RC01)
 TODO bắt buộc Android/Laravel (không triển khai đợt C#)

| Mã | Nội dung và căn cứ |
|---|---|
| AD01 | B3 chấp nhận chiều dài thực tế khác kế hoạch theo Q08: cảnh báo Yes/No, kiểm tra đủ nguồn/đặt trước và hợp lệ kỹ thuật; giữ thông số cuộn từ DB, không cho sửa nguồn sau quét. Rà CutSessionService, repository, Android màn hình cắt và API. Nếu cần ô nhập chiều dài thực tế hoặc đổi UI, duyệt riêng. |
| AD02 | B4 ExportRepository.PARTIAL đang chứa d.ChieuDaiCanCat=ls.ChieuDaiCat trong valid_lineage; tách so sánh thành cảnh báo, không bỏ các kiểm tra đúng plan/nguồn/mốc/QR. Rà điều kiện chiều dài lấy nguyên, nếu khác yêu cầu thì cảnh báo nhưng vẫn phải đúng nhận dạng/quy cách liên kết và số lượng hợp lệ. |
| AD03 | API resolve trả kế hoạch và thực tế; confirm yêu cầu xác nhận chênh lệch, nếu thay đổi từ lúc quét thì tải lại và xác nhận lại, không dùng chấp thuận cũ. Kiểm tra snapshot cả khi C# sửa B3, hủy/xác nhận lại B4. Quét không ghi, confirm riêng từng kiện. |
| AD04 | Giữ đúng QR gốc cho lấy nguyên, QR đoạn cắt từ dữ liệu hiện hành; từ chối tem cũ sai mốc/chiều dài/đã hoàn tác, không nhận tem nguồn còn lại làm QR xuất. Kiểm tra encoding liên ngôn ngữ. |
| AD05 | B4 C# có thể xác nhận/hủy cả hai chiều; Android reload danh sách, summary, cờ xuất và tiến độ; cho xác nhận lại khi hợp lệ. ExportRepository.summary hiện đếm thực hiện/đã xuất, không đủ để xác định hoàn thành theo yêu cầu; bổ sung mẫu số theo từng sản phẩm/cuộn/đoạn. |
| AD06 | Rà các writer Laravel B2/B3/B4, cascade, xóa/đổi thông tin lịch sử trực tiếp/gián tiếp; không cho phá dữ liệu đã xuất; dùng kiểm tra phiên bản/giao dịch/đặt trước phù hợp Q06/Q07/Q09/Q21. |
| AD07 | HMAC snapshot, pending journal/recovery: C# có thể hủy hoặc xác nhận lại sau lần Android mất phản hồi. Actor/time/cờ hiện hành không chứng minh chính request trước đã commit; không tự replay, không suy diễn lần xuất từ trạng thái. Nếu không xác minh được kết quả request, báo cần đối chiếu trạng thái hiện tại trước khi thao tác. Không thêm lịch sử B4 trái quyết định. |
| AD08 | Kiểm thử Android/API, thiết bị, POS và tem vật lý; không chép integrations/B3 cũ ghi đè repo; giữ Admin/Wh của Android, quyền Edit C# hiện hành (hai luồng khác nhau). |

Không triển khai Android/Laravel ngay cả khi C# đã sẵn sàng. Trước production phải giải quyết các TODO chặn an toàn, đồng bộ chiều dài và QA tích hợp; B4 Android đang TEST ONLY theo handoff.

