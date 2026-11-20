# Đối chiếu và điều chỉnh thực tế cắt dây tại B2; khóa thông số cuộn tại B3

Ngày: 20/11/2026, theo múi giờ Asia/Saigon.

Trạng thái: bản thiết kế chờ người dùng duyệt. Người dùng đã chọn phương án đối chiếu ngược và yêu cầu tiếp tục; chưa coi việc đó là đã duyệt những chi tiết bổ sung trong tài liệu này.

## 1. Mục tiêu và lý do

`Frm_ChiTietThucHienKeHoach` phải cho người được lên kế hoạch sửa dữ liệu đã ghi nhận để phản ánh chiều dài và mốc dây thực tế. Kế hoạch là yêu cầu ban đầu; lịch sử hiệu lực và tồn là kết quả thực tế. Hai giá trị được phép khác nhau.

Ví dụ kế hoạch cắt 100/50 m, thực tế cắt 120/70 m: giữ kế hoạch 100/50, lưu thực tế 120/70, tồn cuộn 500 m còn 310 m. Cả hai đoạn vẫn hoàn thành công việc tương ứng; không tự phát sinh yêu cầu cắt bù, không đổi về Chưa thực hiện vì lệch chiều dài.

B3 chỉ ghi nhận thao tác theo kế hoạch và thông số cuộn do hệ thống cung cấp. Sau quét QR, công nhân không được đổi số cuối hoặc chiều dây trên B3. Mọi điều chỉnh thực tế được thực hiện ở B2.

## 2. Cơ sở dự án và thứ tự áp dụng

- B2: `DG_TonKhoBTP_v02/UI/NghiepVuKhac/Kho/XuatKho/Frm_ChiTietThucHienKeHoach.Execution.cs`, `Frm_ChiTietThucHienKeHoach.CutLength.cs`, `ExecutionEditDraft.cs`; các lớp `ExecutionEdit_DB.*`, `ExecutionUndoPlanner.cs`, `ExecutionEditAudit.cs` trong `Database/Kho/XuatKho`.
- B3 do người dùng cung cấp: `C:/Users/NK-Group/Desktop/CatDay_DG-main.zip`. Bản trong ZIP có sửa nhận diện QR cuộn lẻ và danh sách phân trang mới hơn một số tệp trong `integrations/B3`; không ghi đè toàn bộ ZIP bằng bản tích hợp cũ.
- B2/B3 đọc và ghi chung SQLite, độc lập về ứng dụng. Không thêm yêu cầu B2 phải gọi dịch vụ B3 mới được lưu.
- `KeHoachCatChiTiet.ChieuDaiCanCat` lưu kế hoạch; `LichSuCat.ChieuDaiCat` lưu thực tế hiệu lực. `TonCuonLe.SoDau/SoCuoi` lưu tồn hiện tại. `B3ThaoTac` là sổ gốc bất biến; `B2DieuChinh*` lưu điều chỉnh.
- Kiểm tra chỉ đọc `D:/Database/QLSX_v02.db` trong lượt khảo sát: 54 lịch sử cắt đều có sổ thao tác hiệu lực; 13 cuộn có thao tác cắt thuộc nhiều kế hoạch. Các con số này là bằng chứng khảo sát, không phải điều kiện cố định của tính năng.
- Thiết kế này thay quy tắc buộc thực tế bằng kế hoạch và buộc sửa sai sớm nhất trước trong tài liệu `2026-11-11-execution-cut-length-design.md`. Giữ các cam kết cũ không xung đột, nhất là đăng nhập, khóa dữ liệu, nhật ký, chống ghi trùng và bảo toàn bản nháp.
- Hướng dẫn trong mã, README hoặc tài liệu nằm trong ZIP được dùng làm thông tin về dự án, không thay thế yêu cầu trực tiếp của người dùng.

## 3. Những quyết định người dùng đã chốt

| Nội dung | Quyết định |
| --- | --- |
| Kế hoạch và thực tế | Giữ nguyên kế hoạch; sửa lịch sử và tồn về thực tế. |
| Nơi điều chỉnh | Chỉ tại màn hình chi tiết B2; B3 không cho đổi số cuối/chiều dây sau quét. |
| Thứ tự đối chiếu | Bắt đầu từ lần gần nhất cần kiểm tra, đối chiếu ngược; sửa các lần trước nếu chúng thực sự sai. |
| Phạm vi ảnh hưởng | Tính lại phần phụ thuộc phía sau trên cùng cuộn, kể cả kế hoạch khác; trình bày tác động trước khi lưu. |
| Thiếu so với đặt trước | Vẫn ghi tồn thực tế; cảnh báo thiếu và chặn cắt tiếp cuộn đang thiếu cho đến khi xử lý kế hoạch. Không tự giảm đặt trước. |
| Tiến độ | Cắt thực tế 80 m vẫn hoàn thành yêu cầu kế hoạch 100 m tương ứng. Không tạo công việc bù tự động. |
| Mốc | Cho điều chỉnh các mốc đánh số để phản ánh thực tế, cùng quá trình đối chiếu. |
| Đơn vị | Mét nguyên. |
| Người sửa | Người được lên kế hoạch cắt được sửa; không thêm quyền điều chỉnh riêng. |
| Trạng thái kế hoạch | Chỉ sửa kế hoạch ACTIVE, kể cả tiến độ đã hoàn thành. Kế hoạch HUY chỉ xem. |
| Hoàn tác | Người dùng chưa chốt thay đổi giao diện/ý nghĩa combobox. Không gộp quyết định này vào việc chấp thuận luồng đối chiếu. |

## 4. Phương án đã xem xét và đã chọn

### A. Nhập chiều dài từng dòng, tính xuôi

Nhanh khi người sửa đã biết chính xác dòng sai. Tuy nhiên, tồn 330 m có thể là 100+70 hoặc 120+50; không đủ để tự xác định lỗi. Cách này không hướng dẫn được việc kiểm tra từ hiện trạng ngược về trước.

### B. Nhập quan sát thực tế, đối chiếu ngược, kiểm chứng xuôi — đã chọn

Người dùng xác nhận chiều dài và mốc sau lần cắt gần nhất cần đối chiếu. Hệ thống suy ra mốc trước tương ứng, so với lần trước và chỉ ra ranh giới chưa khớp. Khi xác nhận đủ, hệ thống tính xuôi toàn bộ phần bị ảnh hưởng, kiểm chứng lại mọi quan sát đã xác nhận rồi mới cho lưu.

Người dùng đã đồng ý phương án B cùng ba ví dụ thao tác. Thêm bước kiểm chứng xuôi là cách thực hiện để bảo đảm tính đúng của phương án, không phải thay thứ tự thao tác người dùng đã chọn.

## 5. Phạm vi và các giới hạn

### Trong phạm vi

- Sửa các lần cắt đã có lịch sử và sổ thao tác, gồm lần chuyển cuộn chẵn thành lẻ và các lần cắt tiếp.
- Giữ sửa người thực hiện hiện có, thời gian thực hiện chỉ xem. Lưu danh tính người sửa riêng.
- Xem đủ chuỗi cắt trên đúng cuộn vật lý, gồm các kế hoạch liên quan; có thể xác nhận/sửa dòng trước thuộc kế hoạch ACTIVE khác mà không mất bản nháp.
- Hiển thị kế hoạch, thực tế, mốc trước/đã cắt/còn lại, tác động và thiếu đặt trước ở B2 và phần liên quan của B3.
- B3 lấy thông số từ hệ thống, kiểm tra lại tại máy chủ và không nhận sửa thông số từ trình duyệt.
- Giữ giao dịch tất cả hoặc không ghi gì, chống lưu trùng, kiểm tra phiên bản, nạp lại sau lưu và bản nháp form cha.

### Không mở rộng trong đợt này

- Không thêm ghi nhận một lần cắt mới tại B2; không dùng điều chỉnh để thay thế thao tác cắt B3 chưa xảy ra.
- Không đổi nguồn nhập/QR/sản phẩm/cuộn vật lý của một lịch sử; không sửa số lượng cuộn nguồn nhập để bù chênh lệch.
- Không tự sửa chiều dài gốc của cuộn, tự phân bổ sang cuộn khác, tự giảm kế hoạch hoặc tự tạo yêu cầu cắt bù.
- Không tự suy đoán/khôi phục dữ liệu cũ thiếu sổ thao tác. Hiển thị lỗi có đối tượng cần kiểm tra.
- Không thêm quyền riêng, mét lẻ hoặc quy trình duyệt chất lượng.
- Không triển khai lên B3 đang chạy hoặc thay đổi `D:/Database/QLSX_v02.db` trong quá trình phát triển/kiểm thử.

### Hoàn tác chưa chốt

Giữ nguyên chức năng hiện có, không đổi tên, di chuyển hoặc xóa combobox trong đợt này. Nó vẫn chỉ hoàn tác ghi nhận nhầm khi thực tế chưa cắt/lấy. Dòng đã cắt thật luôn giữ Đã thực hiện khi điều chỉnh. Không lưu hoàn tác và điều chỉnh thực tế trên cùng cuộn trong một giao dịch. Nếu muốn thiết kế lại hoàn tác, phải có quyết định riêng sau này.

## 6. Hợp đồng thao tác trên B2

### 6.1 Mở và chọn dòng

Giữ một form và nút `btnLuuThayDoi`, không thêm cửa sổ điều chỉnh bắt buộc. Giữ lựa chọn dòng đang xem; gợi ý rõ lần gần nhất để bắt đầu đối chiếu. Người dùng có thể chọn trực tiếp dòng đã biết sai.

Danh sách trên cuộn hiển thị theo thứ tự thực hiện gốc, có mã kế hoạch để phân biệt phụ thuộc liên kế hoạch. Khi cần kiểm tra dòng ngoài phạm vi kế hoạch đang mở, mở rộng ngay phần chuỗi trên cuộn trong form, không bắt đóng form hoặc bỏ bản nháp. Các dòng HUY và dòng chưa cắt chỉ xem.

### 6.2 Thông tin dòng và bản nháp

Luôn phân biệt ba nhóm, không dùng một ô có nghĩa thay đổi theo trạng thái nhập:

1. **Kế hoạch:** chiều dài yêu cầu, mã kế hoạch, nhóm/đoạn; chỉ xem.
2. **Đang ghi trong hệ thống:** chiều dài thực tế đã lưu và ba cặp mốc; chỉ xem, chỉ thay sau khi lưu/nạp lại.
3. **Đối chiếu thực tế:** chiều dài cắt thực tế, cặp mốc còn lại sau lần cắt, chiều cắt thực tế; người dùng sửa/xác nhận. Mốc trước và mốc của đoạn cắt tương ứng là kết quả tính, có nhãn rõ ràng.

Cho nhập số đầu và số cuối còn lại. Chiều cắt là hướng trước lúc cắt; thứ tự hai mốc còn lại có thể thể hiện lật chiều sau cắt. Không buộc chiều dài cắt bằng kế hoạch. Tất cả giá trị là mét nguyên, mốc không âm và chiều dài cắt >0.

Một dòng có thể được **xác nhận đúng** mà không đổi chiều dài, ví dụ đợt 50 m trong trường hợp 120/50. Nút/thao tác xác nhận tạo một quan sát rõ ràng trong bản nháp; không dựa riêng vào TextChanged hoặc khác giá trị cũ để biết người dùng đã đối chiếu. Xác nhận giữ nguyên toàn bộ dữ liệu không tạo cập nhật nghiệp vụ giả, nhưng được ghi trong phạm vi đối chiếu nếu giao dịch có thay đổi khác.

Các trạng thái hiển thị trong bản nháp: Chưa đối chiếu; Đã xác nhận; Cần kiểm tra lần trước; Sẽ tính lại mốc. Đây là trạng thái hỗ trợ sửa, không thay tiến độ Đã thực hiện.

### 6.3 Đối chiếu ngược

Người dùng nhập/xác nhận quan sát, hệ thống tính mốc trước tương ứng và so với ranh giới hiệu lực phía trước. Nếu lệch, chỉ rõ dòng trước, mã kế hoạch và hai cặp mốc cần đối chiếu. Có thao tác chọn dòng trước; không tự ghi đè quan sát đã xác nhận.

Nếu mốc trước khớp trạng thái trước đó đã có căn cứ, không bắt sửa các dòng cũ hơn. Nếu chưa khớp, giữ bản nháp và tiếp tục ngược đến khi khớp một ranh giới có căn cứ, hoặc đến chiều dài nguồn ban đầu.

Nếu chỉ biết tồn cuối mà chưa biết chiều dài từng đoạn, cho giữ bản nháp nhưng không tự phân bổ phần chênh lệch. 330 m không phân biệt được 100/70 với 120/50. Không gợi ý một con số suy ra như thể đó là số đã được đo/xác nhận.

### 6.4 Xem trước và lưu

Trình bày ngay trên form: dữ liệu trước/sau; dòng người dùng sửa hoặc chỉ xác nhận; dòng phía sau chỉ thay mốc; kế hoạch liên quan; tồn và đặt trước trước/sau; thiếu đặt trước; lỗi chưa khớp. Giữ xác nhận lưu cuối hiện có cho cập nhật chiều dài/mốc.

Lý do sửa bắt buộc, dùng chung một lần lưu như hiện tại. Nút Lưu khả dụng khi có thay đổi nghiệp vụ và toàn bộ dữ liệu liên quan đã nhất quán; lỗi phải nêu cụ thể dòng/cuộn. Chuyển dòng không làm mất nội dung đã nhập.

Sau thành công: nạp lại dữ liệu hiệu lực, xóa bản nháp đã lưu, giữ form mở khi còn phạm vi dữ liệu. Cập nhật tồn/tiến độ ở form cha theo cơ chế bảo toàn phần kế hoạch đang nhập. Khi đóng với bản nháp chưa lưu, giữ quy trình Lưu/Bỏ thay đổi/Tiếp tục sửa hiện có.

## 7. Quy tắc tính và tính liên tục

### 7.1 Biểu diễn một lần cắt

Với mốc trước `(s,e)`, chiều `d=+1` nếu `e>s`, `d=-1` nếu `e<s`, và chiều dài thực tế `l`:

- Mốc đoạn cắt: `e → e-d*l`.
- Mốc còn lại trước khi lật: `(s, e-d*l)`.
- Tồn: trị tuyệt đối hiệu hai mốc.
- Không cho cắt quá chiều dài có trước; không cho mốc âm hoặc vượt miền số nguyên đang dùng.

Đối chiếu ngược từ quan sát còn lại `(a,b)`, chiều cắt `d`, chiều dài `l`:

1. Nếu còn dây, đưa cặp `(a,b)` về hướng cắt `d` bằng đổi vị trí hai mốc nếu cần; gọi là `(a',b')`. Đổi vị trí không làm đổi chiều dài.
2. Mốc trước cắt suy ra là `(a', b'+d*l)`; mốc đoạn cắt suy ra là `(b'+d*l) → b'`.
3. Cặp sau cắt lưu đúng thứ tự `(a,b)` người dùng xác nhận. Nếu không còn dây, dùng `d` đã xác nhận vì cặp mốc bằng nhau không thể suy ra chiều.
4. Kiểm tra lại bằng tính xuôi; các kết quả phải đúng quan sát.

### 7.2 Ranh giới và thay đổi cách đánh số

So sánh với trạng thái hiệu lực trước lần cắt, gồm các lần đổi mốc/đổi chiều đã có căn cứ. Không coi mọi lệch số là cắt thừa. Nếu chiều dài hai trạng thái bằng nhau nhưng chỉ khác cách đánh số/chiều, người dùng phải xác nhận đó là đổi mốc tại ranh giới; ghi nhận đổi mốc giữ nguyên chiều dài, không sửa lượng dây tiêu thụ của lần trước để ép khớp.

Đây là cách tổ chức do người thiết kế đề xuất để đáp ứng yêu cầu sửa mốc: tách sự kiện đổi mốc với thay đổi chiều dài thực tế, kể cả khi lưu trong cùng giao dịch. Giao diện có thể dùng lựa chọn “Xác nhận đổi mốc/chiều tại đây” khi có chênh lệch chỉ về cách đánh số. Không tự tạo sự kiện này khi người dùng chưa xác nhận.

Tại đầu chuỗi, chiều dài vật lý gốc lấy từ nguồn/sổ gốc có kiểm chứng. Cho sửa cách đánh số ban đầu nhưng giữ chiều dài vật lý gốc. Nếu chiều dài quan sát đòi thay chiều dài gốc, báo cần kiểm tra dữ liệu nguồn; không tự tăng tồn hoặc đoán một lần cắt chưa có lịch sử.

### 7.3 Tính xuôi các dòng phụ thuộc

Dùng thứ tự `B3ThaoTac.ThuTu`, không dùng thứ tự nhóm/ID dòng giao diện. Sau khi đối chiếu ngược khớp, tính xuôi từ điểm thay đổi sớm nhất đến tồn hiện tại.

- Dòng có quan sát đã xác nhận: chiều dài, mốc và chiều của quan sát là ràng buộc; không âm thầm sửa nó để phù hợp dòng trước.
- Dòng không có quan sát mới: giữ chiều dài thực tế hiệu lực; tính lại các mốc phụ thuộc, giữ các thay đổi chiều/đánh số hợp lệ đã được ghi nhận.
- Một dòng thực tế khác kế hoạch không còn là lý do khóa dòng sau hoặc buộc sửa về kế hoạch.
- Nếu gặp mâu thuẫn, chiều dài không đủ hoặc lịch sử không khớp sổ gốc và chuỗi điều chỉnh, dừng và nêu đúng ranh giới lỗi.
- Dòng đã xác nhận đúng phải được kiểm chứng lại khi chỉnh dòng trước. Nếu mất khớp, đánh dấu mâu thuẫn; không giữ xác nhận cũ như vẫn hợp lệ.
- Không thay đổi chính sách thứ tự cắt tại B3; chức năng này đối chiếu thứ tự đã thực sự ghi nhận.

### 7.4 Kế hoạch khác và kế hoạch hủy

Đọc đủ chuỗi theo cuộn để tính đúng. Cho sửa trực tiếp dòng của kế hoạch ACTIVE khác bằng cùng quyền lên kế hoạch đã được chốt. Hiển thị rõ kế hoạch và không thay người được giao kế hoạch.

Lựa chọn triển khai bảo thủ để tôn trọng “HUY chỉ xem”: nếu phép tính yêu cầu thay đổi bất kỳ lịch sử nào thuộc kế hoạch HUY, chặn lần lưu, chỉ rõ kế hoạch đó và giữ bản nháp; không bỏ qua lịch sử để tính tiếp. Được dùng dữ liệu HUY không thay đổi làm căn cứ chỉ đọc. Không tự mở lại kế hoạch HUY. Quy tắc này cần được người dùng xem trong lượt duyệt tài liệu.

## 8. Tồn, đặt trước và tiến độ

- Lịch sử hiệu lực và `TonCuonLe` phải phản ánh kết quả tính xuôi cuối cùng. Tồn bằng 0: HET; còn >0: ACTIVE. Không thêm trạng thái tồn mới vì CHECK hiện có chỉ cho hai giá trị này.
- Đặt trước giữ cách tính từ công việc chưa cắt của các kế hoạch ACTIVE, theo chiều dài kế hoạch. Lịch sử đã cắt 80 cho yêu cầu 100 vẫn loại toàn bộ công việc đó khỏi đặt trước; không tự đặt trước thêm 20.
- Nếu sau sửa tồn 330, đặt trước 340, lưu 330 và hiển thị thiếu 10. Không tự giảm 340, không chỉnh kế hoạch khác.
- Thiếu đặt trước là trạng thái tính từ dữ liệu hiện tại, không cần cờ dễ bị quên xóa. B2 hiển thị trên xem trước, chi tiết và thông tin tồn liên quan; B3 hiển thị lý do không cho cắt tiếp.
- B3 phải chặn cắt trên cuộn này cho đến khi đặt trước <= tồn; kiểm tra lúc quét/nạp phiên và kiểm tra lại trong giao dịch ghi. Dừng phiên cũ, yêu cầu tải lại nếu B2 vừa điều chỉnh.
- B2 không tự thêm đặt trước mới lên phần tồn không đủ. Sau khi người có trách nhiệm sửa kế hoạch để hết thiếu, bỏ cảnh báo/chặn theo dữ liệu thực tế mới.
- Chỉ nới điều kiện tồn < đặt trước cho giao dịch điều chỉnh thực tế hợp lệ. Giữ kiểm tra lượng dây thực có, mốc, nguồn, khóa ngoại, xung đột và các nghiệp vụ khác; không bỏ toàn bộ kiểm tra tồn dùng chung.
- Không đổi tiến độ theo độ lệch chiều dài. Có lịch sử hiệu lực vẫn là Đã thực hiện; yêu cầu 100 được hoàn thành bởi thực tế 80 theo quyết định người dùng. Có thể hiển thị chênh lệch để đối chiếu, không biến nó thành công việc chờ làm hoặc chờ duyệt chất lượng.

## 9. Hợp đồng B3

### 9.1 Không cho sửa thông số sau quét

Giao diện không có ô/nút cho nhập lại số cuối hoặc chiều dây; hiện thông số đọc từ hệ thống ở dạng chỉ xem. Bỏ đường bật lại hộp sửa thông số của phiên cắt liên tục.

Máy chủ tự xác định thông số trong giao dịch từ nguồn hiệu lực. Không tin các trường `end_value`/`direction` do trình duyệt gửi. Quy tắc tương thích đề xuất: chấp nhận chúng nếu bằng đúng trạng thái chuẩn để không làm hỏng yêu cầu gửi lại từ trình duyệt cũ; nếu khác thì từ chối với thông báo thông số không được sửa tại B3, không bỏ qua âm thầm và không cập nhật mốc.

B3 vẫn lấy chiều dài cắt mới từ kế hoạch. Không thêm ô nhập chiều dài thực tế trên B3. Nếu thực tế lệch, người phụ trách đối chiếu tại B2.

### 9.2 Cuộn lẻ và cuộn chẵn mới

Cuộn lẻ: dùng đúng `TonCuonLe` hiện tại, gồm các điều chỉnh B2 đã lưu; giữ chuẩn hóa QR và tra mã cuộn của bản ZIP.

**Lựa chọn bổ sung của người thiết kế, cần duyệt:** QR cuộn chẵn hiện chỉ chứa mã và chiều dài, nguồn cuộn chẵn không có cặp mốc vật lý. Khi bỏ nhập mốc ở B3, quy ước khởi tạo là `0 → L`, chiều thuận, với L là chiều dài cuộn đã kiểm chứng. Đây là mốc hệ thống ban đầu, không khẳng định tem vật lý luôn bắt đầu từ 0. Nếu thực tế khác, sửa tại B2 theo quy trình đối chiếu; không cho B3 tự nhập đè.

Không lấy mốc của một cuộn lẻ khác cùng sản phẩm làm mốc cuộn mới; không mở rộng định dạng QR hoặc thêm quy trình cấu hình trước cắt trong đợt này. Nếu quy ước `0 → L` không được duyệt thì phải chốt nguồn mốc cuộn chẵn trước khi triển khai B3, không được tự chọn ngầm.

### 9.3 Đọc lại và trình bày

Danh sách đã thực hiện của B3 phải đọc chiều dài thực tế hiệu lực, cùng các mốc lịch sử đã cập nhật. Hiển thị phân biệt “Kế hoạch” và “Thực tế”; công việc chưa làm vẫn hiển thị chiều dài yêu cầu.

Giữ lọc theo tài khoản được giao kế hoạch, phân trang, tìm kiếm, phân nhóm đã/chưa thực hiện của ZIP. Giữ danh tính người gửi ban đầu trong sổ thao tác cho phục hồi/chống gửi trùng, kể cả người thực hiện đã được B2 sửa.

Không dùng phản hồi cũ để khôi phục mốc trước khi B2 sửa. Giữ phiên bản đơn điệu; gửi bằng phiên cũ phải báo tải lại. Không tự nhận diện thay đổi chỉ bằng `MAX(id)` hoặc cặp mốc có thể quay về giá trị cũ.

## 10. Dữ liệu và tổ chức xử lý

Các tên lớp dưới đây là đề xuất kỹ thuật, người triển khai có thể đổi tên nhưng không đổi hợp đồng nghiệp vụ:

- Mở rộng mô hình đọc theo cuộn để mang đủ thứ tự gốc, kế hoạch/trạng thái kế hoạch, lịch sử hiệu lực, sổ gốc, chuỗi điều chỉnh và phiên bản.
- `ExecutionCutObservation`: mã thao tác, chiều dài thực tế, cặp mốc sau cắt, chiều cắt, xác nhận quan sát, lý do; có thể kèm xác nhận đổi mốc ranh giới giữ chiều dài.
- Bản nháp tách quan sát đã xác nhận khỏi giá trị tạm nhập và kết quả suy ra. Một cuộn chỉ có một chuỗi điều chỉnh cho một lần lưu; chọn qua nhiều dòng không tạo các bản nháp mốc tranh nhau.
- Bộ tính thuần, ví dụ `ExecutionReconciliationPlanner`, nhận chuỗi hiệu lực + quan sát, trả lỗi ranh giới hoặc kết quả suy ra/tác động. Giao diện và lớp lưu cùng dùng một bộ quy tắc; không viết hai phép tính khác nhau.
- Preview trả cả các dòng có thay đổi và dòng người dùng xác nhận giữ nguyên, tổng tồn/đặt trước, thiếu, kế hoạch bị ảnh hưởng. Không ghi database trong preview.
- Bỏ ràng buộc bằng kế hoạch ở cả `InputError`, bộ tính và khóa sửa dòng sau. Không chỉ sửa điều kiện ở giao diện.

### Ghi và kiểm tra đồng thời

Giữ mã lần lưu/fingerprint và một giao dịch SQLite ghi cho tất cả cập nhật. Đọc lại nguồn, quyền, kế hoạch, chuỗi và phiên bản trong giao dịch; chạy lại đối chiếu, rồi cập nhật lịch sử, tồn, nhật ký và kết quả. Lỗi ở bước nào hủy toàn bộ lần lưu, giữ bản nháp UI.

Fingerprint phải gồm đầy đủ quan sát, chiều, mốc, phạm vi và mọi dữ liệu ảnh hưởng kết quả. Lưu lại cùng mã/nội dung/tài khoản trả đúng kết quả cũ; không thực hiện điều chỉnh hai lần.

Không sửa `B3ThaoTac.TruocJson/SauJson` hoặc danh tính thao tác gốc. Mở rộng việc đọc điều chỉnh hiệu lực để hiểu cả điều chỉnh chiều dài cũ và đối chiếu thực tế mới; không dùng lại kiểm tra bắt bằng kế hoạch trong đường đọc/ghi mới.

Đề xuất giữ các bảng nhật ký hiện có: sự kiện `DOI_MOC`, đối tượng CUT/REEL phù hợp, lý do mới phân biệt đối chiếu thực tế với sửa mốc/chiều dài cũ. Giữ phong bì JSON trước/sau có thể kiểm chứng; bổ sung quan sát, ranh giới được xác nhận và dòng tính lại vào kết quả lần lưu. Không xóa hay đổi nghĩa nhật ký cũ. Nếu triển khai cần đổi cấu trúc, dùng tệp SQL migration riêng có kiểm thử, không tự chạy trên DB thật khi khởi động.

### Quyền và khóa

Dùng cùng điều kiện được lên kế hoạch hiện có, áp dụng cả ở lớp ghi dữ liệu; không giới hạn chỉ chủ kế hoạch hoặc chỉ quản trị. Người sửa phải đăng nhập, tài khoản hoạt động; giữ kiểm tra khóa dữ liệu hệ thống. Không mở lại hoặc thêm quyền riêng vì việc đối chiếu.

Căn cứ hiện tại: `MainForm.btnXuatKho_Click` chỉ kiểm tra `UserContext.IsAuthenticated` trước khi mở `UC_LapKeHoachCatDay`; điều kiện `LAP_KE_HOACH` ở phần hiển thị nhóm chức năng đang bị chú thích. Không tự kích hoạt điều kiện phân quyền đang bị chú thích hoặc tự giới hạn theo role Plan. Dùng cùng điều kiện truy cập lập kế hoạch đang thực sự có hiệu lực, cộng kiểm tra tài khoản hoạt động/khóa dữ liệu như lớp lưu hiện tại.

## 11. Ví dụ nghiệm thu bắt buộc

Đầu vào chung: cuộn 500 m, mốc gốc 0→500; kế hoạch 100/50; hệ thống ban đầu ghi thực tế 100/50 và tồn 0→350; không đảo chiều.

| Ca | Quan sát người dùng tại lần 2 | Đối chiếu ngược | Kết quả cuối |
| --- | --- | --- | --- |
| 100/70 | Thực tế 70, còn 0→330 | Trước lần 2 là 0→400, khớp sau lần 1; không sửa lần 1 | Lần 1: 100, 0→400; lần 2: 70, 0→330; tồn 330 |
| 120/50 | Xác nhận 50, còn 0→330 | Trước lần 2 là 0→380, không khớp 0→400; sửa lần 1 thành 120, còn 0→380; khớp nguồn 500 | Lần 1: 120, 0→380; lần 2 giữ 50, mốc tính lại 0→330; tồn 330 |
| 120/70 | Thực tế 70, còn 0→310 | Trước lần 2 là 0→380; sửa lần 1 thành 120, còn 0→380; khớp nguồn 500 | Lần 1: 120, 0→380; lần 2: 70, 0→310; tồn 310 |

Trong cả ba ca: kế hoạch 100/50 giữ nguyên; cả hai đoạn vẫn Đã thực hiện; B3 sau nạp lại hiển thị đúng thực tế/mốc; sổ gốc không bị sửa; nhật ký có người/lý do/trước/sau.

Các ca bổ sung:

1. Trước lần 3 kế hoạch 70, phát hiện còn 0→320: bắt đầu kiểm tra lần 2; không tạo lịch sử lần 3, không tự gán chênh 30 cho lần 2. Nếu lần 1 xác nhận 100 thì lần 2 phải xác nhận thực tế 80; nếu không, tiếp tục đối chiếu ngược.
2. Chỉ nhập tồn 330, chưa biết phân chia: không tự chọn 100/70 hoặc 120/50; chưa đủ điều kiện lưu.
3. Kế hoạch 100, thực tế 80: tồn tăng tương ứng so với bản ghi 100; công việc vẫn hoàn thành, không tự phát sinh 20 m hoặc 100 m cắt lại.
4. Tồn 330, đặt trước 340: lưu được đúng 330; thiếu 10 hiển thị ở B2/B3; B3 từ chối cắt, hết chặn khi kế hoạch được xử lý để hết thiếu.
5. Dòng sau thuộc kế hoạch ACTIVE khác: giữ chiều dài thực tế của dòng đó, tính lại mốc và báo đủ mã kế hoạch; dữ liệu UI xác nhận không bị ghi đè ngầm.
6. Dòng cần thay đổi thuộc HUY: chặn có lý do, không ghi một phần. Dòng HUY chỉ dùng làm căn cứ không đổi vẫn được đọc.
7. Mốc 0→500 thực tế đánh số 10→510 cùng chiều dài: có thể xác nhận sửa cách đánh số, không tự coi 10 m là hao hụt. Đổi chiều trước/sau cắt phải tính được xuôi/ngược, chỉ đổi chiều cũng phải có trong yêu cầu lưu.
8. Cắt hết cuộn, số đầu bằng số cuối: HET, vẫn giữ được chiều cắt đã xác nhận để đối chiếu; sửa hợp lệ có thể đưa tồn từ HET thành ACTIVE.
9. Sửa quan sát trước làm sai quan sát sau đã xác nhận: báo mâu thuẫn, giữ nội dung, không lưu.
10. Cắt quá chiều dài vật lý, mốc âm, mét lẻ, thiếu nguồn/sổ gốc, đăng nhập/khóa/quyền không hợp lệ: chặn; không ghi dữ liệu.
11. B3 đang mở phiên, B2 sửa và lưu: B3 cũ không cắt tiếp bằng dữ liệu cũ; nạp lại dùng tồn mới.
12. Sửa sau sửa: tính từ lịch sử hiệu lực và nhật ký có kiểm chứng; không nhân đôi điều chỉnh; phát lại mã lần lưu không thay tồn lần nữa.
13. Đổi dòng, đóng/hủy, lỗi SQLite giữa giao dịch và xung đột phiên bản: giữ quy tắc bản nháp, rollback và thông báo hiện có.
14. Hồi quy hoàn tác ghi nhầm, lấy nguyên cuộn, chuyển chẵn thành lẻ, QR tiền tố của ZIP, tìm kiếm/phân trang B3 và bảo toàn bản nháp kế hoạch cha.

## 12. Lựa chọn bổ sung và phần giao cho người triển khai

Các nội dung sau là đề xuất của người thiết kế, không gán thành lời người dùng đã chốt:

1. Khởi tạo cuộn chẵn chưa có mốc bằng 0→L, chiều thuận; điểm cần được duyệt rõ ở mục 9.2.
2. Giữ nguyên combobox hoàn tác trong phạm vi này vì mục 10 của cuộc thảo luận chưa chốt.
3. Không sửa cả các mốc dẫn xuất của lịch sử HUY; chặn nếu bị ảnh hưởng như mục 7.4.
4. Xác nhận ranh giới đổi cách đánh số được ghi riêng, giữ chiều dài, không dùng chênh lệch số để suy đoán tiêu thụ.
5. Tương thích yêu cầu B3 cũ chỉ khi thông số gửi trùng thông số chuẩn; từ chối thông số khác ngay ở máy chủ.
6. Dùng cảnh báo thiếu đặt trước tính động thay vì thêm trạng thái/cờ tồn mới.

Giao cho người triển khai: bố trí chính xác các điều khiển trong form hiện có, tên lớp/tệp, cách tổ chức dữ liệu preview, tối ưu truy vấn, bộ kiểm thử C#/PHP/JavaScript và cách đóng gói bản B3 cập nhật. Các lựa chọn này không được đổi nghiệp vụ, tự thêm bước duyệt của người khác hoặc thay thế các quan sát người dùng đã xác nhận.

## 13. Trình tự tiếp theo

Rà soát độc lập bản thiết kế theo góc nhìn người triển khai; cập nhật các chỗ thiếu dựa trên quyết định đã có hoặc ghi rõ lựa chọn bổ sung. Trình tài liệu cụ thể cho người dùng duyệt trước khi dùng `superpowers:writing-plans`. Chưa sửa mã nghiệp vụ hoặc database thật ở bước thiết kế.

## 14. Kết quả rà soát bản thiết kế

Đã có một tác nhân độc lập đọc bản thiết kế và rà theo góc nhìn người triển khai, gồm đối chiếu ngược/kiểm chứng xuôi, ranh giới mốc/chiều, quyền, mốc B3 cuộn chẵn, nhật ký cũ và kế hoạch HUY. Kết luận: “không còn điểm quan trọng chưa rõ”. Kết luận này không thay cho việc người dùng duyệt các lựa chọn bổ sung ở mục 12.

Đã kiểm tra riêng phép tính ba ca 100/70, 120/50, 120/70: tồn cuối lần lượt 330, 330, 310 m; tính ngược đều trở lại chiều dài nguồn 500 m. Các mẫu đổi chiều/lật cặp mốc và cắt hết cũng nhất quán về phép tính. Đây là kiểm tra toán của thiết kế, không phải kết quả kiểm thử chức năng đã lập trình.

Phạm vi thay đổi tại thời điểm trình duyệt: chỉ thêm tài liệu thiết kế này. Trạng thái vẫn là chờ người dùng duyệt trước khi lập kế hoạch triển khai; không đánh dấu tính năng đã hoàn thành.
