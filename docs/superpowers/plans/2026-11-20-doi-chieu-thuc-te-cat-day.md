# Đối chiếu thực tế cắt dây B2 và khóa thông số B3 — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Cho phép đối chiếu ngược và sửa lịch sử cắt/mốc/tồn về thực tế tại B2, giữ nguyên kế hoạch và tiến độ; B3 không nhận sửa thông số sau quét và đọc đúng dữ liệu đã điều chỉnh.

**Architecture:** B2/B3 tiếp tục đọc/ghi chung SQLite độc lập. Bộ tính C# thuần đối chiếu ngược, kiểm chứng xuôi và trả tác động; giao diện và lớp lưu dùng cùng bộ tính. Giữ sổ B3 bất biến, ghi điều chỉnh và tồn hiệu lực trong một giao dịch; kiểm tra phiên bản, thiếu đặt trước và thông số chuẩn ở máy chủ B3.

**Tech Stack:** C# 8.0, .NET Framework 4.8 WinForms, System.Data.SQLite 1.0.119; PHP/Laravel 12, JavaScript; Windows PowerShell 5.1 STA, PHPUnit, node:test, Playwright cho luồng trình duyệt.

**Spec:** `docs/superpowers/specs/2026-11-20-doi-chieu-thuc-te-cat-day-design.md` — người dùng đã duyệt ngày 20/11/2026. Đọc cả thiết kế và kế hoạch trước khi thực hiện.

## Global Constraints

- “Giữ nguyên kế hoạch; sửa lịch sử và tồn về thực tế.”
- “Bắt đầu từ lần gần nhất cần kiểm tra, đối chiếu ngược; sửa các lần trước nếu chúng thực sự sai.”
- “Mét nguyên.” Mốc không âm, chiều dài thực tế >0, không vượt chiều dài vật lý gốc; tính trung gian bằng long/checked để phát hiện tràn.
- “Chỉ sửa kế hoạch ACTIVE, kể cả tiến độ đã hoàn thành. Kế hoạch HUY chỉ xem.” Chặn cả thay đổi mốc dẫn xuất của lịch sử HUY; không chặn chỉ vì đọc HUY không đổi.
- “Cắt thực tế 80 m vẫn hoàn thành yêu cầu kế hoạch 100 m tương ứng. Không tạo công việc bù tự động.”
- “Người được lên kế hoạch cắt được sửa; không thêm quyền điều chỉnh riêng.” Giữ điều kiện đăng nhập thực tế của MainForm, tài khoản hoạt động và khóa dữ liệu.
- “Không triển khai lên B3 đang chạy hoặc thay đổi `D:/Database/QLSX_v02.db` trong quá trình phát triển/kiểm thử.”
- Giữ combobox hoàn tác hiện có; cấm hoàn tác và đối chiếu cùng cuộn trong một giao dịch. Không sửa QR/nguồn/cuộn vật lý/thời gian thực hiện.
- B3 cuộn chẵn mới dùng 0→L, chiều thuận; cuộn lẻ dùng đúng mốc hiệu lực. Cấm sửa số cuối/chiều ở cả giao diện và máy chủ.
- Dùng bản ZIP người dùng cung cấp làm cơ sở B3; giữ sửa QR tiền tố, tìm kiếm, phân trang và quyền xem kế hoạch. Không nhập `.env*`, dữ liệu hoặc bí mật từ ZIP.
- Giữ tất cả hoặc không ghi gì, mã lần lưu duy nhất, nhật ký bất biến, phiên bản đơn điệu, bản nháp của form cha và form chi tiết.

## Review Focus

1. Lần 50 m được xác nhận giữ nguyên vẫn là ràng buộc đối chiếu; đổi lần trước không được âm thầm ghi đè nó — Task 2/6.
2. Cặp mốc đảo chiều, đổi cách đánh số cùng chiều dài, cắt hết và tràn int không được biến thành lượng tiêu thụ giả — Task 2/3.
3. Chuỗi giao nhiều kế hoạch, có HUY chỉ đọc hoặc HUY cần đổi mốc phải phân biệt đúng — Task 3/4.
4. B3 gửi lại thông số cũ, phản hồi cũ hoặc trạng thái quay về cùng mốc không được vượt kiểm tra phiên bản/thay mốc — Task 7/9.
5. Sửa làm tồn 330 < đặt trước 340 vẫn phải ghi sự thật; thực tế 80 hoàn thành yêu cầu 100 không tạo đặt trước 20 — Task 5/7/9.

## Môi trường và lệnh dùng chung

Thực hiện trong worktree do skill `superpowers:using-git-worktrees` thiết lập khi bắt đầu thực thi; chưa tạo worktree ở bước lập kế hoạch. Các lệnh sau chạy từ gốc worktree, trừ khi ghi khác.

Build ứng dụng trước mỗi vòng PowerShell khi có thay đổi C#:

```powershell
& 'C:\Program Files\Microsoft Visual Studio\18\Community\MSBuild\Current\Bin\MSBuild.exe' DG_TonKhoBTP_v02/DG_TonKhoBTP_v02.csproj /t:Build /p:Configuration=Debug /p:Platform=AnyCPU /nologo /v:minimal
```

Expected: exit 0, 0 lỗi. Ghi nhận cảnh báo sẵn có riêng, không dùng assembly cũ để kết luận mã mới đúng. Nếu vị trí MSBuild khác, tìm bằng vswhere trước; không đổi target framework.

Harness C#: `powershell -NoProfile -ExecutionPolicy Bypass -STA -File tests/<test>.ps1`. Script mới dùng `param([string]$TestAssemblyPath)` và dot-source `ExecutionEdit.TestSupport.ps1 -TestAssemblyPath $TestAssemblyPath`; mặc định assembly Debug. Fixture chỉ tạo SQLite tạm có sentinel, không gọi MainForm/startup hoặc cấu hình DB thật. Mọi tiến trình test chạy kết thúc bằng exit !=0 nếu assertion sai.

PHP: từ `integrations/B3`, chạy `php vendor/bin/phpunit <test-path>`. `phpunit.xml` buộc SQLite :memory:/fixture testing. PHP hiện có pdo_sqlite; không chạy `composer setup`, migrate hoặc artisan serve bằng `.env` thật.

JavaScript: từ `integrations/B3`, chạy `node --test tests/JavaScript/<file>.cjs`. Ca cần trình duyệt phải có Playwright khả dụng; không tính một ca bị SKIP là PASS. Khi cần server, dùng DB tạm, cổng localhost động, tiến trình ẩn và dọn trong finally.

## Bản đồ tệp và hợp đồng dùng chung

| Tệp | Trách nhiệm |
| --- | --- |
| `Models/Kho/XuatKho/ExecutionReconciliation_Model.cs` (mới) | Quan sát, trạng thái đối chiếu, bản xem trước, số dư cuộn; không truy cập DB/control. |
| `Database/Kho/XuatKho/ExecutionReconciliationPlanner.cs` (mới) | Toán ngược/xuôi, ranh giới, bảo toàn quan sát, kế hoạch HUY; không I/O. |
| `Database/Kho/XuatKho/ExecutionEdit_DB.Reconciliation.cs` (mới) | Đọc đủ chuỗi, nối bộ tính với preview/lưu, ghi điều chỉnh mới. |
| `Database/Kho/XuatKho/ExecutionEdit_DB.Inventory.cs` (mới) | Đọc tồn/đặt trước/thiếu và chính sách cho điều chỉnh thực tế. |
| `UI/.../Frm_ChiTietThucHienKeHoach.Reconciliation.cs` (mới) | Nhập/xác nhận quan sát, chọn dòng trước và trình bày kết quả; giữ form hiện có. |
| `ExecutionEdit_Model.cs`, `ExecutionEditDraft.cs`, `ExecutionEdit_DB.*`, `ExecutionEditAudit.cs` | Mở rộng request/snapshot/fingerprint/nhật ký; giữ các đường hoàn tác/người thực hiện cũ. |
| `integrations/B3/app/Services/B3/ReelParameters.php` (mới) | Thông số chuẩn của nguồn, từ chối ghi đè, tính thiếu đặt trước khi cắt. |
| `integrations/B3/app/Services/B3/*`, `app/Repositories/B3/*`, `public/js/cat-day/*`, `resources/views/b3/*` | B3 dùng nguồn chuẩn và hiển thị kế hoạch/thực tế/mốc hiệu lực. |
| `tests/ExecutionEdit.Reconciliation*.Tests.ps1`, `tests/ExecutionEdit.TestSupport.ps1`, `tests/fixtures/execution-edit/b3-bridge.php` | Kiểm thử C#/SQLite/B3, dùng lại quy tắc DB tạm hiện có. |

Các đường dẫn C# trong bảng tính từ `DG_TonKhoBTP_v02/`. Tệp C# mới phải được thêm Compile Include trong csproj kiểu cũ.

Hợp đồng đặt tên để các task ghép được với nhau:

- `ExecutionEditRequest.CutObservations : List<ExecutionCutObservation>`; `ExecutionDetailSnapshot.ReelChainRows : List<ExecutionDetailRow>` giữ riêng `Rows` đang có để không đổi header/phạm vi form cha.
- `ExecutionDetailRow` bổ sung `PlanId:long`, `PlanCode:string`, `PlanStatus:string`, `IsInRequestedScope:bool`. Các trường lịch sử/ID/sequence hiện có được giữ.
- `ExecutionCutObservation`: `OperationToken:string`, `ActualLength:int`, `AfterStart:int`, `AfterEnd:int`, `CutDirection:int`, `Confirmed:bool`, `ConfirmNumberingChange:bool`, `Note:string`.
- `ExecutionReelBalance`: `ReelId:long`, `StockLength:long`, `ReservedLength:long`, `Shortage:long=max(0,ReservedLength-StockLength)`.
- `ExecutionCutComparison`: `Stored:ExecutionDetailRow`, `Proposed:ExecutionDetailRow`, `State:ExecutionReconciliationState`, `Observation:ExecutionCutObservation?`, `PreviousOperationToken:string`, `Message:string`.
- `ExecutionReconciliationState`: `Unreviewed`, `Confirmed`, `NeedsPrevious`, `Recalculated`.
- `ExecutionReconciliationPreview`: `Rows:List<ExecutionCutComparison>`, `ErrorsByKey:Dictionary<string,string>`, `ReelBalances:Dictionary<long,ExecutionReelBalance>`, `Valid:bool`.
- `ExecutionEditPreview.Reconciliation : ExecutionReconciliationPreview?`; dùng API `ExecutionEdit_DB.Load/Preview/Save` hiện có, không dựng đường lưu UI thứ hai.
- Bộ tính: `public static ExecutionReconciliationPlan Build(ExecutionUndoContext context, IReadOnlyCollection<ExecutionCutObservation> observations)` trong lớp internal `ExecutionReconciliationPlanner`. Đặt `ExecutionReconciliationPlan` cùng namespace Database với CutLengthPlan; dùng public properties `CutLengthPlan Cuts`, `ExecutionReconciliationPreview Preview`, `List<ExecutionNumberingBoundary> Boundaries` để harness hiện có có thể đọc. Chỉ plan `Preview.Valid` mới được áp dụng.
- `ExecutionUndoContext` thêm `ChainRows:List<ExecutionDetailRow>` và `SourceLengths:Dictionary<long,long>` theo ReelId. Chỉ nạp từ nguồn/sổ gốc có kiểm chứng; không lấy tồn hiện tại làm chiều dài gốc.
- Ranh giới mới: `ExecutionNumberingBoundary` gồm `NextOperationToken:string`, `BeforeStart:int`, `BeforeEnd:int`, `AfterStart:int`, `AfterEnd:int`; luôn giữ chiều dài, chỉ tồn tại khi được xác nhận. Before/After ở đây là trước/sau đổi cách đánh số, không phải trước/sau cắt.

## Task 1: Đồng bộ nền B3 từ ZIP và fixture 500 m có sổ thao tác thật

**Files:** Create `tools/Sync-B3SourceFromZip.ps1`; Modify `integrations/B3/` theo danh sách khác biệt có kiểm soát; Modify `tests/ExecutionEdit.TestSupport.ps1`; Test `tests/ExecutionEdit.ReconciliationFixture.Tests.ps1` (mới).

**Interfaces:** Consumes ZIP `C:/Users/NK-Group/Desktop/CatDay_DG-main.zip`. Produces `New-EEReconciliationFixture : string` với nguồn 500 m, hai đoạn kế hoạch 100/50, B3 ghi nhận hai lần thật; IDs dùng lại reel 70/details 60,61 và tokens `11111111-1111-4111-8111-111111111111`, `22222222-2222-4222-8222-222222222222`. `Add-EEObservation($request,$token,$length,$afterStart,$afterEnd,$direction=1,$confirmNumbering=$false)` được bổ sung ở Task 2.

- [ ] **Step 1:** Kiểm kê ZIP so với `integrations/B3` bằng hash/nội dung, ghi manifest đường dẫn sẽ nhập. Script sync chỉ nhận thư mục `app`, `public`, `resources`, `routes`, `tests`, `database/sql`, `docs` và tệp `phpunit.xml`; từ chối đường dẫn tuyệt đối/`..`, không nhập `.env*`, DB, vendor, node_modules hoặc runtime cache. Không thực thi SQL trong ZIP.
- [ ] **Step 2:** Viết fixture test trước: tạo DB tạm/sentinel; tạo 500 m ở cả nguồn cuộn lẻ và tồn, đặt kế hoạch 100/50 trước khi gọi B3 thật; assert lịch sử 100/50, mốc 0→400/0→350, hai token ACTIVE, nguồn giữ 500, kế hoạch giữ 100/50. Chạy test; expected FAIL vì helper chưa có.
- [ ] **Step 3:** Đồng bộ các tệp cho phép từ ZIP, giữ các test/công cụ tích hợp chỉ có trong repo; triển khai fixture/helper. Không copy `.env.launcher-backup`. Nếu cần vendor trong worktree, dùng manifest/lock đã có, không chạy composer setup/migration.
- [ ] **Step 4:** Build, chạy `tests/ExecutionEdit.ReconciliationFixture.Tests.ps1`; từ B3 chạy PHPUnit `tests/Feature/B3/PartialQrPrefixLookupTest.php`, `tests/Feature/B3/PlanWorklistPageTest.php`, node:test `tests/JavaScript/B3WorklistTableTest.cjs`. Expected PASS, có phân trang/tìm kiếm/QR tiền tố của ZIP. Ghi nhận baseline các test cũ còn kiểm tra hộp sửa mốc, bảng cấu hình đã bỏ hoặc ép chiều dài bằng kế hoạch; chưa gọi đó là lỗi mới.
- [ ] **Step 5:** Commit riêng nền B3 và fixture: `chore: align B3 source with supplied archive and reconciliation fixture`.

## Task 2: Bộ đối chiếu ngược/xuôi thuần và hợp đồng quan sát

**Files:** Create `DG_TonKhoBTP_v02/Models/Kho/XuatKho/ExecutionReconciliation_Model.cs`, `DG_TonKhoBTP_v02/Database/Kho/XuatKho/ExecutionReconciliationPlanner.cs`, `tests/ExecutionEdit.ReconciliationPlanner.Tests.ps1`; Modify `ExecutionEdit_Model.cs`, csproj, `tests/ExecutionEdit.TestSupport.ps1`.

**Interfaces:** Consumes các kiểu trong hợp đồng trên và `CutMarkers`, `CutLengthPlan`, `CorrectedCut` hiện có; produces `ExecutionReconciliationPlanner.Build(...)`. Thêm helper test `Invoke-EEReconciliationPlanner($context,$observations)` để phản chiếu gọi đúng một overload Build, và `New-EEReconciliationContext([int[]]$RecordedLengths=@(100,50),[int[]]$PlannedLengths=@(100,50),[int]$SourceLength=500)` tạo mô hình chuỗi reel70/token1,2 nhất quán hoàn toàn trong bộ nhớ. `Add-EEObservation` tạo Confirmed=true và Note mặc định “Đối chiếu dây thực tế”; không ghi lịch sử giả vào DB thật.

- [ ] **Step 1:** Viết assertions thuần trước: quan sát token 2 `(70,0,330,+1)` cho Valid/tồn330/lần1 không đổi; `(50,0,330,+1)` cho NeedsPrevious token1; thêm token1 `(120,0,380,+1)` cho Valid/tồn330; cặp `(120,0,380)/(70,0,310)` cho tồn310. Assert Proposed.Length vẫn là kế hoạch, Proposed.ActualCutLength là thực tế, lịch sử đầu vào không bị mutate.
- [ ] **Step 2:** Chạy `powershell -NoProfile -ExecutionPolicy Bypass -STA -File tests/ExecutionEdit.ReconciliationPlanner.Tests.ps1`; expected FAIL vì kiểu/Build chưa có. Bộ test Step1 phải gồm cả: chỉ biết tồn không tự chia tiêu thụ; xác nhận nguyên 50 vẫn ràng buộc; sửa dòng trước gây mâu thuẫn không ghi đè xác nhận; 80/100 vẫn Done; thay đổi chỉ chiều phải tạo thay đổi.
- [ ] **Step 3:** Tạo kiểu và Build theo thiết kế §7: suy ra mốc trước bằng chuẩn hóa hướng rồi cộng chiều dài, nối ngược đến ranh giới có căn cứ, tính xuôi giữ chiều dài dòng không quan sát. Trả lỗi theo token/ranh giới trong Preview thay vì kết quả mơ hồ. Tách đổi mốc cùng chiều dài bằng `ConfirmNumberingChange`; không tự dùng nó để che thiếu/thừa dây. Không kiểm tra ActualLength==planned.
- [ ] **Step 4:** Bổ sung ca mốc 10→510, chiều nghịch, lật sau cắt, cắt hết, gốc không đủ, mốc âm, vượt int, xác nhận hai lần mâu thuẫn, HUY cần thay đổi và HUY làm căn cứ không đổi. Chạy build + planner test; expected PASS tất cả, không DB I/O trong Build.
- [ ] **Step 5:** Commit `feat: add backward cut reconciliation and forward validation`.

## Task 3: Nạp đủ chuỗi theo cuộn và đọc nhật ký hiệu lực tương thích

**Files:** Create `ExecutionEdit_DB.Reconciliation.cs`; Modify `ExecutionEdit_DB.cs`, `ExecutionEdit_DB.Preview.cs`, `ExecutionEdit_DB.CutLength.cs`, csproj; Create `tests/ExecutionEdit.ReconciliationRead.Tests.ps1`.

**Interfaces:** Consumes Task 2; produces `private static ExecutionReconciliationPlan BuildReconciliation(SQLiteConnection conn, SQLiteTransaction tx, ExecutionEditRequest request, ExecutionDetailSnapshot snapshot)`. Bổ sung nạp `ReelChainRows`, `ChainRows`, `SourceLengths` qua cùng connection/transaction; `Load` vẫn trả `Rows` trong phạm vi query gốc.

- [ ] **Step 1:** Viết test DB tạm: thêm kế hoạch ACTIVE thứ hai, một CUT cùng reel70 có ThuTu về sau nhưng detail/group ID nhỏ hơn; assert chuỗi theo ThuTu, đủ mã/trạng thái kế hoạch, scope Rows không bị mở rộng. Thêm HUY chỉ đọc, sổ gốc thiếu/không khớp và nguồn 500 khác tồn350. Chạy test; expected FAIL các trường chuỗi chưa nạp.
- [ ] **Step 2:** Triển khai truy vấn tập phụ thuộc theo đúng các ReelId thuộc query, tránh đọc/sửa nhầm toàn xưởng; dùng source/sổ đầu chuỗi lấy chiều dài gốc. Giữ kiểm chứng danh tính/history gốc và các hiệu chỉnh cũ; không dùng quyền được giao B3 làm giới hạn đọc chuỗi tại B2.
- [ ] **Step 3:** Mở rộng reader hiệu lực nhận lý do mới `CUT_ACTUAL` bên cạnh `CUT_LENGTH`. Phong bì sự kiện CUT giữ `{ before: operationBefore, after: operationAfter }`; sửa trường hợp đọc không bắt thực tế bằng kế hoạch. Đổi mốc ranh giới trước lần cắt lưu vào trạng thái before hiệu lực/DieuChinhThongSo của lần đó; không tạo thêm REEL event rồi replay lần hai. Các DOI_MOC REEL độc lập cũ vẫn được replay đúng thứ tự/basis như hiện tại.
- [ ] **Step 4:** Chạy build và `tests/ExecutionEdit.ReconciliationRead.Tests.ps1`, `tests/ExecutionEdit.Read.Tests.ps1`, `tests/ExecutionEdit.Integrity.Tests.ps1`. Expected PASS; audit giả sai danh tính hoặc đổi chiều dài nguồn bị chặn; audit cũ vẫn đọc được. Thêm một test nối hai điều chỉnh CUT_LENGTH rồi CUT_ACTUAL để chứng minh không áp dụng hai lần.
- [ ] **Step 5:** Commit `feat: load full reel chains and effective reconciliation history`.

## Task 4: Ghi đối chiếu, tồn và nhật ký trong một giao dịch

**Files:** Modify `ExecutionEdit_DB.Reconciliation.cs`, `ExecutionEdit_DB.Save.cs`, `ExecutionEdit_DB.Preview.cs`, `ExecutionEditAudit.cs`, `ExecutionEdit_DB.CutLength.cs`; Create `tests/ExecutionEdit.ReconciliationSave.Tests.ps1`.

**Interfaces:** Consumes BuildReconciliation; produces `private static void ApplyReconciliation(SQLiteConnection conn, SQLiteTransaction tx, ExecutionEditRequest request, ExecutionReconciliationPlan plan)`. `Preview(request)` trả `Reconciliation`; `Save(request)` trả NewSnapshot/ChangedPlanIds/ChangedReelIds như API hiện có.

- [ ] **Step 1:** Viết ba ca tích hợp bằng fixture Task1: thêm quan sát vào request rồi Preview/Save; assert tồn330/330/310, lịch sử đúng mốc cả hai lần, kế hoạch100/50 không đổi, B3ThaoTac JSON/danh tính không đổi và cả hai Done. Chạy test; expected FAIL vì chưa áp dụng CutObservations.
- [ ] **Step 2:** Mở rộng ValidateRequest/fingerprint để gồm toàn bộ quan sát và xác nhận ranh giới; cho token thuộc chuỗi đúng cuộn dù ngoài plan đang mở, kiểm tra từng PlanStatus. Chặn request trộn đường cũ `CutEdits`/`ReelEdits` và CutObservations cho cùng cuộn, hoặc Undo cùng cuộn. Không bỏ kiểm tra actor/maintenance/version.
- [ ] **Step 3:** Trong transaction hiện có, đọc lại, BuildReconciliation lại và áp dụng mỗi lịch sử thực sự đổi cùng tồn cuối. Ghi `DOI_MOC/CUT`, lý do `CUT_ACTUAL`, before/after đầy đủ; giữ observation/confirmed-unchanged và boundaries trong `B2DieuChinhKetQua.NoiDungJson` bằng trường `reconciliation_version=1`, không đổi CHECK PhienBan=1 của bảng. Không update bản ghi không đổi chỉ để tạo revision.
- [ ] **Step 4:** Bổ sung assertions: sửa tiếp sau sửa, cùng ChangeId lưu lại không tăng sự kiện/tồn, đổi nội dung cùng ChangeId bị từ chối, rollback khi trigger test RAISE(ABORT) ở cập nhật thứ hai, xung đột phiên bản giữ nguyên DB; HUY cần đổi bị chặn toàn bộ, HUY không đổi không chặn; sửa người cùng batch giữ audit đúng danh tính hiệu lực. Chạy build + save/read/planner tests; expected PASS.
- [ ] **Step 5:** Chạy test hồi quy hoàn tác trên lịch sử đã đối chiếu: vẫn chỉ hoàn tác ghi nhầm, không làm mất sổ gốc; chạy `ExecutionEdit.UndoPlan.Tests.ps1`, `ExecutionEdit.Corrections.Tests.ps1`, `ExecutionEdit.Integrity.Tests.ps1`. Sửa assertions lỗi thời chỉ khi trái thiết kế mới, không bỏ test lỗi tương thích. Commit `feat: persist actual cut reconciliation atomically`.

## Task 5: Cho lưu tồn thật khi thiếu đặt trước và giữ tiến độ

**Files:** Create `ExecutionEdit_DB.Inventory.cs`, `tests/ExecutionEdit.ReconciliationInventory.Tests.ps1`; Modify `ExecutionEdit_DB.Undo.cs`, `ExecutionEdit_DB.Reconciliation.cs`, `LapKeHoachCatDay_DB.cs`, `Models/Kho/XuatKho/LapKeHoachCatDay_Model.cs`, csproj.

**Interfaces:** Produces `private static ExecutionReelBalance ReadReelBalance(SQLiteConnection conn, SQLiteTransaction tx, long reelId)` và `ExecutionDetailSnapshot.ReelBalances:Dictionary<long,ExecutionReelBalance>`. Mô hình dòng kế hoạch bổ sung `ThieuDatTruoc:long`, không thêm trạng thái DB.

- [ ] **Step 1:** Viết test sau fixture: đặt trước chưa cắt340 trên cùng cuộn, đối chiếu100/70; assert Save.Success, tồn330, Reserved340, Shortage10. Với thực tế80 thay100, assert công việc đã có history không tự đặt trước20, trạng thái hoàn thành dựa trên lịch sử. Chạy test; expected FAIL vì ValidateCutReservations/ValidateInventory chặn.
- [ ] **Step 2:** Tập trung truy vấn tồn/đặt trước ở ReadReelBalance; chỉ miễn điều kiện Reserved>Stock cho những reel có reconciliation hợp lệ của request. Tồn âm/mốc sai/nguồn sai vẫn chặn; không bỏ điều kiện của Undo/ReelEdits/ghi kế hoạch thông thường. Tính cảnh báo thiếu động trên dữ liệu đọc.
- [ ] **Step 3:** Chuyển số dư vào snapshot/preview/NewSnapshot và dòng cha. Giữ kế hoạch 100 được thực tế80 hoàn thành, không sửa ChieuDaiCanCat và không tự tạo chi tiết bổ sung. Khi giảm phần kế hoạch chưa làm để Reserved<=Stock, Shortage tự về0.
- [ ] **Step 4:** Chạy build + inventory/save tests và `tests/ExecutionEdit.ParentDraft.Tests.ps1`; expected PASS. Assert nghiệp vụ thường không tự đặt trước thêm lên cuộn thiếu, form cha vẫn giữ các ô nhập chưa lưu.
- [ ] **Step 5:** Commit `feat: preserve actual stock and expose reservation shortages`.

## Task 6: Luồng đối chiếu ngược và bản nháp trên form B2

**Files:** Create `Frm_ChiTietThucHienKeHoach.Reconciliation.cs`, `tests/ExecutionEdit.ReconciliationUI.Tests.ps1`; Modify `Frm_ChiTietThucHienKeHoach.Execution.cs`, `.CutLength.cs`, `.Designer.cs`, `ExecutionEditDraft.cs`, `UC_LapKeHoachCatDay.cs`, csproj; update các UI tests cũ có hợp đồng bị thay.

**Interfaces:** `ExecutionEditDraft.SetObservation(ExecutionCutObservation observation):void`, `RemoveObservation(string token):void`, `HasObservations:bool`, `BuildRequest(Guid)` sao chép CutObservations. Form có `ConfirmSelectedObservation():void`, `SelectPreviousReconciliationRow():void` và dùng Preview/Save hiện có.

- [ ] **Step 1:** Viết WinForms STA test thao tác controls thật: chọn lần2, xác nhận50/còn330 dù chiều dài không đổi; thấy NeedsPrevious ở lần1; chuyển dòng không mất bản nháp; sửa lần1=120/còn380 cho hết lỗi và preview tồn330. Chạy test; expected FAIL thiếu controls/quan sát mới.
- [ ] **Step 2:** Giữ `textBox1` là thực tế đã lưu; dùng `textBox2`, `tbxSoDau_Sua`, `tbxSoCuoi_Sua`, `cbxChieu` cho chiều dài, hai mốc sau cắt và chiều cắt thực tế với nhãn đúng nghĩa. Thêm `btnXacNhanDoiChieu`, `btnKiemTraLanTruoc`, `chkXacNhanDoiMoc`, khu kết quả mốc trước/đoạn cắt dự kiến chỉ xem. Bảng thêm mã kế hoạch/chiều dài thực tế/trạng thái đối chiếu; giữ các cột hiện có cho kế hoạch/nghiệp vụ/hoàn tác.
- [ ] **Step 3:** Dùng bản nháp chuỗi theo token, tách text chưa hợp lệ khỏi observation confirmed; nút xác nhận tạo observation dù giữ50. Sửa bất kỳ input liên quan làm mất xác nhận tương ứng; chỉnh dòng trước chạy lại preview và không tự thay observation sau. Thay handler cũ của dòng CUT bằng đường quan sát mới; BuildRequest không thêm ChangedCuts/ReelEdits trùng với quan sát cùng cuộn. Bỏ EarlierCutNeedsCorrection và quy tắc buộc Actual==planned trong luồng mới. Xác nhận toàn bộ không đổi không bật Lưu hoặc ghi batch giả; xác nhận đúng trong batch có thay đổi khác vẫn được giữ làm căn cứ.
- [ ] **Step 4:** Hiện ba nhóm thông tin theo thiết kế, riêng dữ liệu đã lưu với proposed; mở rộng dòng liên kế hoạch từ ReelChainRows ngay trên form. Đặt tên cột mới `colMaKeHoach`, `colChieuDaiThucTe`, `colDoiChieu`. Giữ chọn dòng ban đầu, nút chọn lần trước theo ThuTu, HUY chỉ xem. Ngoài scope query gốc chỉ mở đối chiếu thực tế, không tự mở rộng Undo/sửa người thực hiện sang scope mới. Xem trước gồm mọi tác động/thiếu; cập nhật form cha giữ draft; không đổi combobox hoàn tác hoặc cho nó thực hiện mới.
- [ ] **Step 5:** Chạy build + UI test cho đủ ba ca, 80/100, đổi riêng chiều, mét lẻ, xác nhận mâu thuẫn, HUY, đóng/lỗi Save/xung đột, người thực hiện và render mặc định/DPI150%. Sửa các test cũ vốn đòi số cuối readonly/ép kế hoạch: thay assertion theo thiết kế mới và giữ ca bảo toàn dữ liệu. Expected PASS; không kiểm tra chỉ bằng quét chuỗi mã nguồn.
- [ ] **Step 6:** Commit `feat: add backward reconciliation workflow to execution detail`.

## Task 7: B3 xác định thông số chuẩn và chặn cuộn thiếu đặt trước

**Files:** Create `integrations/B3/app/Services/B3/ReelParameters.php`, `tests/Feature/B3/CanonicalReelParametersTest.php`, `tests/Feature/B3/ReconciledStockTest.php`; Modify `ExecutionService.php`, `CutSessionService.php`, `ScanContextService.php`, `CutReelRequest.php`, `InventoryRepository.php` trong B3.

**Interfaces:** `ReelParameters::forSource(array $source):array{start:int,end:int,direction:int,length:int}`; `assertUnchanged(?int $end, ?int $direction, array $parameters):void`; dùng `InventoryRepository::partialReservedLength(int):int` hiện có. API scan/session thêm `parameters` và `reservation_shortage`; không đổi chữ ký public ExecutionService::cut để giữ bridge/clients cũ. Payload mốc khác chuẩn hoặc thiếu một trường trong cặp trả `REEL_PARAMETERS_READ_ONLY` HTTP422; thiếu đặt trước trả `RESERVATION_SHORTAGE` HTTP409; giữ `SOURCE_STATE_CHANGED` HTTP409 cho phiên cũ.

- [ ] **Step 1:** Viết PHP feature test cuộn mới500 không gửi params vẫn ghi100 từ0→500; cuộn lẻ đã được B2 sửa còn0→330 cắt tiếp dùng330. Payload đổi end/direction trả lỗi `REEL_PARAMETERS_READ_ONLY`, không ghi gì; params gửi bằng chuẩn vẫn nhận. Chạy PHPUnit hai tệp mới; expected FAIL vì hiện còn cho sửa mốc/đòi nhập full.
- [ ] **Step 2:** Trong transaction, tính canonical từ nguồn mới nhất; full0→L/+1, partial từ TonCuonLe. Từ chối cặp thiếu một trường hoặc khác chuẩn; nếu client không gửi, dùng chuẩn. Giữ expected_cut_length, source_version, chống trùng, người gửi gốc và lookup MaCuon đúng bản ZIP. Không gọi firstCut theo end/direction từ client để đổi mốc.
- [ ] **Step 3:** Scan/session trả thông số chỉ xem và thiếu tính động; nếu thiếu, vẫn trả thông tin cuộn/nhóm để người dùng hiểu, nhưng `active=false`, mọi `selectable=false`, lý do thiếu cụ thể. Giao dịch cut kiểm tra lại và trả `RESERVATION_SHORTAGE` khi Reserved>Stock. Sau giảm reserved, active tự khôi phục nếu các điều kiện khác đủ; không cần cờ mở khóa.
- [ ] **Step 4:** Chạy `php vendor/bin/phpunit tests/Feature/B3/CanonicalReelParametersTest.php tests/Feature/B3/ReconciledStockTest.php tests/Feature/B3/ContinuousCutSessionTest.php tests/Feature/B3/PartialQrPrefixLookupTest.php tests/Feature/B3/ConcurrencyAndIdempotencyTest.php`. Expected PASS. Cập nhật các ca CutMarkerAdjustment/PartialCutMarkers vốn cho client đổi mốc để assert bị từ chối; vẫn test CutCalculator hình học độc lập.
- [ ] **Step 5:** Commit `feat: enforce canonical reel parameters and real stock in B3`.

## Task 8: B3 bỏ sửa thông số và hiển thị kế hoạch/thực tế đúng nhau

**Files:** Modify B3 `public/js/cat-day/cat-day-ui.js`, `b3-state.js`, `resources/views/welcome.blade.php`, `resources/views/b3/worklist-table.blade.php`, `public/css/cat-day/cat-day-ui.css`, `app/Repositories/B3/WorklistPageRepository.php`, `PlanRepository.php`, `app/Services/B3/PlanWorklistService.php`; Create `tests/JavaScript/B3CanonicalParametersTest.cjs`, `tests/Feature/B3/ReconciledWorklistTest.php`; update JS tests liên quan.

**Interfaces:** Mỗi dòng công việc cắt trả `planned_length:int`, `actual_length:?int`; giữ `chieu_dai_lay` = planned ở dòng chưa làm, actual ở dòng đã làm để client cũ không hiện số sai. Mốc hoàn thành lấy LichSuCat hiệu lực. UI không tự tính nguồn từ endValue cũ.

- [ ] **Step 1:** Viết test worklist có kế hoạch100/thực tế80: completed=true, planned100, actual80, mốc phù hợp; tìm kiếm/phân trang/owner vẫn đúng. JS/browser test assert sau quét không còn ô/nút đổi số cuối/chiều; không gửi end_value/direction trong payload mới; hiển thị cuộn chuẩn, thiếu10 và không cho cắt. Chạy test; expected FAIL theo giao diện cũ.
- [ ] **Step 2:** Hiển thị thông số canonical chỉ xem, bỏ đường mở/cập nhật hộp xác nhận thông số; giữ chọn đoạn/lưu/đọc lại phiên. Dùng thông số server cho preview và xử lý lại SOURCE_STATE_CHANGED. Nút Lưu bị khóa khi thiếu; server vẫn là nơi quyết định cuối.
- [ ] **Step 3:** Hai cột/nhãn Kế hoạch và Thực tế nhất quán trên danh sách chính và chi tiết, hiển thị mốc hiệu lực. Giữ phân trang, tìm kiếm, QR prefix, account menu và tiến độ dựa lịch sử; không tạo trạng thái chờ chất lượng.
- [ ] **Step 4:** Từ B3 chạy PHPUnit ReconciledWorklistTest và PlanWorklistPageTest; node:test B3CanonicalParametersTest, B3WorklistTableTest, B3WorklistOrderingTest, B3StateScopeTest, B3PopupNotificationsTest, B3AccountMenuTest. Sửa kiểm thử E2E vốn nhập mốc ở B3 để dùng canonical; expected PASS, cả màn mobile390px và desktop, không lỗi JS và không mất thao tác quét liên tục.
- [ ] **Step 5:** Commit `feat: show reconciled cuts and read-only reel parameters in B3`.

## Task 9: Kiểm chứng B2↔B3, hồi quy và đóng gói nguồn B3

**Files:** Create `tests/ExecutionEdit.ReconciliationCrossApp.Tests.ps1`, `integrations/B3/tests/JavaScript/B3ReconciliationE2E.cjs`, `tools/Build-B3ReconciliationPackage.ps1`, `docs/verification/2026-11-20-cut-reconciliation.md`; Modify bridge để có action worklist chỉ đọc qua repository/service thật; update các test hồi quy bị thay hợp đồng.

**Interfaces:** Dùng API public Load/Preview/Save B2 và scan/cut/recover/worklist thật B3 trên cùng DB tạm. Package tạo `artifacts/CatDay_DG-reconciliation.zip` và manifest SHA256 từ nguồn đã đồng bộ; không ghi đè ZIP người dùng cung cấp, không kèm DB/`.env*`/vendor/node_modules/cache.

- [ ] **Step 1:** Viết cross-app test ba ca330/330/310 và case trước lần3 còn320. Scan B3 trước sửa lấy version, B2 lưu quan sát, B3 worklist đọc actual/mốc mới, cut bằng version cũ bị từ chối; nạp lại lấy version mới. Assert kế hoạch100/50, hai Done, không sửa sổ gốc và không nhân đôi nhật ký khi gửi lại ChangeId.
- [ ] **Step 2:** Thêm ca ABA: B2 đổi mốc rồi đổi về cặp cũ, phiên B3 trước cả hai lần vẫn stale; ca shortage330/340 chặn ở scan/session/cut rồi mở lại sau điều chỉnh kế hoạch; ca xác nhận50 nhưng đổi120 ở kế hoạch khác. Chạy test mới trước khi hoàn thiện chỗ nối; expected FAIL đúng đường tích hợp chưa khớp, sau sửa chạy PASS.
- [ ] **Step 3:** Build ứng dụng và chạy toàn bộ script `ExecutionEdit.Reconciliation*.Tests.ps1`, cùng các script hồi quy Read/Corrections/Undo/UndoPlan/Integrity/UI/Preview/ParentDraft/CrossApp/Schema/MigrationTransaction/DesignedForm/Review/CutLength. Thay các assertion trái quy tắc mới bằng assertions mới tương ứng, không bỏ test vì khó. Mỗi test chạy process PowerShell STA riêng; ghi lỗi baseline khác phạm vi rõ ràng, không báo cả bộ PASS khi còn lỗi.
- [ ] **Step 4:** Từ B3 chạy `php vendor/bin/phpunit` và `node --test tests/JavaScript/*.cjs`; chạy riêng B3ReconciliationE2E và continuous-cut E2E với Playwright/browser khả dụng. Expected 0 lỗi; không tính skipped browser test là đã kiểm chứng. Kiểm tra UI B2 screenshot cho các trạng thái NeedsPrevious/Confirmed/shortage và dữ liệu trước/sau, không dùng chương trình startup thật.
- [ ] **Step 5:** Script đóng gói chỉ lấy allowlist nguồn có manifest, kiểm tra archive không có đường thoát thư mục hoặc môi trường/database/bí mật. Ghi báo cáo lệnh/exit code/ca thực sự chạy, khác biệt schema nếu có, checksum package, cách áp dụng B3 bằng quy trình triển khai hiện có. Không tự chạy migration/deploy trên hệ thống thật. Nếu không có thay đổi schema, ghi rõ không cần SQL mới thay vì tạo migration rỗng.
- [ ] **Step 6:** Commit test/báo cáo/công cụ `test: verify B2 B3 actual cut reconciliation end to end`. Sau đó yêu cầu review toàn nhánh và xử lý phát hiện trước khi tuyên bố hoàn thành; ghi kết quả build/test, không tự merge/push/deploy.

## Tự rà soát kế hoạch và bàn giao

### Các assertion tối thiểu cho người viết test

Các đoạn dưới là assertion bắt buộc trong test của task tương ứng, không phải thay cho việc chạy cả các ca được liệt kê. Biến `$first/$second` là hai token cố định ở Task1; `$snapshot/$request/$result` lấy từ chính fixture/context của task. PHPUnit dùng `CreatesFactoryFlowSchema`, `/api/b3/execute/cut` và error_code cấp đầu như các test hiện có.

```powershell
# Task1: Fixture500mWithTwoRealCuts
Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 350) '100/50 leaves 350'
Assert-EE ((Get-EEScalar "SELECT COUNT(*) FROM B3ThaoTac WHERE TrangThai='ACTIVE'") -eq 2) 'Two real operation records'
# Task2: LastObservation70At330AnchorsAt400
$context=New-EEReconciliationContext
$request=New-EEObject 'ExecutionEditRequest'
Add-EEObservation $request $second 70 0 330
$plan=Invoke-EEReconciliationPlanner $context $request.CutObservations
Assert-EE $plan.Preview.Valid '100/70 is consistent'
$last=$plan.Preview.Rows | Where-Object { $_.Stored.OperationToken -eq $second }
Assert-EE ($last.Proposed.BeforeEnd -eq 400 -and $last.Proposed.AfterEnd -eq 330) 'Reverse and forward agree'
# Task3: FullChainPreservesRequestedScope
Assert-EE ($snapshot.Rows.Count -eq 2 -and $snapshot.ReelChainRows.Count -eq 3) 'Scope and chain are distinct'
Assert-EE ($snapshot.ReelChainRows[2].PlanId -eq 2) 'Later operation belongs to the second plan'
# Task4: ActualCutDoesNotRewritePlanOrOrigin
Assert-EE $result.Success 'Save reconciliation'
Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCanCat FROM KeHoachCatChiTiet WHERE id=61') -eq 50) 'Plan stays 50'
Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCat FROM LichSuCat WHERE KeHoachCatChiTiet_ID=61') -eq 70) 'Actual is 70'
# Task5: ActualStockIsSavedDespiteOverReservation
Assert-EE ($result.NewSnapshot.ReelBalances[70].StockLength -eq 330) 'Physical stock is saved'
Assert-EE ($result.NewSnapshot.ReelBalances[70].Shortage -eq 10) '340 reserved minus 330 actual'
# Task6: Unchanged50MustBeConfirmedBeforeEarlier120
Assert-EE ($grid.Rows[0].Cells['colDoiChieu'].Value -eq 'Cần kiểm tra lần trước') 'Needs prior confirmation'
# Task9: StaleB3SessionCannotUseReconciledStock
Assert-EE ($stale.error_code -eq 'SOURCE_STATE_CHANGED') 'Old version is rejected'
```

```php
// Task7: test_client_cannot_override_canonical_reel_parameters
$response->assertStatus(422)->assertJsonPath('error_code', 'REEL_PARAMETERS_READ_ONLY');
$this->assertSame(0, DB::table('LichSuCat')->count());
// Task8: test_completed_80_still_fulfils_planned_100
$this->assertSame(100, $row['planned_length']);
$this->assertSame(80, $row['actual_length']);
$this->assertTrue($row['completed']);
```

```javascript
// Task8: after scanning canonical metadata, inspect real rendered DOM and captured request
assert.equal(await page.locator('#b3-end-value-input').count(), 0);
assert.equal(await page.locator('#b3-direction-select').count(), 0);
assert.equal(Object.hasOwn(cutPayload, 'end_value'), false);
assert.equal(Object.hasOwn(cutPayload, 'direction'), false);
```

Trình tự viết test ở mỗi task: tạo test có tên/assertion cụ thể → chạy và ghi FAIL đúng hành vi chưa có → triển khai → chạy lại PASS → commit. Các bước của task có mô tả nhiều ca là tập assertions của cùng deliverable; không gộp thay đổi nghiệp vụ không liên quan vào đó.

Phạm vi phụ thuộc liên tiếp, không phải hai dự án độc lập: cùng quan sát, lịch sử hiệu lực, revision và số dư. Thứ tự Task1→2→3→4→5→6→7→8→9 giúp từng phần có kiểm thử trước khi nối toàn bộ.

| Phần thiết kế | Task thực hiện |
| --- | --- |
| §1–5: kế hoạch/thực tế, phạm vi, ZIP, hoàn tác giữ nguyên | 1, 2, 4, 6, 7 |
| §6–7: bản nháp, xác nhận nguyên giá trị, toán ngược/xuôi, ranh giới, HUY/liên kế hoạch | 2, 3, 4, 6 |
| §8: tồn/đặt trước/tiến độ | 5, 7, 8, 9 |
| §9: B3 canonical, cuộn mới0→L, hiển thị và phiên cũ | 1, 7, 8, 9 |
| §10: ghi nguyên tử, fingerprint, audit cũ/mới, quyền và khóa | 3, 4, 5, 9 |
| §11: ba ví dụ và 14 ca bổ sung | 2–9, hồi quy cuối Task9 |
| §12: các lựa chọn bổ sung đã duyệt | 2–8 |

Đã tự rà soát: mỗi Review Focus có test sở hữu; kiểu/tên thuộc hợp đồng dùng chung xuyên suốt; không yêu cầu đổi nguồn lịch sử, quyền mới, B3 nhập thực tế hoặc tự mở lại HUY. Không có bước triển khai hệ thống thật.

Trạng thái: kế hoạch chờ người dùng xem và chọn phương thức thực hiện. Đề xuất **thực hiện trực tiếp trong phiên này**, sau đó có review độc lập toàn nhánh, vì các task phụ thuộc cùng bộ hợp đồng và chuỗi lịch sử; giảm chi phí bàn giao từng task. Phương án thay thế là tác nhân triển khai và tác nhân rà soát riêng theo từng task. Chưa đánh dấu bước triển khai nào là đã thực hiện.
