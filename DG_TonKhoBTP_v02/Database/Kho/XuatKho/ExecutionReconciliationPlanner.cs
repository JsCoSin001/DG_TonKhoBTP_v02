using DG_TonKhoBTP_v02.Models.Kho.XuatKho;
using System;
using System.Collections.Generic;
using System.Linq;

namespace DG_TonKhoBTP_v02.Database.Kho.XuatKho
{
    internal sealed class ExecutionReconciliationPlan
    {
        public CutLengthPlan Cuts { get; } = new CutLengthPlan();
        public ExecutionReconciliationPreview Preview { get; } = new ExecutionReconciliationPreview();
        public List<ExecutionNumberingBoundary> Boundaries { get; } = new List<ExecutionNumberingBoundary>();
    }

    internal static class ExecutionReconciliationPlanner
    {
        public static ExecutionReconciliationPlan Build(ExecutionUndoContext context, IReadOnlyCollection<ExecutionCutObservation> observations)
        {
            var result = new ExecutionReconciliationPlan();
            try
            {
                if (observations.Select(x => x.OperationToken).Distinct().Count() != observations.Count)
                    throw new ExecutionEditException("observations", "Một lần cắt chỉ có một quan sát thực tế.");
                var byToken = observations.ToDictionary(x => x.OperationToken);
                var selected = context.Operations.Where(x => x.Kind == "CUT" && x.ReelId.HasValue && byToken.ContainsKey(x.Token)).ToList();
                if (selected.Count != observations.Count)
                    throw new ExecutionEditException("observations", "Không tìm thấy lần cắt cần đối chiếu trên cuộn đang xem.");
                foreach (long reelId in selected.Select(x => x.ReelId!.Value).Distinct())
                    ReconcileReel(context, byToken, reelId, result);
            }
            catch (ExecutionEditException ex) { result.Preview.ErrorsByKey[ex.Key] = ex.Message; }
            catch (OverflowException) { result.Preview.ErrorsByKey["markers"] = "Mốc hoặc chiều dài vượt giới hạn cho phép."; }
            return result;
        }

        private static void ReconcileReel(ExecutionUndoContext context, Dictionary<string, ExecutionCutObservation> observations,
            long reelId, ExecutionReconciliationPlan result)
        {
            var chain = context.Operations.Where(x => x.Kind == "CUT" && x.ReelId == reelId).OrderBy(x => x.Sequence).ToList();
            if (!context.SourceLengths.TryGetValue(reelId, out long sourceLength) || sourceLength <= 0)
                throw new ExecutionEditException("REEL:" + reelId, "Thiếu chiều dài nguồn có kiểm chứng của cuộn.");
            if (context.LiveCuts.Values.Where(x => ExecutionEditAudit.Number(x, "TonCuonLe_ID") == reelId)
                .Any(h => !chain.Any(o => o.HistoryId == ExecutionEditAudit.Number(h, "id"))))
                throw new ExecutionEditException("REEL:" + reelId, "Cuộn có lịch sử thiếu sổ thao tác.");
            CutMarkers previous = default, oldPrevious = default;
            string lastNote = "";
            for (int i = 0; i < chain.Count; i++)
            {
                var op = chain[i];
                var original = ExecutionEditAudit.Object(op.After, "history");
                if (original == null || !context.LiveCuts.TryGetValue(op.HistoryId, out var live) ||
                    original.Keys.Any(k => k != "NguoiThucHien" && !ExecutionUndoPlanner.Same(original, live, k)))
                    throw new ExecutionEditException(op.Token, "Lịch sử cắt không khớp sổ thao tác và dữ liệu điều chỉnh.");
                var stored = context.ChainRows.Concat(context.Snapshot.Rows).FirstOrDefault(x => x.OperationToken == op.Token)
                    ?? throw new ExecutionEditException(op.Token, "Thiếu dòng lịch sử để đối chiếu.");
                var oldBeforeCut = CutMarkers.Read(live, "Truoc");
                var oldBeforeState = ExecutionEditAudit.Object(op.Before, "reel");
                CutMarkers oldPhysical;
                if (oldBeforeState != null) oldPhysical = CutMarkers.Read(oldBeforeState);
                else if (i == 0 && context.InitialConversionMarkers.TryGetValue(reelId, out var initial))
                    oldPhysical = new CutMarkers(initial.Start, initial.End);
                else throw new ExecutionEditException(op.Token, "Thiếu ranh giới gốc trước chuyển cuộn chẵn.");
                var oldAfterState = ExecutionEditAudit.Object(op.After, "reel")
                    ?? throw new ExecutionEditException(op.Token, "Thiếu mốc cuộn sau cắt.");
                var oldAfter = CutMarkers.Read(oldAfterState);
                var physical = i == 0 ? oldPhysical : CutMarkers.Replay(oldPrevious, oldPhysical, previous, op.Token);
                if (i == 0 && physical.Length != sourceLength)
                    throw new ExecutionEditException(op.Token, "Chiều dài đầu chuỗi không khớp nguồn gốc của cuộn.");
                var beforeCut = ExecutionEdit_DB.ReplayCutNumbering(oldPhysical, oldBeforeCut, physical, op.Token);
                observations.TryGetValue(op.Token, out var observation);
                int length = observation?.ActualLength ?? checked((int)ExecutionEditAudit.Number(live, "ChieuDaiCat"));
                var proposed = stored.Copy();
                var comparison = new ExecutionCutComparison { Stored = stored.Copy(), Proposed = proposed,
                    Observation = observation?.Copy(), PreviousOperationToken = i == 0 ? "" : chain[i - 1].Token };
                result.Preview.Rows.Add(comparison);
                CutMarkers remaining;
                if (observation != null)
                {
                    if (!observation.Confirmed || length <= 0 || observation.AfterStart < 0 || observation.AfterEnd < 0 ||
                        (observation.CutDirection != 1 && observation.CutDirection != -1))
                        throw new ExecutionEditException(op.Token, "Xác nhận chiều dài dương, mốc không âm và chiều cắt hợp lệ.");
                    remaining = new CutMarkers(observation.AfterStart, observation.AfterEnd);
                    var oriented = remaining.Length == 0 ? remaining : remaining.InDirection(observation.CutDirection);
                    var inferred = new CutMarkers(oriented.Start, checked((int)((long)oriented.End + (long)observation.CutDirection * length)));
                    if (inferred.Start < 0 || inferred.End < 0)
                        throw new ExecutionEditException(op.Token, "Mốc trước cắt suy ra không được âm.");
                    if (!beforeCut.Equals(inferred))
                    {
                        if (beforeCut.Length == inferred.Length && observation.ConfirmNumberingChange)
                        {
                            result.Boundaries.Add(new ExecutionNumberingBoundary { NextOperationToken = op.Token,
                                BeforeStart = beforeCut.Start, BeforeEnd = beforeCut.End, AfterStart = inferred.Start, AfterEnd = inferred.End });
                        }
                        else
                        {
                            string key = i == 0 ? op.Token : chain[i - 1].Token;
                            string message = beforeCut.Length == inferred.Length
                                ? "Mốc/chiều khác hệ thống. Xác nhận đổi mốc tại ranh giới này hoặc kiểm tra lần trước."
                                : "Cần kiểm tra lần trước: mốc đang ghi " + beforeCut + ", mốc thực tế suy ra " + inferred + ".";
                            result.Preview.ErrorsByKey[key] = message;
                            var prior = result.Preview.Rows.FirstOrDefault(x => x.Stored.OperationToken == key);
                            if (prior != null) { prior.State = ExecutionReconciliationState.NeedsPrevious; prior.Message = message; }
                            comparison.Message = message;
                        }
                    }
                    beforeCut = inferred;
                    comparison.State = comparison.State == ExecutionReconciliationState.NeedsPrevious
                        ? comparison.State : ExecutionReconciliationState.Confirmed;
                    lastNote = observation.Note;
                }
                else
                {
                    if (!beforeCut.TryCut(length, out var afterCut) || !oldBeforeCut.TryCut(checked((int)ExecutionEditAudit.Number(live, "ChieuDaiCat")), out var originalAfter))
                        throw new ExecutionEditException(op.Token, "Chiều dài cắt vượt tồn hoặc mốc gốc không hợp lệ.");
                    remaining = CutMarkers.Replay(originalAfter, oldAfter, afterCut, op.Token);
                }
                if (!beforeCut.TryCut(length, out var calculated) ||
                    (!calculated.Equals(remaining) && !calculated.Swap().Equals(remaining)))
                    throw new ExecutionEditException(op.Token, "Chiều dài và mốc thực tế không khớp nhau.");
                proposed.ActualCutLength = length;
                proposed.BeforeStart = beforeCut.Start; proposed.BeforeEnd = beforeCut.End;
                proposed.CutStart = beforeCut.End; proposed.CutEnd = calculated.End;
                proposed.AfterStart = remaining.Start; proposed.AfterEnd = remaining.End;
                proposed.CutDirection = beforeCut.Direction;
                var history = new Dictionary<string, object>(live) {
                    ["ChieuDaiCat"] = length, ["SoDauTruoc"] = beforeCut.Start, ["SoCuoiTruoc"] = beforeCut.End,
                    ["SoDauCat"] = beforeCut.End, ["SoCuoiCat"] = calculated.End,
                    ["SoDauSau"] = remaining.Start, ["SoCuoiSau"] = remaining.End, ["HeSoChieu"] = beforeCut.Direction,
                    ["DieuChinhThongSo"] = ExecutionEdit_DB.DescribeNumberingChange(physical, beforeCut)!
                };
                var before = new Dictionary<string, object>(op.Before);
                if (oldBeforeState != null) before["reel"] = ExecutionEdit_DB.ReelWithMarkers(oldBeforeState, physical);
                var after = new Dictionary<string, object>(op.After) {
                    ["history"] = history, ["reel"] = ExecutionEdit_DB.ReelWithMarkers(oldAfterState, remaining)
                };
                bool changed = history.Keys.Any(k => !ExecutionUndoPlanner.Same(history, live, k)) ||
                    ExecutionEditAudit.Json(before) != ExecutionEditAudit.Json(op.Before);
                if (changed)
                {
                    if (stored.PlanStatus != "ACTIVE")
                        throw new ExecutionEditException(op.Token, "Kế hoạch " + stored.PlanCode + " đã hủy hoặc không cho sửa; không lưu một phần chuỗi.");
                    result.Cuts.Cuts.Add(new CorrectedCut { Operation = op, Before = before, After = after, History = history,
                        BeforeCut = beforeCut, Remaining = remaining, Note = lastNote });
                    if (observation == null && comparison.State != ExecutionReconciliationState.NeedsPrevious)
                        comparison.State = ExecutionReconciliationState.Recalculated;
                }
                oldPrevious = ExecutionEdit_DB.ReplayMarkerEvents(context, op, oldAfter);
                previous = ExecutionEdit_DB.ReplayMarkerEvents(context, op, remaining);
            }
            if (!context.CurrentReels.TryGetValue(reelId, out var stock) || !CutMarkers.Read(stock).Equals(oldPrevious))
                throw new ExecutionEditException("REEL:" + reelId, "Mốc tồn không khớp lịch sử hiệu lực của cuộn.");
            result.Cuts.Remaining.Add(reelId, previous);
            result.Preview.ReelBalances[reelId] = new ExecutionReelBalance { ReelId = reelId, StockLength = previous.Length };
        }
    }
}
