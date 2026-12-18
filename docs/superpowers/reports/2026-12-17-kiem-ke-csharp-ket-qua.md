# Kết quả kiểm tra phần C# của Kiểm kê kho (B1, B2, B5)

Ngày chạy: 17/12/2026. Nhánh `kiemke-csharp-b1-b2-b5` (kiểm tra ở bản 76be8ac, bổ sung công cụ chạy ở 77fd315, sửa sau rà soát cuối ở đợt sửa cuối cùng). Mọi lần chạy chỉ dùng dữ liệu tạm (bản dựng thử), không mở cơ sở dữ liệu thật. Các thay đổi đã commit trên nhánh riêng, chưa gộp vào `master`.

**Tóm tắt một dòng:** biên dịch sạch, các bài kiểm thử chạy được đều đạt; nhưng còn nhiều việc chưa kiểm chứng được trên máy này và nhiều việc đã hoãn theo thiết kế. Tài liệu này **không** nói rằng đã sẵn sàng đưa vào sản xuất.

## 1. Biên dịch
- Biên dịch lại từ đầu: **0 lỗi**, 1201 cảnh báo.
- Em so với bản gốc (92ab7f9): không có loại cảnh báo mới nào ở các file đã sửa (cảnh báo cũ vẫn còn như trước).

## 2. Chạy lại toàn bộ kiểm thử
- Chạy bằng công cụ `Run-B1B5-QA.ps1` (thư mục kết quả mới `QA_REPORT_KIEMKE_01`): **28 mục, tất cả thoát mã 0** (3 bài SQL/Python gồm kiểm tra migration, biên dịch, và 24 bài PowerShell của B1–B5, Sửa thực hiện, Tạo tồn đầu, Chi tiết tồn...). Không có bài nào lỗi.
- Commit 77fd315 đã thêm 8 bài kiểm thử `KiemKe.*` vào công cụ chạy. Lần chạy lại (`QA_REPORT_KIEMKE_02`): **36 mục, tất cả thoát mã 0** (gồm cả 8 bài `KiemKe.*`). Trước đó em đã chạy riêng từng bài:

| Bài kiểm thử | Kết quả |
|---|---|
| KiemKe.SignedStock (tồn có dấu) | 9/9 đạt |
| KiemKe.B1Guard (chặn sửa/xóa phiếu B1) | 9/9 đạt |
| KiemKe.B1View (hiển thị B1, tồn đầu, tem) | 10/10 đạt |
| KiemKe.B2 (lập kế hoạch cắt dây) | 9/9 đạt (từ 18/12 các ca "bị chặn" còn kiểm cả lý do báo lỗi) |
| KiemKe.B5 (báo cáo tồn) | 9/9 đạt |
| KiemKe.WaitingExport (hàng chờ xuất) | 6/6 đạt |
| KiemKe.LegacyRemoved (xóa đường báo cáo cũ) | 4/4 đạt |
| KiemKe.Flag (cờ kiểm kê) | 11/11 đạt khi chạy trong môi trường Windows PowerShell 5.1 sạch; **1 ca báo lỗi** khi khởi chạy từ PowerShell 7 do lỗi môi trường (không tìm thấy lệnh `Get-FileHash`), không phải lỗi chương trình. Chạy lại ở môi trường sạch thì đạt. Ngày 18/12, ca `B2_va_B5_nut_bi_chan_khong_chay_truy_van_DB_khong_doi` quá thời gian chờ 8 giây ở 3 lần chạy đầu ngay sau khi biên dịch lại, rồi đạt liên tiếp ở các lần sau (chập chờn theo thời gian, không phụ thuộc thay đổi mã). |
| UC_BCTonKho.Static, DB_Base.Config | đạt |

- Sau đợt sửa cuối cùng (sau rà soát toàn nhánh) có thêm 3 ca kiểm thử: KiemKe.Flag `B5_o_tim_kiem_Ton_kho_TP_bi_chan`, KiemKe.B1View `Tem_ton_dau_theo_ton_nhom_co_dau`, KiemKe.B2 `Pool_co_nhom_mau_thuan_thieu_bang_dat_truoc_khop_B5` (xem mục 18). Ngày 18/12 thêm KiemKe.Flag `B5_o_tim_kiem_chi_doc_co_mot_lan_moi_lan_go` (ô tìm kiếm chỉ đọc cờ một lần mỗi lần gõ).
- **Không chạy được / không chạy** (nêu rõ): các bài cần bản sao dữ liệu thật (RealSnapshot, Report, NguoiCat, SaveFlow, ExecutionEdit.RealDatabase, TTThanhPham.CongDoan, verify_real_snapshot); bộ nghiệm thu giao diện `UC_BCTonKho.Acceptance` (hệ điều hành/phần mềm diệt virus chặn chạy file thực thi tự biên dịch; chạy trong tiến trình thì bị tràn bộ nhớ ngăn xếp ở các ca giao diện); và vài bài ngoài phạm vi nhánh này (báo cáo dừng máy, ca làm việc, tìm kiếm sản phẩm).

## 3. Ma trận nghiệm thu TC1–TC14

(Mỗi dòng nêu tên bài/ca kiểm thử em thật sự đã chạy.)

| TC | Nội dung | Ca đã chạy | Kết luận |
|---|---|---|---|
| 1 | Nhập 49, phiếu −4 → 45 | SignedStock `TC1_49_nhap_phieu_am_4_ra_45`; B5 `TC11_tong_chi_tiet_excel_deu_45` | Đạt. Lưu ý: B2 dùng chung hàm tính tồn nhưng chưa có ca riêng khẳng định "45" qua màn B2 |
| 2 | Kiểm 52 | SignedStock `TC2_phieu_duong_3_ra_52`; B5 `TC2_kiem_52_deu_52` | Đạt (cùng lưu ý B2) |
| 3 | Lấy nguyên 45 → tồn 0, nguồn dương còn 4 không được đề xuất | SignedStock `TC3_lay_nguyen_45_...`; B2 `TC3_goi_y_khong_de_xuat_nguon_con_4` | Đạt |
| 4 | Số âm hợp lệ, cảnh báo, mâu thuẫn 49/10/6/5 | SignedStock `TC4a`, `TC4b`, `TC4c`; B5 `Mau_thuan_49_10_6_5...`, `Nguon_thuong_am_va_lineage_hong...`; B2 `Mau_thuan_chuyen_le_chan_cam_ket_moi`, `Pool_co_nhom_mau_thuan_thieu_bang_dat_truoc_khop_B5` | Đạt |
| 5 | Sửa/xóa phiếu KIEM_KE bị chặn ở tầng ghi | B1Guard `TC5_sua_xoa_phieu_KIEM_KE_bi_chan` | Đạt |
| 6 | Phiếu trước kiểm kê bị khóa; nhóm khác xóa được; phiếu sau vẫn sửa được | B1Guard `TC6_*` (3 ca) và 4 ca bổ sung về đổi mã Bin/sản phẩm/quy cách | Đạt |
| 7 | B1 hiển thị loại phiếu, tồn đầu, không in tem từ phiếu âm, xóa phiếu cha | B1View (10 ca) và B1Guard `Ghi_dung_loai_phieu` | Đạt (hiển thị kiểm bằng giao diện chạy trong bộ nhớ, chưa nhìn bằng mắt trên máy thật) |
| 8 | Đặt trước 80, thực tế 70 → thiếu 10 | B2 `TC8_...` | Đạt |
| 9 | Tồn 0, đặt trước 15 → vẫn nhận diện thiếu | B2 `TC9_...` | Đạt |
| 10 | Sửa giảm kế hoạch, cuộn HẾT, dữ liệu cũ phát hiện lúc lưu | B2 `TC10_*` (3 ca), `Nhom_am_khong_tu_dieu_chinh`; B1View `Kiem_tra_sau_thay_doi_...` | Đạt |
| 11 | B5: tổng, chi tiết, Excel cùng 45 | B5 `TC11_...` và 3 ca bộ lọc/đếm | Đạt (bộ nghiệm thu giao diện chưa chạy được) |
| 12 | Hàng chờ xuất: có/chưa có kết quả kiểm kê | WaitingExport `TC12_co_ket_qua...`, `TC12_chua_co_ket_qua...` + 4 ca liên quan | Đạt (trên dữ liệu thử) |
| 13 | Xóa đường báo cáo cũ | Biên dịch 0 lỗi; LegacyRemoved (4 ca) | Đạt về mặt mã nguồn; **chưa chạy** bộ nghiệm thu `Acceptance` đã sửa |
| 14 | Cờ kiểm kê | Flag (11 ca, gồm ô tìm kiếm nhóm "Tồn kho TP" của B5) | **Đạt một phần**: tab Thành Phẩm (B1), các nút B5 và ô tìm kiếm "Tồn kho TP" chạy thử được và dữ liệu không đổi; **màn B2 chỉ kiểm tra bằng đọc mã nguồn** (MainForm kết nối cơ sở dữ liệu thật nên không dựng thử được); chưa kiểm tra tay bằng chuột và Ctrl+Tab |

Không có TC nào ở trạng thái "chưa xác minh", nhưng TC1, TC2, TC13, TC14 có lưu ý như trên.

## 4. Cổng trước khi đưa vào sản xuất

**Đã hoãn theo thiết kế (chưa làm, đã báo ở đầu dự án):**
1. Đồng bộ công thức sang Laravel (`SimplePlanRepository.php`, `InventoryRepository.php`) — hoãn.
2. B3 bảo vệ mốc kiểm kê khi sửa/hoàn tác; B4 đọc tồn hiệu lực và xử lý tem — hoãn. Thêm vào mục này: **hoàn tác B3** (`ExecutionEdit_DB.Undo.cs` dòng 23 và 38) xóa `LichSuCat` / `LichSuLayCuon` / `TonCuonLe` mà không kiểm tra kiểm kê, và để lại `KiemKeKhoChiTiet.LichSuCat_ID` / `LichSuLayCuon_ID` trỏ vào dòng không còn tồn tại (hai cột này không có khóa ngoại — FK, ràng buộc tham chiếu giữa hai bảng).
3. Đồng bộ file migration cho mọi ứng dụng dùng chung cơ sở dữ liệu — hoãn.
4. Nâng số phiên bản ứng dụng (`AppVersion`) để bản C# cũ không chạy trên DB đã có phiếu âm — hoãn, chưa nâng.
5. Giao diện bật/tắt cờ `KiemKeKho` — hoãn (hiện mới chỉ đọc cờ).
6. KK1–KK5 — hoãn. Theo handoff 14.6: không đưa kiểm kê vào sản xuất chỉ vì KK1–KK5 chạy được.
7. Đo thời gian khóa ghi SQLite — hoãn, chưa đo.

**Việc mới phát sinh, cần xử lý hoặc chủ nghiệp vụ quyết:**
8. Bộ nghiệm thu giao diện (`UC_BCTonKho.Acceptance`) không chạy được trên máy này; cần chạy lại trên máy Windows bình thường. Ca 10-12 đã đổi kết quả mong đợi sang "báo mâu thuẫn, không công bố số" đúng spec 6.2/TC4; chưa tự chạy so sánh với bản gốc.
9. Các bài kiểm thử trên bản sao dữ liệu thật (RealSnapshot...) chưa chạy; chưa thử trên bản sao CSDL thật nào.
10. Migration mới chỉ thử trên dữ liệu mẫu: chưa biết cấu trúc thật của bảng `ConfigApp` và các chỉ mục/trigger hiện có của `TTNhapKhoTP`. Phải chạy thử trên bản sao thật (dùng `KIEM_TRA_SCHEMA_KIEMKE.sql` trước); nếu thiếu `ConfigApp` migration sẽ tự hủy.
11. Cột `ThoiGianDuyet` đang sắp xếp theo chữ: mọi nơi ghi (Android/Laravel/C#) phải dùng cùng một định dạng ISO.
12. Chưa có chỉ mục cho `KiemKeKhoChiTiet(LichSuCat_ID)` và `(LichSuLayCuon_ID)`; có thể chậm khi dữ liệu lớn.
13. Phiếu tồn đầu cũ bị migration gán nhãn `SAN_XUAT`, nên chức năng tra cứu/in lại tồn đầu (`DocLotTonDau`) không nhận ra các phiếu cũ đó; chức năng in lại tem ở B3/B4 (`ExecutionEdit_DB.Print.cs` dòng 112) cũng bị ảnh hưởng tương tự. Chủ dự án đã quyết có thể nhập lại dữ liệu B1–B5 cũ; nếu giữ dữ liệu cũ thì phải gán nhãn lại.
14. Nếu bảng `ConfigApp` thiếu hoặc DB không truy cập được, các chỗ kiểm tra cờ sẽ báo lỗi chưa xử lý (theo yêu cầu là không nuốt lỗi).
15. Chưa kiểm tra tay: bấm chuột và Ctrl+Tab vào tab Thành Phẩm khi cờ bật.
16. `MainForm.cs`: thay đổi đúng **một dòng** chèn thêm `if (KiemKeKhoGuard.ChanNeuKiemKe()) return;` trong `btnXuatKho_Click`, ngay sau khối kiểm tra đăng nhập (`IsAuthenticated`). Không thêm dòng `using` nào (`using DG_TonKhoBTP_v02.UI;` đã có sẵn ở dòng 9). Chủ dự án cần gắn lại dòng này lên bản `MainForm.cs` đang sửa dở của mình.
17. Bài `KiemKe.Flag` phải chạy trong Windows PowerShell 5.1 sạch (công cụ `Run-B1B5-QA.ps1` đã gọi đúng như vậy).
18. Các điểm cần chủ nghiệp vụ xác nhận (đã ghi trong nhật ký): công thức "thiếu" khi tồn âm có đặt trước; loại đối tượng `CHUA_DINH_DANH` do bảng kiểm kê cho phép thêm; khả dụng có thể hiện số âm ở nhóm mâu thuẫn/âm có đặt trước; một số đường sửa dữ liệu khác chưa có chốt chặn. Đã sửa trong đợt sửa cuối cùng: (a) ô tìm kiếm của nhóm "Tồn kho TP" ở B5 (gợi ý, chọn, ô "Gồm hết tồn") bị chặn khi cờ bật — ngày 18/12 đã chỉnh để chỉ đọc cờ và hiện thông báo một lần cho mỗi lần gõ (từ ký tự đầu tiên đến khi ô trống lại, chọn mục hoặc đổi bộ lọc), thay vì mỗi phím một lần; (b) in tem tồn đầu nay đòi thêm tồn cả nhóm có dấu > 0 (nhóm mâu thuẫn coi như hết tồn), không chỉ theo từng nguồn; (c) B2 coi toàn bộ đặt trước là "thiếu" khi pool có nhóm mâu thuẫn, khớp với số khả dụng âm của B5.

**Điểm bàn giao bổ sung (sau rà soát toàn nhánh):**
19. **Chạy migration trước, rồi mới dùng bản chương trình mới.** Trên mọi bản sao CSDL, phải áp dụng `database/Migration_KiemKe_20261217.sql` **trước** khi chạy bản mới — cho cả B1 lẫn B2/B5. Nếu không, chương trình sẽ báo lỗi SQLite thô kiểu "no such column: LoaiNhapKho" hoặc "no such table" (nghĩa là "không có cột / không có bảng") thay vì thông báo tiếng Việt.
20. **Kiểm kê không chênh lệch thì không khóa.** Khi một nhóm được kiểm kê mà không có chênh lệch, không có phiếu `KIEM_KE` nào được ghi, nên các phiếu cũ của nhóm đó vẫn sửa/xóa được. KK4/KK5 cần quyết cách xử lý (ví dụ khóa theo các dòng `KiemKeKhoChiTiet` đã duyệt).
21. **Hoàn tác B3** xóa lịch sử cắt/lấy cuộn và cuộn lẻ mà không kiểm tra kiểm kê, để lại liên kết treo trong `KiemKeKhoChiTiet` — đã ghi vào mục 2 (cổng B3/B4).
22. **Phiếu tồn đầu cũ** bị gán nhãn `SAN_XUAT`: mất chức năng in lại tồn đầu (`DocLotTonDau`) và in lại tem B3/B4 (`ExecutionEdit_DB.Print.cs:112`) — xem mục 13.
23. **Gợi ý tên sản phẩm ở B2** ẩn những sản phẩm mà mọi pool đều ≤ 0, trong khi lưới kết quả vẫn hiện các sản phẩm đó (`LapKeHoachCatDay_DB.cs` khoảng dòng 213–217). Người dùng tìm theo tên có thể không thấy gợi ý dù sản phẩm có dòng thiếu.
24. **Kiểm tra đặt trước khi xóa/sửa phiếu B1** tính theo sản phẩm, còn pool của B2 tính theo sản phẩm + chiều dài cuộn (`NhapKho_DB.cs` dòng 859–925, có từ trước nhánh này). Ngoài ra đặt trước trên một cặp (sản phẩm, chiều dài) không còn dòng nguồn nào thì bị bỏ qua (`LapKeHoachCatDay_DB.cs:1785`).
25. **Khóa B1 có thể khóa thừa cuộn lẻ** (an toàn, chỉ chặn nhiều hơn cần): khi xét nhóm, khóa B1 tính cả các dòng cuộn lẻ (có số đầu/số cuối). Sửa một dòng nếu muốn: thêm `AND cd.SoDau IS NULL AND cd.SoCuoi IS NULL` vào `NhomDongNhapKhoSql` (`NhapKho_DB.cs`).
26. **Thiếu của chính kế hoạch đang mở không hiển thị**: khi mở lại một kế hoạch đã lưu, phần thiếu do chính kế hoạch đó giữ chưa được hiện (đặt trước chỉ tính các kế hoạch khác).

**Quyết định của chủ dự án ngày 18/12/2026 (sau khi thảo luận các điểm còn mở):**
27. Câu 1 (mục 20): **giữ nguyên**, chỉ khóa phiếu cũ khi nhóm đã có phiếu `KIEM_KE`.
28. Câu 2 (mục 26): để cho chức năng duyệt kiểm kê của ứng dụng C# làm ở giai đoạn sau. Chức năng đó sẽ gồm cảnh báo thiếu tồn trước khi duyệt ("tiếp tục hay quay lại") và màn hình theo dõi thiếu tồn sau duyệt (`TODO-B2-THIEU-TON-SAU-KIEM-KE`: nhóm sản phẩm/quy cách hoặc ID cuộn, lượng đặt trước, tồn, lượng thiếu, kế hoạch liên quan; không tự sửa hay hủy kế hoạch). Đợt này không thêm gì cho việc này.
29. Câu 3: không làm gì. Một chuỗi QR là một cuộn thật; cuộn chẵn chỉ tính số lượng theo nhóm cùng Lot và chiều dài; cuộn lẻ mặc định số lượng 1, chiều dài = |số đầu − số cuối|. Vì vậy một dòng lấy nguyên cuộn có `SoLuong` bằng 1 và không có trường hợp "lấy 2 đếm thấy 1".
30. Câu 4: **giữ giá trị `CHUA_DINH_DANH`** (5 giá trị loại đối tượng kiểm kê). QR không tìm thấy cuộn: giữ lỗi, không gán nguồn giả, không ảnh hưởng tồn, dùng khóa tạm theo chuỗi QR chính xác; việc ghi dòng này thuộc KK2/KK3.
31. Câu 5 (mục 13): **không viết mã**; dữ liệu B1–B5 cũ được phép xóa và nhập lại.
32. Phân công: ứng dụng Android làm ba việc (lập kế hoạch cắt dây dạng đơn giản, xác nhận xuất kho, kiểm kê); ứng dụng C# làm hai việc: (i) sửa mã để hỗ trợ ba việc trên thành một chuỗi công việc hoàn chỉnh (đang làm), (ii) chức năng đổi cờ `KiemKeKho` và chức năng duyệt kiểm kê (chưa làm ở giai đoạn này).

Ghi chú: chạy lại từ đầu **không phát hiện hồi quy** ở các bài B1–B5 và Sửa thực hiện hiện có.
Báo cáo kỹ thuật đầy đủ (vùng làm việc tạm, có thể bị xóa): `task-10-report.md`, `final-fix-report.md` trong `.superpowers/sdd/2026-12-17-kiem-ke-csharp-b1-b2-b5/`. Bằng chứng chạy: `QA_REPORT_KIEMKE_01\`, `QA_REPORT_KIEMKE_02\` (chưa commit).
