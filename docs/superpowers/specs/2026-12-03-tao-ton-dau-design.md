# Thiết kế Tạo tồn đầu cho kho thành phẩm

Ngày 03/12/2026. Thiết kế để duyệt.

## Mục tiêu và phương án đã chọn

Kho bổ sung dần dây đang có thực tế nhưng chưa có mã trong `TTThanhPham`. Mỗi lần lưu trong `Frm_TaoTonDau` là một lần nhập kho hoàn tất. Sau khi lưu, B2 có thể lập kế hoạch và B3 thực hiện theo quy tắc hiện hành.

- **Nguồn dữ liệu.** Tạo `TTThanhPham` và các bản ghi nhập kho đang được B1, B2, B3 sử dụng. Nguồn tồn đầu riêng sẽ cần thay đổi các liên kết và truy vấn tồn của cả ba bước.
- **Quy cách.** Chọn 1A. Form tạo một dòng quy cách mỗi lần lưu. Cuộn chẵn cho nhập nhiều cuộn cùng sản phẩm, cùng chiều dài. Khi cần nhiều quy cách trong một lần tạo, form sẽ cần danh sách chi tiết để nhập từng dòng. B1 hiện cho nhiều quy cách dưới cùng `MaBin`.
- **Tem.** Dùng cấu trúc QR và cách tính tồn chẵn theo số lượng hiện có. Mỗi cuộn vật lý được cấp một QR riêng. Chọn 2B, giữ mã nguồn và cách chọn nguồn của B2/B3, kho xử lý tem giấy không còn dùng. Thêm tầng đăng ký và hủy tem trên B3 sẽ cho phép tự chặn tem cũ nhưng cần thay đổi B3.
- **In lại.** In ngay trong form từ dữ liệu hiện tại của cuộn đã chọn. Giữ QR của cuộn đang sử dụng, kể cả cuộn chẵn đã chuyển lẻ.

## Thao tác trên form

`Frm_NhapKhoTP_TheoNgay.btnTaoTonDau` mở `Frm_TaoTonDau`. Áp dụng quyền Kho và Quản trị như thao tác nhập kho hiện tại. Dùng bố cục người dùng đã tạo, giữ hai lựa chọn **Cuộn chẵn** và **Cuộn lẻ** trong `cbxLoaiCuon`.

| Điều khiển | Khi tạo mới | Khi tra cứu để in lại |
|---|---|---|
| `cbxLOT` | Nhập mã Bin đầy đủ hoặc chuỗi số. Khi xác nhận chuỗi số, form tự điền mã Bin theo quy tắc bên dưới rồi tra `TTThanhPham.MaBin`. | Tìm và chuyển giữa các LOT. Gõ lại chuỗi số sẽ tra cùng mã Bin đã tự điền. Khi đổi mã, xóa thông tin cuộn đã chọn và khóa in tới khi tra xong. |
| `cbxTimTenSP`, `tbxTenSP`, `tbxMaSP` | Dùng `ComboBoxSearchHelper` gợi ý theo tên không dấu, từ `DanhSachMaSP` với `KieuSP = 'TP'`. Mã và tên đi theo ID đã chọn, hiển thị chỉ đọc. Khi sửa từ khóa, hủy ID đã chọn. | Nạp tên và mã sản phẩm từ dữ liệu liên kết, chỉ đọc. |
| `cbxLoaiCuon`, `cbxKichThuocLo` | Loại cuộn do người dùng chọn. Nạp riêng danh mục `TTLo` đang dùng khi mở form, dùng ID làm giá trị. Kích thước lô bắt buộc cho cuộn lẻ, cuộn chẵn để trống. | Hiện loại hiện tại của cuộn. Hiện kích thước đã lưu, kể cả kích thước đã ngừng dùng. Cuộn chuyển lẻ từ nguồn chẵn có thể để trống. |
| `nbrSLCuon`, `nbrChieuDai1C`, `nbrSoDau`, `nbrSoCuoi` | Chẵn nhập số lượng và chiều dài một cuộn, khóa hai mốc. Lẻ nhập hai mốc, khóa số lượng bằng `1` và tự tính chiều dài. | Hiện dữ liệu hiện tại của cuộn được chọn. Khóa các trường nhập. |
| `btnLuu` | **Lưu** ghi phiếu và chuyển sang chế độ in lại ngay khi lưu thành công. | Khóa. |
| `btnIn` | **Lưu và in tem** ghi phiếu trước rồi gửi in. | **In lại tem** cho đúng cuộn được chọn từ nguồn tồn đầu hợp lệ. |

LOT trống, tra cứu lỗi hoặc đang tra đều chưa đủ điều kiện lưu hoặc in. Nếu chắc chắn mã chưa có thì cho tạo mới. Nếu đã có `TTThanhPham`, kể cả bản nháp hoặc chưa nhập kho, nạp thông tin có thể xác định và khóa lưu. Với LOT nhập từ sản xuất, cho xem dữ liệu xác định được và hướng người dùng về luồng hiện có. Form chỉ in lại nguồn có dấu hiệu tồn đầu và liên kết nhập kho hợp lệ.

Khi một LOT tồn đầu có nhiều tem, thêm một danh sách chọn cuộn ngay trên form. Chọn theo số thứ tự tem và trạng thái. Sau khi chọn, `nbrSLCuon` hiển thị `1` cho cuộn đang xem. Nếu cần hiển thị tổng số tồn của LOT, dùng một nhãn riêng. In lại đọc lại cuộn đã chọn trước khi gửi máy in.

### Nhập mã LOT đầy đủ hoặc mã dạng số

- Với mã dạng `[…]-[…]/[…]-[…]` hoặc `[…]-[…]/[…]-[…]-[…]`, giữ nguyên mã sau khi bỏ khoảng trắng ở hai đầu. Tra `TTThanhPham.MaBin` theo mã đó, rồi dùng cách kiểm tra và lưu theo loại cuộn đã chọn. Với cuộn chẵn, lấy đoạn giữa dấu `-` và `/` làm mã tra cứu trong QR theo quy tắc B3 hiện tại.
- Với đầu vào chỉ gồm chữ số `0` đến `9`, giữ nguyên chuỗi số, kể cả số `0` đứng đầu. Tự điền `cbxLOT` theo mẫu `TD-<chuỗi số>/0-01-00`, rồi tra đúng mã đã điền. Đây là quy ước đặt mã cho tồn đầu. Các phần bổ sung tạo cấu trúc LOT để B3 tra cứu. Thông tin máy và công đoạn sản xuất trong DB vẫn để trống như quy tắc lưu nguồn tồn đầu.
- Nếu mã tự điền chưa tồn tại, chế độ **Tạo mới** tự chọn và khóa **Cuộn chẵn**. Người dùng nhập số lượng và chiều dài một cuộn. Nếu mã đã tồn tại, nạp trạng thái hiện tại và khóa **Lưu**, kể cả khi một cuộn đã chuyển lẻ. Cùng một chuỗi số luôn cho cùng một mã Bin. Khi người dùng chọn hẳn một bản ghi có sẵn trong danh sách gợi ý, dùng mã và ID của bản ghi đó.
- Khi tạo tem cho LOT chẵn từ chuỗi số, QR có dạng `cuontp;<chuỗi số>;<chiều dài một cuộn>;<hậu tố riêng của tem>`. Nội dung chữ LOT trên tem lấy mã Bin đã lưu. Tên, chiều dài và các thông tin còn lại được điền theo quy tắc in bên dưới.

## Kiểm tra và ghi dữ liệu

Thực hiện kiểm tra ở form để báo lỗi gần ô nhập và kiểm tra lại bằng dữ liệu DB trong cùng giao dịch ghi.

1. Mã Bin có nội dung, chuẩn hóa đầu vào theo quy tắc LOT bên trên và kiểm tra trùng nguyên mã sau khi chuẩn hóa trong `TTThanhPham`. Dấu `;` dành cho các trường trong nội dung QR, nên báo lỗi nếu người dùng nhập dấu này vào mã Bin mới. Việc tạo mới dùng đúng ID sản phẩm `TP` lấy từ danh mục. Kích thước lô nhập lẻ phải tồn tại và đang được sử dụng.
2. Cuộn chẵn có số lượng và chiều dài một cuộn là số nguyên dương. Ghi cả `SoDau`, `SoCuoi` là `NULL` và để `TTLo_ID` trống. Cuộn lẻ có số lượng `1`, hai mốc là số nguyên không âm, khác nhau. Chiều dài bằng `|SoCuoi − SoDau|`, giữ nguyên thứ tự hai mốc. `0` là một mốc hợp lệ.
3. Với cuộn chẵn, lấy phần mã B3 dùng để khớp đoạn `-<mã>/` trong `MaBin`. Kiểm tra mã đưa vào QR tương ứng với đoạn hợp lệ và nhóm nguồn chẵn cùng mã xác định được một sản phẩm theo cách `QrResolver` đang dùng. Nếu khớp nhiều sản phẩm thì báo lỗi trước khi xét chiều dài. Nhiều mã Bin cùng phần tra cứu và cùng sản phẩm là hợp lệ. Mẫu LOT do phần sản xuất sinh dùng làm tham chiếu, quy tắc bắt buộc ở đây là cấu trúc mà B3 thực sự tra được.
4. Trong một giao dịch, tạo `TTThanhPham` với mã Bin, ID sản phẩm, `NhapKho = 1`, `Temp = 0`, `GhiChu = 'Tạo tồn đầu cho Nhập kho'` và `ChieuDaiSau = 0` vì toàn bộ dây khai báo đã nhập. Ngày tạo được điền theo thời điểm lưu. Ca, máy, công đoạn và dữ liệu sản xuất chưa biết để trống.
5. Tạo một `TTNhapKhoTP` liên kết `TTThanhPham` mới, lưu ngày nhập, tài khoản đang đăng nhập và tổng chiều dài tại thời điểm nhập. Tạo một `TTCuonDay` với số cuộn, chiều dài, mốc và ID kích thước theo loại. `TTCuonDay_CD_ID` để trống vì cuộn này không có dòng sản xuất. Cuộn lẻ tạo thêm `TonCuonLe` với `MaCuon = MaBin`, mốc khai báo, trạng thái `ACTIVE` và liên kết đúng với nguồn nhập.

Một dòng tồn đầu được xác định bằng ghi chú hệ thống trên `TTThanhPham` kết hợp với liên kết nhập kho hợp lệ có `TTCuonDay_CD_ID` trống. Chỉ riêng nguồn trống cũng có ở dữ liệu cũ, nên không đủ để nhận diện tồn đầu. Lỗi bất kỳ bước lưu nào làm giao dịch quay về trạng thái trước khi lưu và không gửi in. Tổng mét được tính từ số lượng và chiều dài một cuộn có kiểm soát giới hạn số.

## QR và dữ liệu in

### Cấp QR và dùng trong B3

Ví dụ người dùng nhập `264772`, chọn sản phẩm và nhập `4 × 400 m`. Form dùng `MaBin = 'TD-264772/0-01-00'`. Giả sử cơ sở dữ liệu cấp `TTThanhPham.id = 87621`, bốn tem có cùng phần tra cứu và chiều dài nhưng có hậu tố riêng.

```text
cuontp;264772;400;TD87621-01
cuontp;264772;400;TD87621-02
cuontp;264772;400;TD87621-03
cuontp;264772;400;TD87621-04
```

Hậu tố được dựng ổn định từ ID tồn đầu và số thứ tự cuộn. Số lượng in dưới dạng chữ, số bản in, ngày giờ in và thông số mốc không tham gia tạo mã. Khi in lại, phần QR tương ứng giữ nguyên. B3 dùng mã đoạn và chiều dài để tra nguồn chẵn, sau đó tính tồn và phân bổ nguồn theo cách hiện hành. Hậu tố phân biệt tem trong lịch sử QR. Một tem có thể được hạch toán vào nguồn khác cùng nhóm mã và quy cách theo thứ tự nhập trước. Cuộn nhập lẻ ban đầu dùng `TonCuonLe.MaCuon` làm nội dung QR.

Khi chuyển chẵn sang lẻ, B3 lưu cả chuỗi QR vào `TonCuonLe.MaCuon`. Ví dụ tem 02 bên trên sau khi cắt 100 m vẫn quét bằng chuỗi chứa `400`. B3 nhận ra chuỗi đã gắn với cuộn lẻ và đọc mốc tồn mới `0 → 300`. Dùng đúng chuỗi đã ghi nhận khi in lại.

### Tra dữ liệu hiện tại và hiển thị trên tem

Tra theo mã Bin để có nguồn phát hành và danh sách tem. Tra `B3QrSuDung.RawQr` và `TonCuonLe.MaCuon` theo đúng QR để lấy trạng thái thực hiện và mốc hiện tại, kể cả khi nguồn hạch toán B3 khác LOT phát hành. Nếu tem còn liên kết đã sử dụng hiệu lực nhưng có số thứ tự lớn hơn số lượng vừa sửa, vẫn cho tra trạng thái theo QR đó. Danh sách tem chưa dùng được dựng từ quy cách và số lượng đang lưu. Đọc trạng thái và nguồn hợp lệ trước khi in. Với cuộn chẵn, kiểm tra lại nhóm mã khớp xác định được một sản phẩm và còn tồn đúng chiều dài theo cách B3 đang dùng.

| Trạng thái hiện tại | Phần chữ trên tem | Nội dung QR |
|---|---|---|
| Chẵn, tem chưa dùng và còn nguồn chẵn đủ điều kiện | Giữ chữ LOT theo mã đã lưu, in chiều dài một cuộn hiện tại và số thứ tự tem ở dòng riêng. | QR `cuontp` tương ứng quy cách và số thứ tự. |
| Lẻ nhập trực tiếp, còn dây | Hiện chiều dài còn, số đầu, số cuối và kích thước lô đã lưu. | `TonCuonLe.MaCuon` của cuộn. |
| Chẵn đã chuyển lẻ, còn dây | Hiện chiều dài còn và hai mốc từ `TonCuonLe`. Kích thước để trống nếu nguồn không có. | Giữ nguyên cả chuỗi QR chuyển lẻ. |
| Đã lấy nguyên, đã hết hoặc liên kết lỗi | Hiện trạng thái tra cứu và khóa in. | |

Sử dụng `PrintHelper.PrintLabel` với mẫu và máy in đã cấu hình. `PrinterModel.Lot` là mã in bằng chữ. `PrinterModel.MaBin` mang nội dung QR. Tên và mã sản phẩm đọc từ danh mục, ngày và người nhập đọc từ phiếu. Dùng phần ghi chú của mẫu hiện có để hiện các mốc, số thứ tự hoặc mã sản phẩm khi cần. Lưu thành công rồi mới in. Nếu máy in lỗi, báo rõ phiếu đã lưu và chuyển sang trạng thái cho phép in lại tem đã lưu.

### Số lượng, thay đổi quy cách và tem giấy

- Khi phần chữ trên tem cũ ghi tổng số lượng khác số trên phiếu hiện tại, B3 vẫn tính số cuộn từ DB. QR của các cuộn còn nguyên được giữ khi mã và chiều dài quy cách giữ nguyên. B3 giữ quy tắc hiện tại đối với tem chưa dùng. Hệ thống không tự xác minh số thứ tự có còn nằm trong số lượng mới hay không, theo lựa chọn 2B.
- Chiều dài quy cách là dữ liệu nằm trong QR cuộn chẵn. Nếu B1 cho sửa từ 100 m thành 120 m trước khi cuộn được sử dụng, phải in tem với trường chiều dài 120 m và giữ số thứ tự cuộn. QR cũ có 100 m vẫn được B3 hiểu là quy cách 100 m, nên phải thay tem để quét đúng quy cách. Sau khi đã chuyển lẻ, giữ nguyên QR B3 đã ghi nhận và chỉ cập nhật phần chữ theo tồn thực tế.
- Khi hủy phiếu hoặc bỏ cuộn đã in khỏi phiếu, kho thu hồi tem giấy không còn dùng. B3 tiếp tục kiểm tra tồn thực tế của nhóm nguồn, không bổ sung danh sách đăng ký hay thu hồi QR.

## Sửa và xóa ở B1

Tra phiếu tồn đầu qua `UC_NhapKhoTP` như phiếu nhập thông thường. Phần cập nhật mở rộng đường hiện có để nhận nguồn tồn đầu theo `TTCuonDay.id` ngay cả khi thiếu `TTCuonDay_CD_ID`. Giữ điều kiện khóa theo kế hoạch, lịch sử cắt, lấy nguyên và tồn dành cho kế hoạch. Khi kiểm tra nguồn tồn đầu đã sử dụng, tra các QR đã phát hành cho LOT có liên kết hiệu lực trong `B3QrSuDung`, vì B3 có thể đã hạch toán vào nguồn khác cùng nhóm. Trạng thái tem và điều kiện khóa phản ánh dữ liệu hiện hành sau hoàn tác B2. Nhật ký thao tác đã hủy giữ để đối chiếu.

Giữ mã Bin và ID của nguồn khi sửa, bảo toàn khóa chẵn/lẻ như B1. Nếu cuộn lẻ chưa được sử dụng và B1 cho sửa mốc, cập nhật đồng thời `TTCuonDay` và `TonCuonLe`. Thông tin hiện tại trên form lấy từ chi tiết và tồn, còn tổng mét ban đầu trên phiếu giữ vai trò thông tin lúc nhập. `ChieuDaiSau` của nguồn tồn đầu tiếp tục bằng `0`.

Nếu B1 cho xóa phiếu chưa dùng, xóa cuộn lẻ, chi tiết, phiếu và bản ghi `TTThanhPham` do chức năng tạo trong cùng giao dịch khi bản ghi đó chỉ phục vụ lần nhập đang xóa. Dùng điều kiện nhận diện tồn đầu và xác minh các liên kết còn lại trước khi xóa nguồn. Nếu nguồn còn tham chiếu từ nghiệp vụ khác, chặn xóa để giữ dữ liệu liên kết. Nhập từ sản xuất tiếp tục hoàn trả chiều dài theo quy tắc B1 hiện có.

## Kiểm chứng và phạm vi triển khai

- Giữ các tệp form người dùng đã thiết kế. Dùng bản B2/B3 đối chiếu thực tế đã duyệt làm nền kiểm thử tương thích. Phần triển khai nằm trong B1 và lớp in hiện có, giữ thuật toán B2/B3 và cấu trúc DB hiện hành.
- Thử mã LOT đầy đủ theo cả hai mẫu và mã số `264772` với bốn cuộn 400 m. Kiểm tra mã đầy đủ giữ nguyên, mã số trở thành `TD-264772/0-01-00`, lưu bốn cuộn trong một dòng với tổng 1.600 m và tạo bốn QR. Gõ lại `264772` phải mở lại đúng nguồn đã lưu. Kiểm tra thêm trường hợp mã số có số `0` ở đầu.
- Thử một LOT chẵn ba cuộn 100 m. B2 nhận ba cuộn cùng quy cách, B3 lấy nguyên tem 01, cắt 60 m từ tem 02, quét tem 02 nhận đúng cuộn lẻ `0 → 40` và vẫn quét được tem 03 cho cuộn chẵn. Kiểm tra thêm tình huống B3 chọn FIFO sang nguồn khác cùng mã và quy cách.
- Thử nhập trực tiếp cuộn lẻ với số đầu `0`, mốc ngược, thay mốc ở B2 và in lại đúng tồn hiện tại. Thử sản phẩm chưa chọn, LOT đã có kể cả bản nháp, hai lần lưu đồng thời cùng LOT, thiếu kích thước, hai mốc bằng nhau, cùng đoạn mã có nhiều sản phẩm, và cùng đoạn mã có một sản phẩm qua nhiều nguồn hợp lệ.
- Thử cập nhật số lượng trên phiếu chưa dùng, sửa chiều dài quy cách, xóa nguồn chưa dùng, khóa sửa hoặc xóa khi có liên kết, và lỗi in sau khi đã lưu. Kiểm tra định dạng QR bằng code B3 hiện có, kiểm tra DB trên bản thử, và kiểm tra thao tác form trên giao diện WinForms.

Tài liệu đối chiếu gồm `docs/superpowers/specs/2026-10-30-uc-bctonkho-fixes-design.md`, `docs/superpowers/specs/2026-11-20-doi-chieu-thuc-te-cat-day-design.md`, `integrations/B3/docs/superpowers/specs/2026-10-06-b3-laravel12-sqlite-design.md` và `integrations/B3/tests/Feature/B3/QrMaBinSegmentFlowTest.php`.
