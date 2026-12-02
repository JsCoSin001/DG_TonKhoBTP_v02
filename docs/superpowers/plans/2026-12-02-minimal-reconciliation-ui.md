# Minimal reconciliation UI implementation plan

> **For agentic workers:** Use superpowers:executing-plans inline. This side conversation prohibits sub-agents.

**Goal:** Keep one new reconciliation button and reuse existing fields, notification and Save dialog.

**Architecture:** Limit changes to the B2 form partials and form regression tests. Keep the reconciliation planner, transactions, database schema and B3 unchanged.

**Tech Stack:** C# 8, .NET Framework 4.8 WinForms, SQLite fixture tests driven by PowerShell STA.

**Spec:** User-approved workflow in this conversation: keep `btnXacNhanDoiChieu`; remove previous-cut button, numbering checkbox, preview textbox and their wrapper; select historical cuts in the grid; ask about genuine numbering changes only when needed; show concise status in `lblTacDong` and full before/after impacts in Save confirmation.

## Global constraints

- Work on `codex/actual-cut-reconciliation-update`; commit locally; do not push.
- Preserve confirmed observations and raw inputs across manual row selection.
- Preserve planned metres and Done status when actual metres change.
- No writes to the user's production database; tests use temporary databases.
- Cancel confirmation keeps the draft and does not write.

## Review focus

- A physical length mismatch must require earlier observations, never be waived by a numbering confirmation.
- Consent to a numbering change must be invalidated by editing measurements or reloading data.
- A Save failure or stale-data message must remain visible after editor rebinding.
- Stock shortages must remain visible while allowing actual measurements to save.
- Existing fields and Save must remain accessible at 150% scale.

### Task 1: Simplify controls without losing reconciliation feedback

**Files:**
- Modify: `DG_TonKhoBTP_v02/UI/NghiepVuKhac/Kho/XuatKho/Frm_ChiTietThucHienKeHoach.Reconciliation.cs`
- Modify: `DG_TonKhoBTP_v02/UI/NghiepVuKhac/Kho/XuatKho/Frm_ChiTietThucHienKeHoach.Execution.cs`
- Test: `tests/ExecutionEdit.ReconciliationUI.Tests.ps1`
- Test: `tests/ExecutionEdit.CutLength.Tests.ps1`
- Create: `tests/ExecutionEdit.NumberingUI.Tests.ps1`

- [x] Add failing form tests for removed controls; manual backwards selection for 100/70, 120/50, 120/70; status and complete Save summary; cancellation and numbering confirmation.
- [x] Run tests against current build and observe the expected failures.
- [x] Remove the three controls and wrapper; compact the layout; implement conditional numbering prompt using planner boundaries; reuse notification and Save summary.
- [x] Build and run all ExecutionEdit fixture scripts except the production database script, plus configuration/package tests. Inspect screenshots and review the diff.
- [x] Commit only the approved B2 changes and tests locally; confirm clean worktree and no push.

## Verification

- RED: `ExecutionEdit.ReconciliationUI.Tests.ps1` failed because the previous-cut control still existed; `ExecutionEdit.NumberingUI.Tests.ps1` failed because no conditional numbering dialog opened.
- GREEN: Debug AnyCPU MSBuild succeeded. All 23 `ExecutionEdit*.Tests.ps1` fixture scripts passed; the production database script was excluded.
- Additional checks: configuration tests (8 passed), B3 package verification passed; no B3 source or schema changes.
- Reviewed form screenshots for confirmed, needs-previous, shortage and 150% scale states. Reviewed the source/test diff inline, without sub-agents.
- Logs and screenshots are under the ignored `artifacts/minimal-reconciliation-ui` and `artifacts/cut-reconciliation` directories.
