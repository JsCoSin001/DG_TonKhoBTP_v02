# Hoàn thiện B1–B5 — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Hoàn thiện tồn kho B5, tiến độ B2, sửa/hoàn tác B3, xác nhận/hủy xuất B4 trên C# và in tem QR, bảo toàn dữ liệu dùng chung.

**Architecture:** Kế thừa WinForms, các model/DB hiện hành và ExecutionEdit. B4 ghi riêng bốn trường xuất theo dữ liệu đã lưu; B3 giữ giao dịch và bản nháp riêng. B5 thống nhất số liệu từ nguồn và lịch sử có hiệu lực, không xây sổ kho mới. Android/Laravel chỉ bàn giao TODO.

**Tech Stack:** C# / .NET Framework 4.8, WinForms, System.Data.SQLite, Windows PowerShell 5.1 STA, MSBuild x64, PHP SQLite cho fixture hiện có; sử dụng thư viện in/Excel/QR sẵn có.

**Spec:** `docs/superpowers/specs/2026-12-11-b1-b5-design.md` (001, người dùng phê duyệt ngày 11/12/2026, không bổ sung). Đọc đầy đủ đặc tả trước khi thực hiện từng task. Căn cứ bổ sung: `HANDOFF_DG_TonKhoBTP_B1_B5_20261210.zip`, `DG_TonKhoBTP_v02-codex-tao-ton-dau.zip`, `CatDay_DG-main.zip`, `QLSX_v02.db`, hai file Form mới nhất. Quyết định mới nhất thay thế thiết kế cũ xung đột.

**Trạng thái:** KẾ HOẠCH TRÌNH DUYỆT — chưa lập trình, chưa chạy kiểm thử ứng dụng, chưa commit. Các tên mới dưới đây là đề xuất triển khai, không phải API đã tồn tại. Chỉ thực hiện sau khi duyệt kế hoạch và có môi trường phù hợp.

## Global Constraints

- Không viết lại kho, không thiết kế quá mức, không thêm quyền, nhật ký B4, báo cáo lịch sử, nhập trả hoặc tự động cắt bù.
- Không sửa DB công ty. Không dùng tích hợp B3 cũ trong repo C# ghi đè Android hiện tại.
- Đơn vị chung khi cộng tổng là mét nguyên; số lượng cuộn giữ riêng theo loại, không cộng số cuộn với mét. Không lấy lưu kho để cấp phát kế hoạch mới. Không lọc theo FlgXuatKho khi tính tồn nguồn hoặc lượng đặt trước.
- Q04=A: dtBatDau_TP, dt_KetThuc_TP, cbxBatDau_TP, cbxKetThuc_TP giữ nguyên chưa hoạt động.
- B3 chỉ lưu khi nhấn btnLuuThayDoi; B4 cập nhật độc lập ngay sau Yes, cả hai chiều. B4 không kiểm tra HasChanges để chặn thao tác. Không tự lưu/xóa bản nháp B3.
- Không xác minh đã cắt vật lý hay chưa khi hoàn tác; thông báo tác động dữ liệu. Chênh lệch chiều dài thực tế/kế hoạch chỉ cảnh báo Yes/No; kiểm tra ràng buộc kỹ thuật và đặt trước vẫn bắt buộc.
- Khóa toàn bộ sửa B3 đã xuất; chặn tác động gián tiếp; giữ nguyên nhật ký B3. Không sửa B4 riêng metadata. Khi hủy xóa ba metadata; khi xuất ghi tài khoản Edit và UTC hiện hành.
- Giữ thiết kế Form mới nhất. Không thêm form/control ngoài phần đã duyệt; UI chọn nhiều tem mới phải được duyệt riêng nếu không có thành phần tái sử dụng.
- Không thêm SQL ngoài migration B4 nếu chưa chứng minh cần thiết và được duyệt. Không chạy reset trên DB gốc. Không coi TODO Android đã hoàn thành.
- Mỗi task: test thất bại đúng nguyên nhân → code tối thiểu → test đạt → kiểm tra diff → commit riêng. Không sửa assertion chỉ để làm xanh; chỉ cập nhật những assertion bị thay đổi rõ bởi Q01–Q22.

## Review Focus

1. Thêm 4 cột vào mỗi bảng làm `SELECT *` thay hình dạng JSON/dictionary của lịch sử B3 và có thể khiến kiểm tra ledger cũ thất bại; metadata B4 không thuộc bất biến B3. Test T02-A3.
2. ReloadPreservingDraft hiện có thể tự đổi snapshot/ChangeId; khi B4 commit phải không bỏ nháp hoặc vô tình chấp nhận sửa B3 từ ứng dụng khác. Test T06-A4/A5.
3. ID lịch sử CUT/TAKE trùng; cập nhật, tiến độ, in và báo cáo phải nhận đúng loại. Test T05-A3, T07-A3, T08-A2.
4. Hàng chẵn chuyển lẻ nhiều lần cắt, nguồn HET còn lưu, join đặt trước nhiều dòng; không mất hoặc nhân số mét. Test T03-A1/A2.
5. B4 commit thành công nhưng refresh UI lỗi hoặc người dùng đổi trạng thái trong lúc Save; không báo thất bại giả hoặc ghi lần nữa. Test T06-A6.

## Gói triển khai và phụ thuộc

| Gói | Task | Đầu ra tự kiểm thử | Phụ thuộc |
|---|---|---|---|
| WP01 | T01–T02 | Môi trường/fixture, migration và tương thích ledger | Không |
| WP02 | T03–T04 | B5, số liệu đối chiếu và Excel | WP01 |
| WP03 | T05–T06 (T05a/T05b) | B3/B4, kiểm tra đồng thời và Q22 | WP01; WP02 dùng để đối chiếu |
| WP04 | T07 | Tiến độ B2, refresh cha | WP03 |
| WP05 | T08 | In tem từ B2 | WP03–04; duyệt UI/thiết bị nếu cần |
| WP06 | T09–T10 | Bảo vệ B1/B2, nghiệm thu C#, TODO Android | T01–T08 |

Có thể làm WP02 độc lập với WP03 sau WP01 nhưng khi nghiệm thu chung phải dùng cùng fixture và quy tắc tồn. Ưu tiên tuần tự để giảm xung đột sửa file. T01–T10 là mười task chính, T05 chia hai phần có cổng kiểm thử riêng.

## Đường dẫn và bản đồ file

Các đường dẫn C# dưới đây tương đối từ thư mục gốc repo, không phải đường dẫn ZIP. Để gọn, trong các task dùng các tiền tố chính xác:

- `P = DG_TonKhoBTP_v02/`
- `X = DG_TonKhoBTP_v02/Database/Kho/XuatKho/`
- `M = DG_TonKhoBTP_v02/Models/Kho/XuatKho/`
- `U = DG_TonKhoBTP_v02/UI/NghiepVuKhac/Kho/XuatKho/`
- `S = DG_TonKhoBTP_v02/Database/Kho/TonKho/`
- `SM = DG_TonKhoBTP_v02/Models/Kho/TonKho/`
- `SU = DG_TonKhoBTP_v02/UI/NghiepVuKhac/Kho/TonKho/`
- `N = DG_TonKhoBTP_v02/Database/Kho/NhapKho/`

| File/nhóm file | Trách nhiệm |
|---|---|
| `database/Migration_B4_20261208.sql`, `database/KIEM_TRA_SCHEMA_B4.sql` (copy nguyên từ handoff) | Migration và kiểm tra 0/8, partial, 8/8 |
| `tests/ExecutionEdit.TestSupport.ps1`, `tests/fixtures/execution-edit/` | Fixture test; áp đúng migration, không sửa tích hợp cũ |
| `SM/BCTonKho_Model.cs`, `S/BC_TonKho_DB.cs` | Chỉ tiêu tồn, join, nhóm, bộ lọc và chi tiết |
| `SU/UC_BCTonKho.cs`, `SU/Frm_ChiTietTonKho.cs`, `P/Helper/Reuseable/ExcelExporter.cs` | Grid, chi tiết, Excel đường đang hoạt động; chỉ sửa exporter nếu cần |
| `M/ExecutionEdit_Model.cs`, `X/ExecutionEdit_DB.cs`, `X/ExecutionEdit_DB.Preview.cs`, `X/ExecutionEditAudit.cs`, `X/ExecutionUndoPlanner.cs`, `X/ExecutionEdit_DB.Save.cs`, `X/ExecutionEdit_DB.Undo.cs`, `X/ExecutionEdit_DB.CutLength.cs` | Đọc B4, bảo vệ lịch sử và ledger B3, kiểm tra chuỗi và lưu |
| `X/ExecutionEdit_DB.Export.cs` (mới, partial), `P/DG_TonKhoBTP_v02.csproj` | Giao dịch B4 và đăng ký Compile Include |
| `U/Frm_ChiTietThucHienKeHoach.cs`, `.Designer.cs`, `.Execution.cs`, `.CutLength.cs`, `U/ExecutionEditDraft.cs` | Thiết kế mới nhất, trạng thái, giao dịch và giữ nháp |
| `M/LapKeHoachCatDay_Model.cs`, `X/LapKeHoachCatDay_DB.cs`, `U/UC_LapKeHoachCatDay.cs` | Tiến độ, hoàn thành, refresh, thao tác in |
| `P/Printer/Qr/`, `P/Printer/TemXuatHang/`, `N/TonDau_DB.cs` | Tái sử dụng QR/mẫu in/nguồn hợp lệ; không đổi dữ liệu nguồn khi in |
| `N/NhapKho_DB.cs`, `N/TonDau_DB.cs`, `P/UI/NghiepVuKhac/Kho/NhapKho/Frm_NhapKhoTP_TheoNgay.cs` | Rà bảo vệ B1, chỉ sửa nơi thiếu kiểm tra có test chứng minh |
| `docs/verification/b1-b5/`, `docs/superpowers/plans/2026-12-11-b1-b5-android-todo.md` | Bằng chứng thực chạy và bàn giao Android |

## Cách chạy và quy ước kiểm thử

Thực hiện trên Windows với Visual Studio/MSBuild có .NET Framework 4.8 targeting pack, NuGet restore, PowerShell 64 bit STA, PHP và SQLite extension tương thích fixture. Build ở gốc repo:

```powershell
msbuild .\DG_TonKhoBTP_v02.sln /t:Restore,Build /p:Configuration=Debug /p:Platform=x64
```

Nếu restore kiểu packages.config cần `nuget restore DG_TonKhoBTP_v02.sln` theo cấu hình dự án. Kiểm tra file thực tế `DG_TonKhoBTP_v02/bin/Debug/DG_TonKhoBTP_v02.exe` (script cũ mặc định đây là path); nếu x64 xuất thư mục khác, cấu hình runner/path tập trung theo assembly thực tế, không lấy assembly cũ. `tests/UC_BCTonKho.Acceptance.ps1` hiện hardcode đường csc Visual Studio 18; dùng compiler MSBuild của máy, ghi nhận điều chỉnh harness nếu cần. Không chạy app khi chuỗi kết nối còn trỏ DB thật.

Mỗi test script chạy process riêng:

```powershell
powershell.exe -NoProfile -STA -File .\tests\<ten-script>.ps1
```

Tên script được nêu ở mỗi task. Expected red: assertion mới thất bại do hành vi cũ/thiếu API, không phải do môi trường thiếu. Expected green: exit 0, tất cả assertion của script đạt; SKIP/BLOCKED không tính là PASS. Script mới dùng `Assert-EE` và `New-ExecutionEditFixture` khi phù hợp; script báo cáo dùng harness `UC_BCTonKho.Acceptance.cs` hoặc SQLite test fixture. Không cần tạo framework test mới. Các assertion dưới dạng mã giả hoặc PowerShell là hợp đồng cần hiện thực khi thực thi, không phải test đã viết/chạy. T01 phải xác minh dependency PHP của fixture và cách seed dữ liệu bằng mã hiện hành, không trộn nguồn Android cũ vào production. Báo cáo kết quả theo từng mã test, giữ stdout/stderr, hash assembly, DB và phiên bản nguồn.

---

## WP01 — Chuẩn bị nền tảng

### Task T01: Baseline và database kiểm thử

**Files:** đọc hai ZIP, hai Form mới, spec; tạo `docs/verification/b1-b5/baseline.md` khi thực hiện; `tests/B1B5.Database.Tests.ps1` (mới, dùng bản sao được chỉ định). Không thay product code.

**Interfaces:** đầu vào DB gốc read-only; đầu ra bản sao `real-copy.db`, fixture kiểm soát riêng, danh sách schema/index/trigger và hash. Các task sau chỉ dùng bản sao đã xác minh hoặc fixture.

- [ ] **Step 1: Chuẩn bị workspace.** Khi thực thi, tạo worktree/nhánh riêng bằng skill phù hợp nếu repo Git thật có sẵn. Với ZIP thì nhập vào workspace được phép, ghi rõ commit gốc không biết; không giả commit. So SHA-256 ZIP với handoff, hash DB và hai file mới. Đặt spec + plan vào repo. Đối chiếu hai Form và áp đúng thay đổi Designer 2 trạng thái mới (sau baseline, trong T06), không mất partial `.Execution.cs/.CutLength.cs`.
- [ ] **Step 2: Test dữ liệu nền.** `Assert-EE (hash_before -eq hash_after) 'source unchanged'`; `integrity_check` phải chỉ trả `ok`; `foreign_key_check` rỗng; ghi số dòng và số mét lịch sử; thống kê 0/8 cột. Chạy trên bản sao trước sửa; snapshot hiện tại có lỗi index TTThanhPham và 0/8 nên ghi FAIL của điều kiện nghiệm thu, không quy lỗi cho code mới.
- [ ] **Step 3: Chuẩn bị bản sao và chẩn đoán.** Mở nguồn bằng read-only; tạo backup SQLite nhất quán, không copy khi nguồn đang ghi WAL. Kiểm tra row/index bị báo thiếu, uniqueness và collations; chỉ REINDEX trên bản sao nếu chẩn đoán chứng minh phù hợp. Nếu không khôi phục được nguyên vẹn, đánh dấu bản sao thực tế BLOCKED và dùng fixture kiểm soát cho test định lượng; không xóa hàng để qua kiểm tra. Không tự chạy reset. Lập danh sách FK và đề xuất phạm vi reset từ B1 theo thiết kế tồn đầu 03/12, nhưng dùng fixture mới làm mặc định; việc reset dữ liệu thật hoặc bản copy chứa dữ liệu ngoài phạm vi cần duyệt danh sách bảng riêng.
- [ ] **Step 4: Build và baseline test.** Chạy lệnh build chung; `ExecutionEdit.Read.Tests.ps1`, `ExecutionEdit.Corrections.Tests.ps1`, `ExecutionEdit.CutLength.Tests.ps1`, `ExecutionEdit.Undo.Tests.ps1`, `ExecutionEdit.UI.Tests.ps1`, `LapKeHoachCatDay.ChiTiet.Tests.ps1`, `UC_BCTonKho.Acceptance.ps1`, `TaoTonDau.Tests.ps1`, `DB_Base.Config.Tests.ps1`. Ghi các lỗi cũ/fixture không hợp lệ. Không dùng `UC_BCTonKho.Report.ps1` làm nguồn kết quả mới: script tổng hợp hiện có hardcode số ca và một số kết quả lịch sử.
- [ ] **Step 5: Gate/commit.** Chỉ chuyển T02 khi build và fixture chạy được, hash gốc không đổi, có baseline PASS/FAIL/BLOCKED thực. Commit tài liệu/harness riêng; không commit DB hoặc secrets. `git add tests/B1B5.Database.Tests.ps1 docs/verification/b1-b5/baseline.md; git commit -m "test: establish B1-B5 baseline"` nếu có Git được phép.

### Task T02: Migration B4 và tương thích dữ liệu B3

**Files:** copy `database/Migration_B4_20261208.sql`, `database/KIEM_TRA_SCHEMA_B4.sql`; sửa `tests/ExecutionEdit.TestSupport.ps1`, fixture/harness liên quan; rà `X/ExecutionEdit_DB.Preview.cs`, `X/ExecutionEditAudit.cs`, `X/ExecutionUndoPlanner.cs`, `X/ExecutionEdit_DB.CutLength.cs`; test `tests/B1B5.Schema.Tests.ps1` (mới).

**Interfaces:** schema B4 chuẩn trên hai bảng; helper test `Apply-B4Migration([string]$path)` chạy preflight rồi migration đúng một lần. Khi DB thiếu/partial, báo lỗi rõ và từ chối thao tác phụ thuộc B4 (không giả cờ 0). API Edit B3 không thay chữ ký. Tách metadata B4 khỏi phép so sánh ledger B3, vẫn đọc cờ riêng để bảo vệ ở T05.

- [ ] **Step 1: Viết test đỏ.** T02-A1: 0/8 → 8/8, mọi lịch sử cũ flag=0, ba metadata NULL; số dòng/chiều dài không đổi. T02-A2: 1–7/8 → từ chối không thay schema; 8/8 đúng → không áp lại; 8/8 sai CHECK/metadata → từ chối; cập nhật cờ=2, cờ=1 không actor, cờ=0 có actor phải bị SQLite từ chối. T02-A3: seed lịch sử B3 với ledger JSON cũ không có B4, áp migration; `Preview`/`Save` thao tác hợp lệ trên lịch sử chưa xuất vẫn đúng, kể cả sau một chu kỳ xuất/hủy xóa metadata; không ghi lại JSON gốc. T02-A4: lỗi DDL giữa migration → rollback, không còn trạng thái partial do lần chạy lỗi.
- [ ] **Step 2: Chạy đỏ.** `powershell.exe -NoProfile -STA -File .\tests\B1B5.Schema.Tests.ps1`; phân biệt lỗi môi trường với thiếu tương thích/schema.
- [ ] **Step 3: Áp migration và sửa tương thích tối thiểu.** Chép nguyên SQL từ handoff; giữ `BEGIN IMMEDIATE/COMMIT` trong SQL, không bọc transaction lồng. Preflight bằng `PRAGMA table_info` và kiểm tra SQL/constraints; dùng kết nối kiểm thử riêng. Chuẩn hóa phép đối chiếu B3 (đặc biệt `UndoContext` đọc `l.*`, `OperationAfterEquals`/`SameExcept`, `ExecutionUndoPlanner`) chỉ bỏ bốn trường B4 khỏi ảnh so sánh B3; không bỏ các trường khác hoặc tự thay ledger cũ. Đảm bảo metadata B4 vẫn có thể đọc riêng trong context khi T05 cần. Cập nhật các fixture/harness tự tạo bảng lịch sử để có schema B4; test schema trước migration vẫn tạo trạng thái 0/8. Không thay trigger hiện có.
- [ ] **Step 4: Chạy xanh.** Build; chạy B1B5.Schema, ExecutionEdit.Schema, ExecutionEdit.MigrationTransaction, Read, Corrections, Undo, CutLength, Integrity. Kiểm tra số dòng, hash DB gốc và schema; xác minh metadata không gây lỗi so sánh lịch sử B3 chưa xuất. Lưu log.
- [ ] **Step 5: Commit.** Stage đúng SQL, fixture và file C# thật sự thay đổi; `git commit -m "feat: prepare B4 schema and preserve B3 ledger compatibility"`.

## WP02 — B5

### Task T03: Nguồn tính và model 5 chỉ tiêu

**Files:** `SM/BCTonKho_Model.cs`, `S/BC_TonKho_DB.cs`, `tests/UC_BCTonKho.Acceptance.cs`, `tests/UC_BCTonKho.Acceptance.seed.sql`; tạo `tests/B1B5.Stock.Tests.ps1` dùng fixture/harness hiện có, không tạo framework test mới.

**Interfaces:** giữ `TimGoiYAsync(string,bool,CancellationToken)`, `LayChiTietTonAsync`, `LayTonKhoExcelMoi(bool kemChiTiet=false)`, `LayChiTietDongTimKiem(BCTonKho_DongTon)` cho caller/test cũ. Nếu cần tham số lọc toàn bộ, dùng helper tên riêng `LayTonKhoExcelTheoLoc(bool kemChiTiet, bool gomHetTon)` và wrapper tương thích; không tạo overload khiến reflection `GetMethod(name)` cũ ambiguous. Model đề xuất `ChieuDaiLuuKho: decimal` và `ChieuDaiTongTon: decimal` trên `BCTonKho_ExcelDong`; `ChieuDaiTonThucTe` tiếp tục là tồn nguồn (không đổi nghĩa), `ChieuDaiTonKhaDung = ChieuDaiTonThucTe - ChieuDaiTonDatTruoc`; `BCTonKho_DongTon.ChieuDaiLuuKho: decimal` chuyển qua `TaoDongBaoCao()`. Cờ/trạng thái/metadata và loại lịch sử trong chi tiết không dùng ID đơn độc.

- [ ] **Step 1: Test đỏ.** T03-A1: nhập 2×500, lấy nguyên 1, cắt 200 từ cuộn kia: `Assert(source=300, waiting=700, total=1000)`; xuất TAKE → total=500; xuất CUT → total=300; hủy CUT → total=500; nguồn/đặt trước không đổi bởi B4. T03-A2: hai lần cắt trên cùng cuộn chuyển lẻ, nhiều lịch sử và nhiều đặt trước → đếm chuyển đúng 1; không nhân lưu kho; HET còn 200 → vẫn hiện; HET không lưu → lọc theo checkbox. T03-A3: nhập 1000, cắt 300, xuất 100, đặt 200 → `(700,200,900,200,500)`; cùng giá trị ở báo cáo toàn bộ, tìm theo đúng SP/LOT/cuộn. T03-A4: ID CUT/TAKE trùng → vẫn tính đúng hai đối tượng; legacy TAKE qty>1 tính tổng số mét đúng nếu lineage hợp lệ, không giả tách thành kiện. T03-A5: sai liên kết hoặc đặt trước không nguồn → cảnh báo, không che giá trị âm hoặc mất hàng âm thầm. Test độc lập SQL theo từng khóa để đối chiếu, không dùng chính công thức code làm oracle.
- [ ] **Step 2: Chạy đỏ.** `tests/B1B5.Stock.Tests.ps1` (gọi harness acceptance nếu ca được thực hiện tại đó), phải thất bại vì thiếu lưu kho/tổng hoặc số liệu cũ.
- [ ] **Step 3: Thực hiện model.** Thêm hai chỉ tiêu trên, map giá trị qua `TaoDongBaoCao`; giữ decimal/metre và số cuộn nguồn hiện hành. Tồn nguồn lẻ tính abs(mốc); không dùng cờ B4 vào tồn nguồn, không đổi FIFO hay ý nghĩa đặt trước.
- [ ] **Step 4: Thực hiện truy vấn.** Trong `ReadProduct`, `ApplyReservations`, `ReadSelected`, `FilterRows`, `LayTonKhoExcelMoi`, `TimGoiYAsync` và chi tiết, dùng tập nguồn hợp lệ và aggregate lưu kho độc lập trước khi join; chẵn theo TTCuonDay, lẻ theo TonCuonLe. Đếm cuộn chuyển lẻ theo ID vật lý, không COUNT(*) lịch sử. Gộp chẵn SP+quy cách cho báo cáo toàn bộ, lẻ đúng ID; tìm theo LOT giữ phạm vi. Bổ sung TAKE vào chi tiết cùng CUT, thông tin trạng thái/actor/time theo TK02. Giữ nguồn HET còn lưu, giữ bất thường. Nếu schema B4 thiếu, trả lỗi rõ. Mỗi lần đọc dùng snapshot SQLite thống nhất; không cộng trùng.
- [ ] **Step 5: Chạy xanh.** Build; chạy `B1B5.Stock.Tests.ps1`, `UC_BCTonKho.Acceptance.ps1`, `UC_BCTonKho.RowDetails.Tests.ps1`, `UC_BCTonKho.Static.ps1`. Các fixture cũ tạo bảng thiếu B4 phải áp migration tương thích hoặc cập nhật schema fixture, không bỏ kiểm thử nguồn hiện hành. So sánh SQL độc lập.
- [ ] **Step 6: Commit.** Stage model, DB và từng file test thuộc task (không stage cả thư mục tests); `git commit -m "feat: calculate source staged and total stock"`.

### Task T04: Hiển thị B5 và Excel

**Files:** `SU/UC_BCTonKho.cs`, `SU/Frm_ChiTietTonKho.cs`; chỉ sửa `P/Helper/Reuseable/ExcelExporter.cs` nếu API đang dùng cần bổ sung cột; `tests/UC_BCTonKho.Acceptance.cs`, `tests/UC_BCTonKho.RowDetails.Tests.ps1`, tạo `tests/B1B5.StockUi.Tests.ps1` dùng harness hiện có.

**Interfaces:** dùng model/truy vấn T03. Giữ `btnXemTonKho_Click → TonKho_Excel → LayTonKhoExcelMoi` hoặc helper lọc mới → `ExcelExporter.ExportToPath`. Tìm kiếm qua `RenderTonKhoGrid`. Không sửa `_TP` date controls hoặc đường báo cáo Word đã dừng.

- [ ] **Step 1: Test đỏ.** T04-A1: grid và Excel có cột Tồn nguồn/Lưu kho/Tổng tồn/Đặt trước/Khả dụng, numeric metre; ví dụ hàng DG002 `(0,200,200,0,0)` hiện khi không tích gồm hết tồn. T04-A2: số liệu tổng cho bốn dòng đặc tả: `(1800,900,2700,800,1000)`; grid và Excel cùng phạm vi. T04-A3: mở Xem ở hàng gộp nhiều LOT, có chi tiết TAKE và CUT, trạng thái/actor/time; nếu DB đổi giữa hai lần truy vấn không ghép tổng cũ với chi tiết mới. T04-A4: đổi `dtBatDau_TP/dt_KetThuc_TP` không ảnh hưởng truy vấn; không làm hỏng báo cáo sản xuất. T04-A5: bỏ chọn bao gồm hết tồn → ẩn dòng 0/0, giữ dòng cảnh báo.
- [ ] **Step 2: Chạy đỏ.** `tests/B1B5.StockUi.Tests.ps1` (gọi acceptance/rowdetails nếu ca được thực hiện tại đó).
- [ ] **Step 3: Cập nhật hiển thị.** Dùng đúng bộ cột đã duyệt trong TK02; không đổi số cuộn nguồn thành số kiện lưu. Nối `cbxKieuTon` vào đường toàn bộ/tìm/Excel. Excel dùng chính dữ liệu đã đọc cho bảng nếu cùng lần báo cáo; không gọi nhánh legacy. Chi tiết giữ LOT/đặt trước/mốc hiện có, bổ sung metadata xuất. Không thêm form.
- [ ] **Step 4: Chạy xanh.** Build, chạy B1B5.StockUi, Acceptance, RowDetails, Static. Kiểm tra file Excel thực, giá trị số (không ghi số dạng chuỗi sai đơn vị), tổng, nút Xem và điều kiện lọc. `UC_BCTonKho.RealSnapshot.ps1` chỉ chạy trên snapshot copy đã chỉ định, lưu evidence mới; không dùng hardcode báo cáo cũ. Nếu Windows GUI/Excel không có thì ghi BLOCKED.
- [ ] **Step 5: Commit.** Stage UI/harness thay đổi; `git commit -m "feat: synchronize B5 grid details and Excel"`.

## WP03 — Edit B3/B4

### Task T05a: Bảo vệ B3 và chấp nhận chiều dài lệch kế hoạch

**Files:** `M/ExecutionEdit_Model.cs`, `X/ExecutionEdit_DB.cs`, `X/ExecutionEdit_DB.Save.cs`, `.Preview.cs`, `.CutLength.cs`, `.Undo.cs`, `X/ExecutionUndoPlanner.cs`; `U/Frm_ChiTietThucHienKeHoach.Execution.cs`, `.CutLength.cs`; test `tests/B1B5.B3Protection.Tests.ps1` mới; mở rộng `ExecutionEdit.CutLength.Tests.ps1` và Undo/Corrections.

**Interfaces:** thêm `ExecutionDetailRow.ExportFlag: int?` (null chưa B3; 0/1 khi lịch sử hợp lệ), `ExportedBy: string`, `ExportedAt: string`, `ExportNote: string`. Giữ `ExecutionEdit_DB.Load(ExecutionDetailQuery)`, `Preview(ExecutionEditRequest)`, `Save(ExecutionEditRequest)`; guard đề xuất private `ValidateExportProtection(SQLiteConnection conn, SQLiteTransaction tx, ExecutionEditRequest request, ExecutionDetailSnapshot snapshot, ExecutionUndoPlan undoPlan, CutLengthPlan cutPlan) : void` gọi ở preview và Save trước Audit/ghi. Dùng đúng kind CUT/TAKE + HistoryId; các thay đổi source/marker được kiểm tra theo tập tác động thực của planner.

- [ ] **Step 1: Test đỏ.** T05-A1: với đoạn đã xuất, sửa người/mốc/chiều dài hoặc Undo → `Preview.Valid=false`, `Save.Success=false`, tất cả bảng nghiệp vụ/audit không đổi. T05-A2: A=200, B=100 trên nguồn 500, B đã xuất khác kế hoạch; sửa A→180 làm đổi mốc B → chặn cả batch, thông báo mã kế hoạch/dòng B. T05-A3: CUT id=7, TAKE id=7, chỉ TAKE đã xuất; sửa CUT độc lập được, Undo TAKE chặn. T05-A4: chỉ sửa phần thực sự độc lập không đổi dữ liệu kiện đã xuất khác → cho phép. T05-A5: kế hoạch 200, sửa thực tế 180 (nguồn hợp lệ, đặt trước đủ) → cảnh báo Yes/No; No không ghi; Yes nguồn320/lưu180/tổng500, kế hoạch vẫn 200. T05-A6: tồn 300, đặt280, dự kiến còn250 → thiếu30, chặn; negative/zero mốc/chiều dài sai, overflow và quan hệ sai → chặn. T05-A7: Undo chưa xuất hợp lệ → nguồn và đặt trước phục hồi theo planner, cuộn chuyển lẻ cuối trả chẵn không đếm trùng. T05-A8: sửa người/marker nguồn khi ảnh hưởng kiện đã xuất, kể cả đường ghi DB không qua UI → chặn. Bản ghi lịch sử/QR không được tạo bằng Edit.
- [ ] **Step 2: Chạy đỏ.** `tests/B1B5.B3Protection.Tests.ps1`, `ExecutionEdit.CutLength.Tests.ps1` ca mới; xác nhận lỗi đúng do guard/điều kiện chiều dài cũ.
- [ ] **Step 3: Bổ sung đọc cờ và bảo vệ.** `Load`/context đọc cờ từ bảng theo loại, không suy ra từ B3 Done. `ValidateExportProtection` kiểm tra edits trực tiếp và tác động thật của undoPlan/cutPlan/reel correction, kể cả khác plan. Đối chiếu từng trường B3 hiện hành và dữ liệu dự kiến, không khóa toàn cuộn nếu không tác động. `Save` dùng transaction ghi hiện hành, guard trước `CaptureAffectedEntities`/audit/Apply. Giữ version FACTORY và ValidateActor; không thêm quyền. Không thay ledger B3 ngoài cơ chế hiện có. Nếu context thiếu dữ liệu không được suy đoán để ghi.
- [ ] **Step 4: Bỏ ràng buộc chiều dài bằng kế hoạch tại tất cả đường liên quan.** Rà `InputError()`, `PlanCutLengths(..., checkPlan)` (không lạm dụng tham số để bỏ kiểm tra khác), các điều kiện gợi ý ở `.CutLength.cs`. Giữ planner replay chuỗi, validation kỹ thuật và `ValidateCutReservations`. Cảnh báo Yes/No khi nhấn lưu có chênh lệch, không hỏi khi render/preview. Giữ Reason code B3 (`MISTAKE`, `INFO`, `MARKERS`) để tương thích audit; đổi lời nhắc MISTAKE thành hoàn tác dữ liệu, không yêu cầu xác minh vật lý. Không bỏ yêu cầu lý do B3 hiện hành.
- [ ] **Step 5: Chạy xanh.** Build; B1B5.B3Protection và toàn bộ ExecutionEdit.{Read,Corrections,CutLength,Undo,UndoPlan,Preview,Integrity,DesignedForm,UI,Review}.Tests.ps1. Điều chỉnh assertion cũ chỉ nếu đặc tả thay đổi; giữ fixture/logic gốc. Tối thiểu kiểm tra cả Preview/Save, rollback và dữ liệu trước/sau.
- [ ] **Step 6: Commit.** Stage model/DB/UI/test đúng task; `git commit -m "feat: protect exported B3 records and allow length variance"`.

### Task T05b: Giao dịch chuyển B4 độc lập

**Files:** tạo `X/ExecutionEdit_DB.Export.cs`; `M/ExecutionEdit_Model.cs`, `P/DG_TonKhoBTP_v02.csproj`; `tests/B1B5.Export.Tests.ps1` (mới). Không sửa Designer ở task này.

**Interfaces đề xuất:** internal class `ExecutionExportRequest` có `Query: ExecutionDetailQuery`, `Kind: string`, `HistoryId: long`, `ExpectedFlag: int`, `ExpectedFactoryVersion: long`, `TargetFlag: int`, `ExpectedRow: ExecutionDetailRow` (snapshot bất biến hoặc clone đã xác nhận). `ExecutionEdit_DB.SetExportStatus(ExecutionExportRequest request) : ExecutionEditResult` dùng kiểu kết quả có sẵn (`Success`, `Conflict`, `ErrorsByKey`, `NewSnapshot`, `ChangedPlanIds`, `ChangedReelIds`). Dùng `Load` cho lần đọc xác nhận; service không dùng bản nháp B3. ExpectedRow bao gồm dữ liệu thực tế/plan/nguồn/định danh cần so sánh; đọc lại trong transaction. Không thêm bảng hay event B4.

- [ ] **Step 1: Test đỏ.** T05b-A1: CUT hợp lệ flag0 → flag1 actor=`editor`, UTC dạng `yyyy-MM-ddTHH:mm:ssZ`, note NULL; chỉ 4 metadata/cờ và version đổi; nguồn, B3 ledger/audit, QR, kế hoạch không đổi. Lặp request cũ không ghi lại metadata/version; nếu đọc snapshot mới và target đã giống trạng thái → no-op. T05b-A2: 1→0 → ba metadata NULL, nguồn/đặt trước không đổi; xuất lại bằng user khác → actor mới. T05b-A3: TAKE hợp lệ một kiện, đúng B3QrSuDung; CUT/TAKE ID trùng không cập nhật nhầm; qty legacy>1/mất QR/lineage sai/không B3/HUY/user hết quyền/maintenance → từ chối. T05b-A4: thay đổi chiều dài/plan/cờ/phiên bản sau xác nhận → conflict, không ghi; SQL constraint lỗi giữa transaction → rollback. T05b-A5: hai kết nối tranh chấp B3/B4 → chỉ giao dịch hợp lệ với snapshot hiện hành được ghi; không ghi đè. T05b-A6: thực tế 180, kế hoạch200 → không bị guard chiều dài bằng kế hoạch từ chối; việc Yes/No thuộc UI T06.
- [ ] **Step 2: Chạy đỏ.** `tests/B1B5.Export.Tests.ps1` (thiếu API/hành vi).
- [ ] **Step 3: Hiện thực API.** Dùng `DB_Base.OpenConnection`, `BeginTransaction(false)`, `ValidateActor`, kiểm tra editing enabled/ACTIVE và khóa B3 hợp lệ trong phạm vi; đọc lại dữ liệu/phiên bản. Không giữ transaction khi hỏi Yes/No. Whitelist hai tên bảng theo Kind, tham số hóa ID/cờ/metadata; WHERE id+cờ cũ, đúng 1 row; không SQL động từ input ngoài whitelist. Ghi `UserContext.UserName`, UTC invariant, note NULL; hủy cả ba NULL. Giữ trigger hiện hành. Đọc snapshot kết quả trong giao dịch nếu được, phân biệt lỗi refresh sau commit với lỗi ghi; không retry mù khi không biết đã commit. Không phát event B3/nhật ký mới. Đăng ký file partial trong .csproj.
- [ ] **Step 4: Chạy xanh.** Build; B1B5.Export, B1B5.B3Protection, B1B5.Schema và B1B5.Stock để đối chiếu tồn. Kiểm tra đúng số dòng/update và không tạo audit B4.
- [ ] **Step 5: Commit.** `git commit -m "feat: toggle current export state transactionally"` sau stage file cụ thể của task.

### Task T06: Form Edit, Q22 và bảo toàn bản nháp

**Files:** `U/Frm_ChiTietThucHienKeHoach.cs`, `.Designer.cs`, `.Execution.cs`, `.CutLength.cs`, `U/ExecutionEditDraft.cs` (chỉ sửa nơi cần bảo toàn bản nháp), `tests/B1B5.ExportUi.Tests.ps1` (mới), `ExecutionEdit.UI.Tests.ps1`, `ExecutionEdit.ParentDraft.Tests.ps1`.

**Interfaces:** dùng T05a `ExportFlag` và T05b `SetExportStatus`. Handler đề xuất `private async void ExportStatusCommitted(object sender, EventArgs e)` gắn vào `SelectionChangeCommitted`. Giữ `BindSelected`, `BindAll`, `SaveAsync`, `ReloadPreservingDraft`, `HasChanges`, `_saving`; thêm một cờ busy nếu `_saving` không thể dùng chung an toàn. Callback cha dùng cơ chế đã có (`ChangedPlanIds`, `ChangedReelIds` hoặc thông báo reload hiện hành, T07 hoàn thiện). Không biến cập nhật B4 thành một `ExecutionRowEdit`.

- [ ] **Step 1: Test đỏ.** T06-A1: load/change row/render không ghi DB; Designer order Đã xuất trước Chưa xuất, map theo giá trị; chưa B3/HUY/không quyền → khóa; đã B3 cả hai trạng thái mở nếu có quyền. T06-A2: chọn No → trạng thái cũ, không ghi; chọn Yes → gọi T05b đúng loại, actor hiện hành, không cần nút Lưu, không bắt lý do B4. T06-A3: nếu kế hoạch200/thực tế180, popup ghi rõ số và chênh lệch; Yes thành công, No không ghi. T06-A4: DB200, nháp180, B4 xuất → DB vẫn200 và exported; nháp180/lý do/selection giữ nguyên; Save B3 chặn; hủy B4, nháp còn, Save B3 nếu hợp lệ thành180. T06-A5: nháp A, xuất B độc lập → A lưu được sau reload/preview; nếu A ảnh hưởng B đã xuất → chặn. Cùng lúc tiến trình khác sửa mốc/actor/QR/plan trước hoặc sau B4 → conflict thật, không chỉ đổi version; giữ nháp và không ghi đè. T06-A6: khi SaveAsync đang chạy thì không gọi B4, B4 busy không Save; commit B4 xong nhưng refresh lỗi → thông báo đã ghi và cần tải lại, không gửi lại; không mất nháp. T06-A7: nháp Undo, sửa người, marker, cut-length và raw text chưa parse ở nhiều dòng được giữ khi B4 đổi; nếu khóa dòng biến mất, báo rõ, không áp nhầm sang dòng khác. Đóng form theo quy tắc cũ.
- [ ] **Step 2: Chạy đỏ.** B1B5.ExportUi, ExecutionEdit.UI và ParentDraft. Dùng cách mở Form/DoEvents/automation MessageBox đã có; không coi mô phỏng là test UI thật.
- [ ] **Step 3: Áp Designer mới.** So hash/diff với file người dùng gửi; không thay logic partial bằng file stub. `cbxTrangThaiXuatKho` hai giá trị; gắn event ở constructor của partial nghiệp vụ, không chọn theo SelectedIndex. Dòng chưa thực hiện hiển thị trống, đã xuất khóa sửa B3 nhưng mở B4; chưa xuất cho phép sửa/Undo theo logic hiện hành. Không thêm control.
- [ ] **Step 4: Kết nối handler.** Đọc khóa từ row đã lưu (không dựa vào nháp Undo), tải dữ liệu DB cho xác nhận, thông báo Yes/No gồm chiều dài đã lưu, trạng thái đích và cảnh báo chênh lệch khi xuất. Nếu có nháp B3 vẫn cho B4; không tự lưu hoặc xóa. Gọi API một lần sau Yes; No/lỗi khôi phục selection bằng binding guard; tạm khóa hai đường ghi trong lúc giao dịch thật. `rtbLyDoSua` giữ cho B3; không ghi B4 note.
- [ ] **Step 5: Giữ bản nháp khi refresh.** Tận dụng `ReloadPreservingDraft` nhưng bổ sung giữ dữ liệu nhập (kể cả lý do, _markerInputs, cut inputs/observations, Undo và edit performer, row key). So snapshot xác nhận trước B4 với snapshot sau giao dịch: chỉ cho cập nhật baseline/version tự động khi chứng minh không thay đổi nội dung B3 liên quan ngoài B4 vừa ghi. Nếu khác nghiệp vụ B3/plan/source hoặc dữ liệu mất, báo conflict và giữ bản nháp để đối chiếu. Không gán version mới đơn thuần. Rerun preview và guard khi Save. Tận dụng `ExecutionEditDraft.BuildRequest`, không thêm hệ thống nháp. Chỉ khóa chỉnh B3 đã xuất, không xóa giá trị draft; refresh cha sau commit theo T07. Không thay đổi quy tắc close/save gốc ngoài điều kiện bắt buộc.
- [ ] **Step 6: Chạy xanh.** Build và chạy B1B5.ExportUi, B1B5.Export, B1B5.B3Protection, ExecutionEdit.UI/DesignedForm/ParentDraft/CrossApp/Review. Test B5 sau đổi cờ. Đối chiếu cả trạng thái Form và dữ liệu SQL; kiểm tra B4 khi B3 chưa lưu không bị chặn. Chạy kiểm thử UI Windows STA thực.
- [ ] **Step 7: Commit.** `git commit -m "feat: wire two-way export edit and preserve B3 drafts"` sau stage đúng file.

## WP04 — Tiến độ B2

### Task T07: Tiến độ thực hiện/xuất và hoàn thành kế hoạch

**Files:** `M/LapKeHoachCatDay_Model.cs`, `X/LapKeHoachCatDay_DB.cs`, `U/UC_LapKeHoachCatDay.cs`, `U/Frm_ChiTietThucHienKeHoach.Execution.cs` nếu cần nối callback; `tests/LapKeHoachCatDay.ChiTiet.Tests.ps1`, `tests/ExecutionEdit.ParentDraft.Tests.ps1`, `tests/B1B5.PlanProgress.Tests.ps1` mới.

**Interfaces đề xuất:** thêm trên `LapKeHoachCatDay_GridRow` các thuộc tính hiển thị `SoKienKeHoach: int`, `SoKienDaThucHien: int`, `SoKienDaXuat: int`, `SoKienChoXuat => SoKienDaThucHien - SoKienDaXuat`, `HoanThanhXuat: bool` (tính từ liên kết hợp lệ, không chỉ so tổng); `TrangThaiXuat` hiển thị. Giữ `TrangThai`, `DaThucHien`, `HoanThanh` hiện có nếu đang dùng cho logic khóa/đặt trước B3; không đổi nghĩa một property phục vụ writer B2 chỉ để hiển thị hoàn thành B4. Dữ liệu qua `TimKiem`, `LayKeHoachTheoMaVoiPhienBan`, `LayChiTietThucHien` và các helper chung hiện có. Dùng khóa plan/item/spec/reel và kind+ID; không đếm hai lần nguồn chẵn đã chuyển thành lẻ.

- [ ] **Step 1: Test đỏ.** T07-A1: yêu cầu 5, thực hiện5, xuất3 → X=5,Y=3,chờ2,chưa hoàn thành; xuất hết 5 có chiều dài thực tế 80/120/95/105/90 so với 100 mỗi đoạn → hoàn thành 5/5, chỉ cảnh báo. T07-A2: hủy xuất một đoạn → Y=4, chưa hoàn thành; hoàn tác B3 chưa xuất → X giảm, đặt trước tăng đúng quy tắc; sửa chiều dài không đổi N/X/Y. T07-A3: kế hoạch 2A+3B, tổng 5 nhưng phân bố 1A+4B → không hoàn thành; CUT/TAKE id trùng, dữ liệu thừa/trùng/sai liên kết không tính đủ giả; nhóm chuyển lẻ không tính như kiện nguyên. T07-A4: kế hoạch HUY chỉ xem, không đánh giá hoàn thành hoạt động. T07-A5: B4 commit từ form con, lưới cha cập nhật tiến độ đúng, giữ các thay đổi B2 chưa lưu và bảo vệ phiên bản như trước; không tự xóa kế hoạch. Kế hoạch/nguồn chưa lưu không được biến thành dữ liệu đã thực hiện.
- [ ] **Step 2: Chạy đỏ.** B1B5.PlanProgress, LapKeHoachCatDay.ChiTiet, ExecutionEdit.ParentDraft.
- [ ] **Step 3: Cập nhật model và query.** Tính N/X/Y theo nhóm chi tiết và quy cách, kiểm tra đúng SP/lineage/quantity, không so chiều dài thực tế bằng kế hoạch trong điều kiện hoàn thành. Giữ `KeHoach.TrangThai` ACTIVE/HUY, không thêm trạng thái DB. Không đổi điều kiện B2 khóa phần đã thực hiện, không dùng `HoanThanhXuat` để cho phép xóa/sửa phần đã cắt. Nếu model có các dòng quy cách và lẻ cùng thuộc một sản phẩm, quy định phạm vi dòng rõ và cộng tổng không trùng.
- [ ] **Step 4: Cập nhật hiển thị và refresh.** grvKetQuaTimKiem hiển thị yêu cầu/đã thực hiện/đã xuất/chờ xuất/trạng thái như TK03, giữ layout và cột hiện có tối đa. grvDsChiTietCuon thể hiện trạng thái B4 (đã/chưa xuất, — nếu chưa B3). Sau B4 hoặc B3 commit, refresh cha theo cơ chế đang có, không ghi lại dữ liệu kế hoạch tự động. Tách cảnh báo chênh lệch chiều dài khỏi trạng thái hoàn thành.
- [ ] **Step 5: Chạy xanh.** Build; B1B5.PlanProgress, LapKeHoachCatDay.ChiTiet, LapKeHoachCatDay.NguoiCat, ExecutionEdit.ParentDraft, B1B5.ExportUi. Kiểm tra các ca thay đổi revision và bảo vệ bản nháp B2. Ghi nhận fixture cũ thiếu ExpectedExecutionRevision nếu còn; sửa setup theo hợp đồng hiện hành, không bỏ bảo vệ phiên bản.
- [ ] **Step 6: Commit.** `git commit -m "feat: derive plan completion from exported item counts"` sau stage đúng file.

## WP05 — In tem QR

### Task T08: In một/nhiều/tất cả tem từ dòng B2

**Files:** `U/UC_LapKeHoachCatDay.cs` (cột thao tác `In tem`, `GrvKetQuaTimKiem_CellContentClick`); `X/LapKeHoachCatDay_DB.cs`, `M/LapKeHoachCatDay_Model.cs` hoặc file partial nhỏ theo trách nhiệm hiện hành nếu cần; `P/Printer/Qr/PrintHelper.cs`, `P/Printer/TemXuatHang/{QrCodeService,LabelPrintService,LabelRenderer,TempXuatHang_Model}.cs`, `N/TonDau_DB.cs` (tái sử dụng `DocLotTonDau`, kiểm tra QR nguồn). File mới tối thiểu đề xuất `P/Printer/TemXuatHang/ExecutionExportQrCodec.cs`, thêm Compile Include. Test `tests/B1B5.PrintLabels.Tests.ps1` mới. Đọc tham chiếu Android `app/Services/B4/ExportQrCodec.php`, `app/Services/B3/ExportLabelDataService.php`, `app/Repositories/B4/ExportRepository.php` và test `tests/Unit/B4/ExportQrCodecTest.php`; không sửa repo Android.

**Interfaces đề xuất:** `ExecutionExportQrCodec.EncodeCut(long historyId, string productCode, int length, int start, int end, long reelId, string planCode) : string`, UTF-8 RFC3986 tương thích PHP; `LapKeHoachCatDay_DB.LayDanhSachTemTheoDong(LapKeHoachCatDay_GridRow row) : List<KeHoachTemIn>` (kiểu mới nhỏ trong model: `Kind`, `HistoryId` nullable, `SourceId`, `ReelId` nullable, `RawQr`, `ProductCode`, `Length`, `Start/End` nullable, `ExportFlag` nullable, `CanPrint`, `Reason`; dùng khóa thực tế theo loại, không dùng chỉ ID lịch sử). Snapshot lựa chọn dùng lại kiểu trên để đọc lại trước khi in. Nguồn chưa cấp phát theo dòng được tìm đúng SP/LOT/quy cách với QR nguồn đã xác định, không tự chọn số thứ tự cuộn. Không cần lưu đối tượng tem mới vào DB.

- [ ] **Step 1: Test đỏ.** T08-A1: QR đoạn `xuat;v1;le;187;TP.32400606;200;500;300;1129;DH001_01` đúng từng trường; dùng vector từ PHP và ký tự Unicode/dấu chấm phẩy/space/% để kiểm tra encode. Không encode cả chuỗi làm mất dấu phân cách. T08-A2: TAKE dùng chính `B3QrSuDung.RawQr` với liên kết đúng, CUT/TAKE cùng ID vẫn khác; nguồn chưa dùng có QR hợp lệ → cho in; nguồn gộp không định danh được → không tự tạo QR; qty legacy>1 không tách giả. T08-A3: sửa chiều dài/mốc → QR mới theo dữ liệu đã lưu; hủy/xuất B4 hoặc đổi người không đổi QR nếu nội dung không đổi; hoàn tác B3 → tem lịch sử không còn đủ điều kiện. T08-A4: chọn một/nhiều/tất cả, mỗi lựa chọn đúng danh sách; đã xuất cảnh báo/lý do; hủy in hoặc lỗi máy in không thay tồn/lịch sử/cờ/QR; hash các bảng nghiệp vụ không đổi. T08-A5: DB thay đổi sau khi chọn tem → yêu cầu chọn lại; không in dữ liệu stale; QR nguồn còn lại không được dùng làm QR xuất đoạn cắt.
- [ ] **Step 2: Chạy đỏ.** B1B5.PrintLabels; vector QR đối chiếu trực tiếp PHP từ ZIP hiện hành hoặc vector chuẩn trích từ test PHP, ghi rõ cách tạo expected. Không sử dụng QR ngẫu nhiên giả.
- [ ] **Step 3: Xây dữ liệu tem và codec.** Chỉ đọc dữ liệu có hiệu lực từ B1/B3/B4 và kế hoạch; khóa CUT/TAKE và nguồn riêng. Giữ đúng QR nguồn/TAKE, lấy mốc hiện hành `TonCuonLe` cho nguồn còn lại, dùng actual length của `LichSuCat` cho tem đoạn; không gắn cờ xuất vào QR. Nếu chưa có mẫu tem B2 riêng thì không phát minh định dạng. Sử dụng API QR/in hiện có, không phát sinh bản ghi nghiệp vụ. Đăng ký file mới trong csproj nếu tạo.
- [ ] **Step 4: Kết nối thao tác In tem.** Cột In tem ở grvKetQuaTimKiem. Kiểm tra UI chọn nhiều/xem trước và nhập lý do in lại hiện có. Nếu không có thành phần phù hợp, dừng riêng phần UI đó, trình thiết kế control/form cần thêm để người dùng duyệt; không tự tạo. In lại hàng đã xuất cần cảnh báo/lý do nhưng không lưu lý do vào B4, không tạo nhật ký. Xác minh danh sách chọn trên dữ liệu DB mới nhất ngay trước in; hủy không ghi gì.
- [ ] **Step 5: Kiểm thử dữ liệu/máy in.** Build, B1B5.PrintLabels, B1B5.Export, B1B5.Stock. Tạo mẫu xem trước A4 bằng `LabelPrintService` hiện hành nếu tương thích loại tem; không coi A4 là khổ tem thực tế được xác nhận. Nghiệm thu in trên thiết bị thật và scan bằng điện thoại ghi kết quả riêng. Không có máy in/khổ tem/mẫu được xác nhận → BLOCKED phần vật lý, không chặn các test codec/đọc dữ liệu. Quét tem cũ sai trên B4 sau TODO AD04 mới được ghi PASS tích hợp đầy đủ.
- [ ] **Step 6: Commit.** `git commit -m "feat: print current source and execution QR labels"` sau stage file thật sự thay đổi; không commit ảnh chứa dữ liệu công ty không cần thiết.

## WP06 — Bảo vệ toàn quy trình, kiểm thử và bàn giao

### Task T09: Kiểm tra bảo vệ B1/B2 trên các đường ghi hiện hành

**Files:** `N/NhapKho_DB.cs`, `N/TonDau_DB.cs`, `P/UI/NghiepVuKhac/Kho/NhapKho/Frm_NhapKhoTP_TheoNgay.cs`, `P/UI/NghiepVuKhac/Kho/NhapKho/Frm_TaoTonDau.cs`, `X/LapKeHoachCatDay_DB.cs`, `U/UC_LapKeHoachCatDay.cs`. Chỉ modify nơi chứng minh test thiếu; test mới `tests/B1B5.UpstreamProtection.Tests.ps1`; regression `tests/TaoTonDau.Tests.ps1`, `tests/LapKeHoachCatDay.ChiTiet.Tests.ps1`, `tests/Inventory.SaveFlow.Tests.ps1` nếu fixture đúng.

**Interfaces:** giữ `CoLichSuDownstream`, `KiemTraXoaDong`, `XoaDong`, `LuuKeHoachBatch`, `LuuDong` và cơ chế revision/đặt trước. Không thêm nghiệp vụ rollback hàng loạt, không tạo thêm role. Phần C# đã bảo vệ B3 đủ thì B4 kế thừa, không thêm kiểm tra dư chỉ vì có cờ xuất.

- [ ] **Step 1: Test bảo vệ.** T09-A1: B1 nguồn chưa phụ thuộc sửa/xóa theo quy tắc hiện có; chẵn 5 cuộn, đặt 3, sửa xuống 2 → chặn; xuống 3/4 nếu không có ràng buộc khác → cho phép. Lẻ đã link kế hoạch → giữ giới hạn hiện có. T09-A2: nguồn có B3/B4 sửa chiều dài, số lượng, mốc, xóa/cascade → chặn; ghi chú theo cơ chế cũ → cho phép. Thử cả nguồn nhập thường và tồn đầu. T09-A3: B2 5 đoạn, 2 đã xuất, 1 đã cắt, 2 chưa thực hiện; xóa dòng → chỉ xóa 2 chưa thực hiện và giải phóng đặt trước; không sửa/xóa 3 đã thực hiện. Sửa yêu cầu của đoạn chưa thực hiện nếu nguồn đủ. T09-A4: thao tác đồng thời với B3/B4/đổi revision → không ghi đè dữ liệu đã dùng, lỗi giữa giao dịch → rollback.
- [ ] **Step 2: Chạy test trước khi sửa.** B1B5.UpstreamProtection. Nếu tất cả PASS thì giữ nguyên product code; chỉ bổ sung regression coverage. Nếu FAIL, xác định đường ghi thiếu bảo vệ, không mở rộng phạm vi B1/B2.
- [ ] **Step 3: Sửa tối thiểu nếu cần.** Bảo vệ ở transaction DB, không chỉ khóa UI; giữ logic cho phép sửa phần độc lập. Không tự tạo thêm cờ/trigger. Nếu một vấn đề chỉ có thể giải quyết bằng SQL ngoài migration hoặc thay Android, ghi bằng chứng và xin duyệt riêng/TODO; không tự thực hiện ngoài phạm vi.
- [ ] **Step 4: Chạy lại.** Build; B1B5.UpstreamProtection, TaoTonDau, LapKeHoachCatDay.ChiTiet/NguoiCat, ExecutionEdit.ParentDraft/CrossApp; kiểm tra SQL trước/sau. Inventory.SaveFlow chỉ chạy với tiền điều kiện fixture được xác minh, không kết luận lỗi từ snapshot sai.
- [ ] **Step 5: Commit.** `git commit -m "test: preserve upstream stock and plan integrity"` (hoặc feat/fix nếu có thay đổi code thật); ghi danh sách file giữ nguyên và lý do.

### Task T10: Nghiệm thu C#, TODO Android/Laravel và bàn giao

**Files:** tạo `docs/verification/b1-b5/acceptance.md`, `docs/verification/b1-b5/test-results.tsv` và log thực tế; `docs/superpowers/plans/2026-12-11-b1-b5-android-todo.md`; `tests/B1B5.Integration.Tests.ps1` mới (orchestrate fixture, không chạy trên DB công ty). Không modify mã Android/Laravel.

**Interfaces:** dùng API hiện hành B1/B2/B3, API B4 T05b, B5 T03/T04, plan progress T07, print T08. Fixture kiểm soát có nguồn chẵn/lẻ, kế hoạch, lịch sử hợp lệ và QR thật theo contract; nếu dùng PHP test fixture để tạo B3 thì chỉ dùng trong môi trường test, ghi rõ phiên bản. Không gọi ledger cũ là Android hiện hành.

- [ ] **Step 1: Viết ca tích hợp.** T10-A1: 500 nhập, đặt200, cắt200, xuất/hủy/xuất lại: `(nguồn,lưu,tổng,đặt,khả dụng)` lần lượt `(500,0,500,0,500)`, `(500,0,500,200,300)`, `(300,200,500,0,300)`, `(300,0,300,0,300)`, `(300,200,500,0,300)`, `(300,0,300,0,300)`. Đối chiếu DB, B5, B2 và Excel từng bước. T10-A2: lệch chiều dài, Q22, chuỗi có đoạn đã xuất, thiếu đặt trước; Yes/No/rollback không ghi một phần. T10-A3: dữ liệu thật copy sau migration 175 lịch sử cắt/33.701m (nếu kiểm tra snapshot xác nhận lại đúng) default chưa xuất; so số liệu hiện hành, không coi đây là tồn kho đã đối soát. T10-A4: schema 0/8, partial, 8/8; DB gốc hash không đổi. Reset chỉ test trên phạm vi được duyệt; nếu chưa duyệt reset, dùng fixture mới và ghi TC36 BLOCKED. T10-A5: in/preview không thay dữ liệu, QR contract và tiến độ sau cập nhật. T10-A6: UI đóng/mở, nhiều kết nối, dữ liệu stale, mất phản hồi, schema thiếu và I/O lỗi; không báo success giả, không ghi đè. Hai đường ghi khác ứng dụng thực sự phải kiểm tra với repo Android hiện hành khi được phép, không coi test fixture mô phỏng là đã nghiệm thu Android.
- [ ] **Step 2: Chạy toàn bộ suite trên Windows.** Debug và Release x64; B1B5.* và hồi quy đã chọn, cả test DB và UI. Chạy `ExecutionEdit.RealDatabase.Tests.ps1 -ReadOnlyDatabasePath <đường-dẫn-bản-sao-đã-xác-minh> -OutputDirectory <thư-mục-evidence>` sau Release build; `UC_BCTonKho.RealSnapshot.ps1` dùng snapshot owned đã cấu hình. Chạy test UI/in thật khi có thiết bị. Ghi exit code và log theo lần chạy. Không dùng số PASS hoặc verdict hardcode từ handoff.
- [ ] **Step 3: Lập TODO Android/Laravel.** Đọc repo `CatDay_DG-main` và tạo tài liệu AD01–AD08 theo bảng dưới; mỗi mục ghi file/điều kiện lỗi, hành vi cần đạt, test, phụ thuộc, trạng thái NOT IMPLEMENTED. Không thực thi thay đổi Android/Laravel trong đợt này.
- [ ] **Step 4: Review code và bằng chứng.** Dùng review skill thích hợp ở thời điểm thực thi, kiểm tra diff toàn branch; so spec và 40 TC. Tập trung bảo vệ đã xuất, mất nháp, mã QR, lệch kế hoạch, nguồn HET/lưu kho, version/transaction, schema và đường báo cáo. Ghi riêng PASS/FAIL/BLOCKED/NOT RUN; bất kỳ lỗi mất dữ liệu, sai tồn, sai trạng thái hoặc xung đột chưa xử lý là blocker. Không nghiệm thu production nếu còn TODO ảnh hưởng đồng bộ hoặc test thiết bị chưa đạt.
- [ ] **Step 5: Bàn giao.** Ghi danh sách file mới/sửa, SHA-256 artifact, cách áp migration test, cách chạy test, rollback bằng backup được phép; commit evidence và TODO (không DB thật). Chỉ xuất patch/ZIP nếu được yêu cầu; giữ Android unchanged. `git commit -m "docs: record B1-B5 verification and mobile follow-up"` nếu có repo Git thật. Không đánh dấu hoàn thành quy trình tích hợp khi chỉ C# đạt.

### Bảng TODO Android/Laravel cần tạo ở T10 (không lập trình)

| Mã | File/cụm file đã xác định từ repo Android | Hành vi và ca kiểm thử yêu cầu |
|---|---|---|
| AD01 | `app/Services/B3/CutSessionService.php`, `ExecutionService.php`, các B3 repository/request/UI liên quan | B3 thực tế khác kế hoạch cảnh báo Yes/No; Yes được thực hiện nếu đủ nguồn/đặt trước; No không ghi; không sửa nguồn sau quét. UI mới nếu cần phải duyệt riêng. |
| AD02 | `app/Repositories/B4/ExportRepository.php` | Tách `d.ChieuDaiCanCat=ls.ChieuDaiCat` khỏi valid_lineage; vẫn kiểm tra đúng SP/plan/nguồn/mốc/QR. Rà quy cách lấy nguyên. Test ExportResolve/Confirm. |
| AD03 | `app/Services/B4/ExportService.php`, `app/Http/Controllers/B4/ExportController.php`, màn hình B4 trong repo | Resolve trả kế hoạch/thực tế; confirm Yes/No; dữ liệu thay đổi sau scan phải xác nhận lại; quét không ghi. Test ExportConfirm/Integration. |
| AD04 | `app/Services/B4/ExportQrCodec.php`, `app/Services/B3/ExportLabelDataService.php` | QR đoạn mới khớp DB, tem cũ sai/đã Undo bị từ chối; TAKE QR gốc, tem nguồn không dùng xuất; cross-language encoding. Test ExportQrCodec/ExportQrBoundary. |
| AD05 | `ExportRepository.php`, `app/Services/B3/ProgressService.php`, UI danh sách B4 | Reload sau C# đổi flag hai chiều; tiến độ theo N/X/Y từng SP; hủy xuất giảm tiến độ; không xét lệch chiều dài. Test ExportPlan/Progress. |
| AD06 | Các writer B2/B3/B4 trong `app/Repositories/`, `app/Services/` | Không phá đã xuất, bảo vệ chuỗi, revision, transaction, đặt trước và cascade; kiểm thử cạnh tranh C# thật. |
| AD07 | `ExportService.php`, luồng recovery và test `ExportRecoveryTest.php` | Mất phản hồi, C# hủy/xuất lại: không tự replay hoặc suy ra commit từ flag; nếu không xác minh được, báo cần đối chiếu. Không thêm journal B4 nghiệp vụ. |
| AD08 | `tests/Feature/B4/`, `tests/Standalone/b4_export_test.php`, thiết bị/POS/máy in | QA trên Android thật, quét QR mới/cũ, kiểm tra Admin/Wh hiện tại, build/deploy theo handoff; B4 TEST ONLY đến khi nghiệm thu. |

## Ma trận truy vết đặc tả và kiểm thử

| Đặc tả | Task sở hữu |
|---|---|
| TK01 | T03 |
| TK02 | T03–04 |
| TK03 | T07 |
| TK04 | T02, T05a, T06 |
| TK05 | T05b, T06 |
| TK06 | T08 |
| TK07 | T05a/b, T06, T09 |
| TK08 | T01–02 |
| TK09 | T10 (TODO) |
| TK10 | Mọi task + T10 tổng hợp |

| TC đặc tả | Task/test bằng chứng chính | Phân loại |
|---|---|---|
| 01–02 | T10-A1, T03-A3 | C# + fixture |
| 03 | T10-A1 + AD03/08 | Mô phỏng DB trước; Android thật sau TODO |
| 04–05 | T05b-A1/A2, T06-A2 | C# |
| 06–07 | T06-A1/A2, T05b-A3 | C# |
| 08–09 | T05-A1/A8 | C# |
| 10 | T05-A5, T06-A4 | C# |
| 11–12 | T05-A2/A4, T06-A5 | C# |
| 13 | T05-A6 | C# |
| 14–15 | T05-A7 | C# |
| 16–19 | T06-A4/A5/A7 | C# |
| 20–21 | T05b-A4/A5, T06-A6, T09-A4; AD06 | C# concurrent DB; tích hợp Android sau |
| 22–23 | T03-A2, T04-A1/A5 | C# |
| 24–25 | T03-A1/A4, T05b-A3 | C# |
| 26 | T03-A3, T04-A2/A3 | C# |
| 27–29 | T07-A1/A2/A3 | C# |
| 30 | T09-A1/A2/A3 | C# |
| 31 | T08-A1/A2/A4 | C# + máy in nếu có |
| 32 | T08-A3, AD04 | C# QR + Android sau TODO |
| 33 | T08-A3 | C# |
| 34–35 | T02-A1/A2/A4, T10-A3/A4 | Bản test |
| 36 | T01, T10-A4 | Reset test chỉ khi duyệt phạm vi |
| 37–38 | AD02/03/07, T10 | TODO Android, không tính PASS đợt C# |
| 39 | T03-A4, T05b-A3, T08-A2 | C# |
| 40 | T04-A4, T10-A1 | C# |

## Cổng nghiệm thu theo từng gói

- WP01: nguồn gốc bất biến; schema B4 đúng; fixture/B3 ledger tương thích. Nếu bản sao thực tế chưa khôi phục toàn vẹn, chỉ cho dev/test fixture, không nghiệm thu dữ liệu thật.
- WP02: cùng phạm vi/snapshot, B5 tìm/tổng/chi tiết/Excel cùng số; nguồn HET còn lưu vẫn hiện; không tác động đặt trước và B3.
- WP03: B4 hai chiều, đúng user, không audit B4; B3 chặn trực tiếp/gián tiếp/thiếu đặt trước; Q22 giữ nháp và không ghi đè; rollback toàn bộ khi lỗi.
- WP04: hoàn thành theo số kiện đúng SP/plan đã xuất; chênh lệch chiều dài chỉ cảnh báo; bảo toàn nháp cha và B2 writer.
- WP05: dữ liệu/QR đúng; không ghi DB; UI/thiết bị chưa duyệt thì tách blocker, không tuyên bố in vật lý thành công.
- WP06: kết quả thực chạy được ghi rõ; tất cả lỗi ảnh hưởng toàn vẹn xử lý trước khi nghiệm thu C#; production chỉ khi AD01–AD08 và kiểm thử liên ứng dụng cần thiết được giải quyết, có đối soát dữ liệu thật và phép triển khai riêng.

## Tự rà soát kế hoạch trước trình duyệt

- Đã đối chiếu đủ TK01–TK10 và 40 TC với task tương ứng. Các ca B4/QR/Android phân biệt test C# và nghiệm thu tích hợp, không gộp PASS.
- Đã đọc chữ ký API và đường dẫn của mã nguồn ZIP, file thiết kế Form mới nhất, migration, mô hình report/Edit và các test harness. Bổ sung test cho nguy cơ `SELECT *` làm thay đổi hình dạng JSON lịch sử B3; đây là nguy cơ cần kiểm chứng khi thực hiện, chưa kết luận lỗi chạy thực tế. Tên API mới/thuộc tính mới được ghi là đề xuất kỹ thuật, không giả định tồn tại.
- Kiến trúc chia sáu gói, giữ mức thay đổi tối thiểu; T05a/b có cổng riêng, không lạm dụng phân tầng. Các file mới chỉ tạo nếu trách nhiệm có thật, không tạo framework mới.
- Điều kiện chưa có: môi trường Windows/.NET Framework thực thi, repo Git làm việc được kết nối, máy in/khổ tem thật, UI chọn nhiều nếu chưa có, phạm vi reset cụ thể. Chưa chạy build hoặc test. Những điều kiện này không cản lập kế hoạch, nhưng có thể chặn task tương ứng lúc thực hiện. Không sửa/commit product code trong lượt lập kế hoạch.
- Quyết định kỹ thuật do người lập kế hoạch bổ sung: thứ tự WP02 trước WP03 để B5 hỗ trợ đối chiếu; tên task/test và API mới tối thiểu; giữ wrapper chữ ký cũ tránh lỗi reflection; kiểm tra ledger B3 sau migration; không dùng script báo cáo hardcode kết quả; dùng fixture mới mặc định thay reset. Tất cả được trình duyệt cùng kế hoạch, không thay quyết định nghiệp vụ.

## Phê duyệt và phương pháp thực thi

Chỉ khi người dùng duyệt kế hoạch này mới bắt đầu triển khai. Đề xuất dùng Subagent-driven development nếu môi trường thực thi thực sự có agent/reviewer độc lập, vì các thay đổi ảnh hưởng dữ liệu kho dùng chung; nếu không có, dùng Executing Plans tuần tự, kiểm thử từng task và review toàn bộ trước bàn giao. Không giả lập reviewer độc lập hoặc tuyên bố commit/QA khi chưa chạy. Không triển khai Android/Laravel hay reset DB chỉ vì duyệt kế hoạch C#.
