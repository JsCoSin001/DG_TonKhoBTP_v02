# Automatic reconciliation inputs implementation plan

> **For agentic workers:** Use superpowers:executing-plans inline. Sub-agents are prohibited in this side conversation.

**Goal:** Remove the per-cut confirmation button and validate actual measurements directly from the existing editor.

**Architecture:** Keep per-operation raw input drafts in the B2 form. Convert valid changed inputs into observations automatically and run the existing chain planner. Preview same-length numbering boundaries without granting write consent; ask about those boundaries only in the Save flow after a fresh database preview. Preserve the existing atomic save service and B3 behavior.

**Tech Stack:** C# 8, .NET Framework 4.8 WinForms, PowerShell STA fixture tests, SQLite.

**Spec:** The user approved the preceding conversation proposal: automatic validation as measurements change, drafts survive selection, errors block Save, valid measurements plus a reason allow Save, fresh validation and the impact dialog precede database writes. Untouched cuts use stored lengths and may inherit recalculated markers. Special numbering/direction consent remains required.

## Global constraints

- Branch: `codex/actual-cut-reconciliation-update`; local commit only, no push.
- Preserve the pre-existing uncommitted csproj metadata change; do not include it in this commit.
- No new visible controls, no B3/schema/domain-planner changes, no production database writes.
- Keep planned lengths and completed status independent of actual metres.
- Invalid temporary input must not reuse a previous valid observation or disappear on selection.
- Selecting an untouched row does not make its displayed values a measured constraint.

## Review focus

- A later unchanged cut length with changed remaining markers must still detect an earlier discrepancy.
- Temporary blank, fractional and overflowing inputs block the entire batch, even when another row is valid.
- Numbering consent cannot waive consumption mismatches or be reused after cancellation/edit/reload.
- Fresh database conflicts retain the complete draft; reload revalidates it without writing.
- Returning all measurements to stored values must leave no phantom pending save.

### Task 1: Automatic observations and Save-time numbering consent

**Files:**
- Modify: `DG_TonKhoBTP_v02/UI/NghiepVuKhac/Kho/XuatKho/Frm_ChiTietThucHienKeHoach.Reconciliation.cs`
- Modify: `DG_TonKhoBTP_v02/UI/NghiepVuKhac/Kho/XuatKho/Frm_ChiTietThucHienKeHoach.Execution.cs`
- Modify: `DG_TonKhoBTP_v02/UI/NghiepVuKhac/Kho/XuatKho/Frm_ChiTietThucHienKeHoach.CutLength.cs`
- Tests: `tests/ExecutionEdit.ReconciliationUI.Tests.ps1`, `tests/ExecutionEdit.NumberingUI.Tests.ps1`, `tests/ExecutionEdit.CutLength.Tests.ps1`, `tests/ExecutionEdit.DesignedForm.Tests.ps1`, `tests/ExecutionEdit.UI.Tests.ps1`

**Interfaces:** Keep `BuildRequest()` free of numbering write consent. A separate preview request may temporarily acknowledge planner-proven numbering boundaries. `SaveAsync()` must ask for explicit consent before that request reaches `ExecutionEdit_DB.Save`.

- [x] Update form regressions for absent confirmation button, automatic validation, all three 500 m scenarios, invalid/reverted inputs, selection/reload, and Save-only numbering dialogs.
- [x] Run the updated tests against the current executable and observe expected failures.
- [x] Remove the button; rebuild observations from changed raw inputs; reuse notification and grid state; move numbering consent into Save after the fresh preview.
- [x] Build and run all ExecutionEdit fixture tests except the production database script; review form screenshots and the diff.
- [x] Commit only this scope locally and verify branch state without pushing.

## Execution ledger

Base: `76eea73`.

Ruling: use the already-authorized worktree/branch and self-review without sub-agents. The approved design is recorded above; no further approval is needed.

Ruling: same-length numbering uses a provisional preview only. Raw UI values remain the source of the next Save attempt; no persistent consent is cached in the draft.

RED: reconciliation form test failed because the button still existed; numbering test failed because direct inputs could not produce a valid preview; cut-length form test failed because edits were not automatically replayed.

GREEN: Debug AnyCPU build succeeded. Targeted form tests passed: three stock results (330, 330, 310), backwards/cross-plan edits, temporary invalid inputs and reverts, stale Save/reload, same-length numbering with Save-only consent and both cancellation paths.

Reviewed the 100% and 150% screenshots: no added confirmation controls; measurement fields, reason and Save remain accessible.

Final verification: all 23 ExecutionEdit fixture scripts passed, with zero failures; the production database script was excluded. The 8 DB configuration checks also passed. Logs are in the ignored `artifacts/automatic-reconciliation` directory.

Self-review: automatic observations are rebuilt from raw inputs; untouched rows remain unconstrained; invalid raw input blocks a valid batch; ordinary requests never grant numbering consent; the Save path obtains fresh database validation, explicit numbering consent if needed, and the full impact confirmation before the existing atomic writer. No B3 or schema files changed. Existing uncommitted csproj metadata remains separate.
