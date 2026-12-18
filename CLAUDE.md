# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

`DG_TonKhoBTP_v02` is a Vietnamese-language Windows desktop app (WinForms, .NET Framework 4.8, C# 8 with `<Nullable>enable`) for semi-finished-goods (BTP) production and inventory management: production-step forms (bện, bọc, chiều xạ, kéo rút…), planning (kế hoạch / cắt dây), stock (tồn kho, nhập/xuất kho), accounting and scrap. Data lives in a single SQLite file accessed with `System.Data.SQLite` (no ORM in practice). Code identifiers, UI text, comments, docs and commit-adjacent docs are largely Vietnamese; keep that convention.

Solution: `DG_TonKhoBTP_v02.sln` → one project `DG_TonKhoBTP_v02/DG_TonKhoBTP_v02.csproj` (old-style csproj, NuGet via `packages.config`, restored into the root `packages/` folder).

## Build and run

Windows only; there is no `msbuild` on the Git Bash PATH, so use Visual Studio or a Developer PowerShell.

```powershell
msbuild DG_TonKhoBTP_v02.sln /p:Configuration=Debug /restore   # or: nuget restore, then msbuild
```

Output: `DG_TonKhoBTP_v02/bin/Debug/DG_TonKhoBTP_v02.exe`. Only one instance may run (named mutex in `Program.cs`).

The DB path comes from user setting `Settings.URL` (`App.config` → `MainForm._URL`), passed to `DatabaseHelper.SetDatabasePath` and `DatabasehelperVer01.SetDatabasePath` in the `MainForm` constructor. **The configured path points outside the workspace (a production DB). Never run the app or tests against it; use a copy.** `database/QLSX_v02.db` and `database/RC01_TEST/*.db` are data files, never commit DBs or overwrite them.

There is no linter and no unit-test project.

## Tests

Tests are PowerShell/Python scripts in `tests/` that load the **built** `DG_TonKhoBTP_v02.exe` by reflection (`[Reflection.Assembly]::LoadFrom`) and call `internal`/`public static` DB-layer methods and forms against throwaway SQLite fixtures. Build Debug first. Requirements: Windows PowerShell 5.1 x64, Python 3, PHP with SQLite (the `ExecutionEdit.*` cross-app tests use `tests/fixtures/execution-edit/b3-bridge.php`).

```powershell
# one test script (most take -TestAssemblyPath; ExecutionEdit.* default to ../DG_TonKhoBTP_v02/bin/Debug/DG_TonKhoBTP_v02.exe)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\ExecutionEdit.Undo.Tests.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\B1B5.Stock.Tests.ps1 -TestAssemblyPath .\DG_TonKhoBTP_v02\bin\Debug\DG_TonKhoBTP_v02.exe

# SQL / migration checks
py -3 tests/test_rc01_sql.py
py -3 tests/verify_real_snapshot.py database/RC01_TEST/real-b4-test.db

# full QA run (builds from source into a NEW report dir, runs everything in separate processes)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\Run-B1B5-QA.ps1 -SourceRoot . -ReportDir .\QA_REPORT_RECHECK -ConfirmIsolated
```

Fixtures: `tests/ExecutionEdit.TestSupport.ps1` builds a temp DB from `tests/fixtures/execution-edit/base-schema.sql` + `seed.sql`, then applies the migrations below in order. Tests have no framework runner: a script passes if it exits 0 / prints `PASS`, and fails by throwing.

## Architecture

**Layering (by folder under `DG_TonKhoBTP_v02/`)**
- `UI/` — UserControls and Forms. `MainForm` hosts one `UC_*` at a time in `pnShow` (menu buttons → `ShowUI`). Feature screens live in `UI/NghiepVuKhac/{KeHoach,Kho,KeToan,SanXuat}`; per-production-step screens in `UI/CD_*` (công đoạn), `UI/ThanhPhamCD`, `UI/TTChungPhienLamViec`.
- `Database/` — static data-access classes, one family per domain (`Kho/{NhapKho,TonKho,XuatKho}`, `SanXuat`, `KeToan`, `User`, plus `DB_KeHoach`, `DB_KiemKe`…). All SQL is hand-written. **Always open connections through `DB_Base.OpenConnection()`** (enables `PRAGMA foreign_keys = ON`) rather than `new SQLiteConnection`. `DatabaseHelper` / `DatabasehelperVer01` / `DlBenModel` are older helpers that each keep their own path; the path is set in several places, so keep them in sync.
- `Models/` — POCOs (`[Table]`/`[Column]` attributes), `Models/Kho/...` mirrors `Database/Kho/...`.
- `Helper/` — validators, Excel/PDF/QR helpers (`ClosedXML`, `QRCoder`, `PdfiumViewer`), `NvlNhapTayPolicy`, `ReportHelper`.
- `Printer/`, `DL_Ben/` — label/printing and cable-lay (Ben) specifics.

**Form submission pipeline (production steps).** `UC_SubmitForm` collects data from every child control implementing `IFormSection` (`Core/Interfaces.cs`), `FormSnapshotBuilder` merges sections into a `FormSnapshot` (`SectionMerger`, `ProviderAggregator`, `ISectionProvider`), stored in `StateStore.CurrentSnapshot`, then persisted by `Database/Actions/SubmitForm_DB` / `Database/SanXuat/SubmitForm_DB`. "Lưu tạm" (draft save) goes through `IDraftFormSection.GetDraftData()` and `LuuTam_DB` **without** the official validation (`LuuTamValidator`, `LuuTamBomValidator`). `ControlCleaner` resets inputs after save. `UC_Edit` / `IDataReceiver.LoadData` reload saved records for editing.

**Inventory model (B1–B5).** Stock for a cable/wire lot is tracked as five figures in this order: source / stored (lưu kho) / total / reserved (đặt trước) / available (khả dụng), computed in `Database/Kho/TonKho/BC_TonKho_DB` and `TonKhoExcelReport_DB`; the UI table, detail view and Excel export must agree for the same filter. Cut-plan execution (`Database/Kho/XuatKho/ExecutionEdit_DB.*`, partial class split by concern: Save, Preview, Undo, Export, Print, CutLength) edits executions after the fact with an audit trail (`ExecutionEditAudit`) and an undo planner (`ExecutionUndoPlanner`). B4 = confirming warehouse export on `LichSuCat` / `LichSuLayCuon` (columns `FlgXuatKho, NguoiXacNhanXuat, ThoiGianXuatKho, GhiChuXuatKho`; `DB_Base.RequireExportSchema` throws unless all 8 columns exist). B3 drafts do not affect stock until saved; B4 uses the *saved* length, not the draft. Specs are in `docs/superpowers/specs/` (e.g. `2026-12-11-b1-b5-design.md`, `2026-10-26-b2-b3-execution-edit-design.md`) and are the source of truth for business rules.

**Schema changes are SQL migration scripts**, not code-first. Apply to a *copy* of a DB, in this order: `database/Migration_B2B3_ExecutionEdit_20261026.sql` → `database/Migration_B4_20261208.sql` (manages its own transaction; check schema with `database/KIEM_TRA_SCHEMA_B4.sql` first: 0/8 columns → apply, 1–7/8 → stop and diagnose, 8/8 → verify). Others: `Migration_PheLieu_20260828.sql`, `database/migrations/2026-11-10_product_search_rules.sql`. Dumps named `DG_v2_*.sql` are old schema exports.

## Repo conventions and hazards

- `QA_REPORT_FINAL/`, `docs/verification/`, root `build-*.log`, `README_RC01.md`, `OVERLAY_FILES.tsv`, `PACKAGE_SHA256.tsv` are QA evidence and delivery-package artifacts (RC01 overlay), not source. Do not edit them or treat them as current behaviour; `docs/verification/b1-b5/acceptance.md` is the acceptance procedure.
- Never commit `.db` files, `bin/`, `obj/`, `.vs/`.
- When editing `.Designer.cs` / `.resx`, expect Visual Studio to regenerate them; keep manual edits minimal and consistent with the designer's format. Source files are UTF-8 with BOM; preserve encoding so Vietnamese text is not corrupted.
- Design specs and plans live in `docs/superpowers/{specs,plans}`.
