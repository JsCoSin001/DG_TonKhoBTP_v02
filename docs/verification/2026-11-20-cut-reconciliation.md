# Kiểm chứng đối chiếu cắt dây thực tế B2–B3

Nhánh: `codex/actual-cut-reconciliation`. Thiết kế và kế hoạch đã được duyệt tại `docs/superpowers/`. Kiểm chứng ngày 21/11/2026, trên cơ sở dữ liệu tạm; không mở chương trình chính hoặc ghi vào `D:\Database\QLSX_v02.db`.

## Hành vi đã triển khai

Trong `Frm_ChiTietThucHienKeHoach`, chọn lần cắt gần nhất, nhập chiều dài thực tế và hai mốc còn lại, rồi **Xác nhận đối chiếu**. Nếu chưa khớp, dùng **Kiểm tra lần trước**, xác nhận cả lần giữ nguyên và tiếp tục ngược đến chỗ sai. Xem ảnh hưởng, ghi lý do và nhấn **Lưu thay đổi**. Dữ liệu đang lưu và bản sửa hiển thị riêng. Nạp lại dữ liệu giữ số vừa nhập nhưng yêu cầu xác nhận lại.

| Cuộn ban đầu | Kế hoạch | Thực tế | Tồn sau sửa |
| --- | --- | --- | --- |
| 500 m, mốc 0–500 | 100 + 50 | 100 + 70 | 330 m, 0–330 |
| 500 m, mốc 0–500 | 100 + 50 | 120 + 50 | 330 m, 0–330 |
| 500 m, mốc 0–500 | 100 + 50 | 120 + 70 | 310 m, 0–310 |

Kế hoạch không đổi; các đoạn vẫn đã thực hiện. Thực tế 80 m hoàn thành yêu cầu kế hoạch 100 m, không tạo thêm đoạn chờ 20 m. Các quan sát đã xác nhận là ràng buộc; chương trình không tự đoán lần nào cắt sai. Chuỗi mốc được kiểm tra cả ngược và xuôi, kể cả qua nhiều kế hoạch. Kế hoạch HUY chỉ đọc; chặn cả lần lưu nếu cần thay đổi lịch sử thuộc HUY.

Tồn thực tế 330 m vẫn được lưu khi đã đặt trước 340 m. B2 báo thiếu 10 m; B3 khóa cắt cho đến khi giảm đặt trước. B3 tự tính lại trạng thái khả dụng từ tồn và kế hoạch, không có cờ mở khóa thủ công.

B3 nhận thông số cuộn từ máy chủ: cuộn mới là 0–chiều dài QR, chiều thuận; cuộn lẻ dùng mốc hiệu lực trong `TonCuonLe`. Không còn hộp nhập số cuối/chiều. Máy chủ từ chối payload đổi mốc, vẫn nhận thông số cũ nếu trùng hoàn toàn dữ liệu chuẩn. Phiên trước khi B2 sửa bị từ chối, kể cả đổi mốc rồi đổi về giá trị cũ.

Sau khi B2 điều chỉnh hình học/hoàn tác nguồn cuộn, yêu cầu cắt mới phải có `source_version` từ lần quét/đọc lại mới nhất. Bỏ trường phiên bản không vượt được chặn phiên cũ. Payload cũ thiếu phiên bản vẫn dùng được trên nguồn chưa có điều chỉnh B2; đọc lại giao dịch đã lưu bằng token vẫn giữ nguyên.

**Đã thực hiện → Chưa thực hiện** vẫn là hoàn tác xác nhận nhầm khi chưa cắt vật lý. Không dùng thao tác này để sửa chiều dài đoạn đã cắt. Không trộn hoàn tác và đối chiếu cùng cuộn trong một lần lưu.

## Chạy lại kiểm chứng

Yêu cầu: .NET Framework 4.8/MSBuild, PHP cùng các thư viện Composer hiện có, Node và Playwright/Chromium. Không cần truy cập cơ sở dữ liệu thật.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/Test-CutReconciliation.ps1 -PlaywrightModule 'duong-dan/toi/playwright' -BrowserExecutable 'duong-dan/toi/chrome.exe'
```

Công cụ chạy từng script WinForms bằng process PowerShell STA riêng, build ứng dụng, PHPUnit theo phạm vi và toàn bộ, toàn bộ `tests/JavaScript/*.cjs`, rồi kiểm tra ZIP. Trình duyệt bắt buộc chạy thật; bỏ qua kiểm thử trình duyệt không được tính đạt. Log và `summary.json` nằm trong `artifacts/cut-reconciliation/verification/`.

| Kiểm tra | Kết quả |
| --- | --- |
| Build Debug / AnyCPU | Exit 0 |
| Các script ExecutionEdit, trừ kiểm thử tùy chọn DB thật | 22/22 đạt |
| PHPUnit trong phạm vi thay đổi và hồi quy trực tiếp | 83 ca, 913 assertion, đạt |
| Toàn bộ JavaScript, gồm Chromium thật | 146/146 đạt, 0 bỏ qua |
| Gói nguồn B3 | 152 tệp, kiểm tra từng entry và SHA256 đạt |
| Toàn bộ PHPUnit | 27 ca lỗi có sẵn, 0 ca lỗi mới; chi tiết bên dưới |

Các ca bao gồm: ba ví dụ trên; trước lần 3 phát hiện còn 320 m; xác nhận nguyên 50 m khi sửa lần trước thành 120 m ở kế hoạch khác; thay mốc/đảo chiều/cắt hết/tràn số; HUY; thay đổi đồng thời; giữ bản nháp; gửi lại ChangeId; rollback; thiếu đặt trước và phiên cũ B3. Trình duyệt chạy ở 390 px và 1366 px với Laravel/SQLite thật, kể cả mất phản hồi sau commit. Một kiểm thử còn gọi trực tiếp `Save` của B2 trong lúc trang B3 đang giữ phiên cũ.

Kiểm thử tích hợp phát hiện cột `DATETIME` được SQLite .NET tự chuyển thành `DateTime`, khác chuỗi thời gian gốc B3. Đã sửa lớp đọc để giữ nguyên văn bản lưu trong SQLite; vẫn từ chối thời gian bị sửa thật, không nới kiểm tra toàn vẹn.

## Giới hạn của bộ kiểm thử có sẵn

Toàn bộ PHPUnit chưa xanh: **234 ca, 25 failure và 2 error** có sẵn, không có ca lỗi mới. Chạy lại mã B3 sau đồng bộ ZIP, commit `ca8ec9b`, bằng cùng schema kiểm thử đã sửa và cùng SQL fixture: **226 ca, 31 failure và 2 error**. Danh sách đầy đủ dùng để so sánh nằm trong `2026-11-20-b3-baseline.json`; `summary.json` ghi kết quả lần chạy cuối, không gọi toàn bộ PHPUnit là đạt.

Các lỗi còn lại thuộc kiểm thử cũ: QR cuộn chẵn thiếu trường chiều dài, payload lấy nguyên thiếu mã quy cách, giả định lấy cuộn qua sản phẩm/chiều dài khác hợp đồng hiện tại, một mock QR thiếu Laravel facade và kỳ vọng chính xác header cache cũ. Không sửa nghiệp vụ lấy nguyên để làm các ca này xanh. Bộ chạy trả lỗi nếu xuất hiện bất kỳ ca hỏng mới; kết quả này không có nghĩa toàn bộ PHPUnit đã đạt.

`ExecutionEdit.RealDatabase.Tests.ps1` không chạy: đây là kiểm thử tùy chọn cần chỉ định bản sao dữ liệu thật và dùng build Release. Các ca tính năng sử dụng dữ liệu tạm có kiểm tra đường dẫn/sentinel. Chưa triển khai hoặc chạy migration trên hệ thống thật.

## Gói mã nguồn B3

Tạo lại và kiểm tra bằng:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests/B3ReconciliationPackage.Tests.ps1
```

Đầu ra: `artifacts/CatDay_DG-reconciliation.zip`, danh mục đường dẫn/kích thước/SHA256 từng tệp trong `.manifest.json`, và checksum toàn ZIP trong `.zip.sha256`. Script kiểm tra lại từng entry trong archive; loại `.env*`, database, khóa riêng, vendor, node_modules, storage và cache. Không ghi đè ZIP người dùng cung cấp.

SHA256 gói cuối sau sửa review: `A37AA169B9F8AC470004BE5AE5015A4030A3C9F0D15FD3291900233DA43603EA`. Khi tạo lại sau thay đổi nguồn, dùng giá trị trong `.zip.sha256` của lần đóng gói mới.

Gói là mã nguồn cập nhật cho ứng dụng Laravel hiện có. Khi triển khai theo quy trình hiện hành: sao lưu ứng dụng và DB, dừng ghi B2/B3, cập nhật đồng bộ B2 và mã B3, giữ cấu hình môi trường/dependencies/storage hiện hữu, xóa cache Laravel và kiểm tra lại trước khi mở ghi. B3 không còn hỗ trợ chỉnh thông số từ giao diện cũ nên cần làm mới cache trình duyệt. **Không cần SQL mới cho tính năng này**; vẫn cần schema execution-edit hiện có. Không tự động áp dụng migration vào DB cũ chưa đủ schema.

## Quyết định trong quá trình thực hiện

1. Bản ZIP thiếu khóa ứng dụng cho PHPUnit: dùng khóa công khai chỉ dành kiểm thử và SQLite trong bộ nhớ; không nhập `.env`. Không thay đổi cấu hình sản phẩm.
2. Kiểm thử nhật ký `CUT_LENGTH` nối `CUT_ACTUAL` chuyển từ bước đọc sang bước lưu để dùng writer thật, tránh tự dựng nhật ký tương lai; đã kiểm tra tương thích.
3. Fixture ZIP thiếu schema sổ thao tác/phiên bản: áp dụng migration thật trong fixture chung, bỏ bảng tự dựng trùng. Khôi phục mốc lịch sử hiệu lực sớm ở bước máy chủ vì hồi quy cắt liên tục phát hiện phần hiển thị bị thiếu.
4. Giữ các lỗi PHPUnit cũ ngoài phạm vi sửa tính năng, so sánh với bản tham chiếu và chặn lỗi mới. Đánh đổi: bộ PHPUnit đầy đủ chưa thể dùng làm cổng triển khai xanh.
5. Bắt buộc phiên bản cho yêu cầu cắt mới sau điều chỉnh hình học/hoàn tác nguồn tại B2, để chặn yêu cầu cũ qua chuỗi đổi mốc rồi đổi về. Đánh đổi: client cũ phải quét/đọc lại và gửi phiên bản sau khi B2 sửa cuộn; nguồn chưa điều chỉnh vẫn tương thích payload không có phiên bản.
6. Rà soát đặt ngoài phạm vi việc triển khai DB thật: giữ nguyên, vì yêu cầu là sửa mã và kiểm thử riêng. Đánh đổi: nghiệm thu/triển khai thật vẫn cần quy trình phát hành hiện hữu.
7. Rà soát đặt ngoài phạm vi việc thiết kế lại combobox hoàn tác: giữ nguyên theo thiết kế đã duyệt. Đánh đổi: sửa đoạn đã cắt phải dùng đối chiếu, không dùng chuyển sang chưa thực hiện.
8. Rà soát đặt ngoài phạm vi việc sửa 27 ca PHPUnit cũ: giữ so sánh bản tham chiếu và công khai lỗi còn lại như quyết định 4. Đánh đổi: không có tuyên bố toàn bộ PHP suite xanh.

## Rà soát độc lập và sửa phát hiện

Một tác nhân độc lập `gpt-6.2-astra` đã rà soát toàn nhánh `fa17bb7..b49873b`: không phát hiện Critical, có ba Important và một Minor. Ba lỗi Important được tái hiện bằng kiểm thử đỏ trước khi sửa trong một lượt:

- Lần cắt sau đã chọn đầu cắt 0→50 không được đổi thành 400→350 khi lần trước được sửa chiều. Dùng chung quy tắc phát lại lựa chọn đầu cắt đã có, kiểm tra cả mốc lịch sử và tồn.
- B3 không được nhận một yêu cầu thiếu phiên bản sau khi B2 đổi mốc rồi đổi về. Chặn có điều kiện trên nguồn đã điều chỉnh, vẫn phục hồi giao dịch đã lưu.
- Đổi mốc đầu tiên của cuộn chuyển từ chẵn sang lẻ phải bám ranh giới bất biến trong sổ B3. Lần sửa tiếp theo không được xóa dấu vết đổi mốc hoặc ép sửa lịch sử ở kế hoạch đã HUY. Kiểm thử dùng hai lần Save thật và hai kế hoạch, hủy kế hoạch đầu giữa hai lần.

Các kiểm thử nằm trong `ExecutionEdit.ReconciliationReview.Tests.ps1`, `AdjustedReelVersionTest.php` và các ca xuyên ứng dụng. Cả ba ca đã chuyển đỏ→xanh; lượt cuối sau sửa đạt build, 22 script WinForms, 83 ca PHP tính năng và 146 ca JavaScript/trình duyệt. Toàn bộ PHP giữ nguyên 27 ca lỗi cũ, không thêm ca lỗi mới. Không yêu cầu tác nhân rà soát lại; kết luận sau sửa dựa trên kiểm thử tái hiện và toàn bộ lượt kiểm chứng cuối. Log tái hiện nằm trong `artifacts/cut-reconciliation/verification/review-evidence/`.

Minor hoãn: dòng tổng tồn trong bản xem trước khi sửa nhiều cuộn chưa kèm mã từng cuộn và tồn trước→sau. Các dòng lần cắt và cuộn đang chọn vẫn được định danh; phần tổng hợp có thể trình bày rõ hơn.
