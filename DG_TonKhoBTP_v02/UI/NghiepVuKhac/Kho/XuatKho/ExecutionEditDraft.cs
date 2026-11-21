using DG_TonKhoBTP_v02.Models.Kho.XuatKho;
using System;
using System.Collections.Generic;
using System.Linq;

namespace DG_TonKhoBTP_v02.UI.NghiepVuKhac.Kho.XuatKho
{
    internal sealed class ExecutionEditDraft
    {
        public ExecutionDetailSnapshot Baseline { get; }
        private readonly Dictionary<string, ExecutionRowEdit> _rows = new Dictionary<string, ExecutionRowEdit>();
        private readonly Dictionary<long, ReelMarkerEdit> _reels = new Dictionary<long, ReelMarkerEdit>();
        private readonly Dictionary<string, ExecutionCutObservation> _observations = new Dictionary<string, ExecutionCutObservation>();
        public IReadOnlyDictionary<string, ExecutionCutObservation> Observations => _observations;
        public bool HasObservations => _observations.Count != 0;
        public IReadOnlyDictionary<string, ExecutionRowEdit> RowEdits => _rows;
        public IReadOnlyDictionary<long, ReelMarkerEdit> ReelEdits => _reels;
        public bool HasChanges => _rows.Count != 0 || _reels.Count != 0 || _observations.Values.Any(ObservationChangesData);
        private bool ObservationChangesData(ExecutionCutObservation o)
        {
            var r = Baseline.ReelChainRows.Concat(Baseline.Rows).First(x => x.OperationToken == o.OperationToken);
            return r.ActualCutLength != o.ActualLength || r.AfterStart != o.AfterStart || r.AfterEnd != o.AfterEnd || r.CutDirection != o.CutDirection;
        }
        public void SetObservation(ExecutionCutObservation observation)
        {
            var row = Baseline.ReelChainRows.Concat(Baseline.Rows).FirstOrDefault(x => x.OperationToken == observation.OperationToken && x.Done && x.Kind == "CUT");
            if (row == null || row.PlanStatus != "ACTIVE") throw new InvalidOperationException("Lần cắt không thuộc chuỗi có thể đối chiếu.");
            _observations[observation.OperationToken] = observation.Copy();
        }
        public void RemoveObservation(string token) => _observations.Remove(token);
        public ExecutionEditDraft(ExecutionDetailSnapshot baseline) { Baseline = baseline; }
        public void SetRowEdit(ExecutionRowEdit edit)
        {
            var row = Baseline.Rows.SingleOrDefault(x => x.Done && x.OperationToken.Length != 0 && x.OperationToken == edit.OperationToken);
            if (row == null) throw new InvalidOperationException("Không thể tạo lần thực hiện mới tại B2.");
            if (!edit.Undo && edit.NewPerformerUsername == row.PerformerUsername) _rows.Remove(edit.OperationToken);
            else _rows[edit.OperationToken] = Copy(edit);
        }
        public void SetReelEdit(ReelMarkerEdit edit)
        {
            if (!Baseline.Reels.TryGetValue(edit.ReelId, out var reel)) throw new InvalidOperationException("Cuộn không thuộc phạm vi đang xem.");
            if (edit.NewEnd == reel.End && edit.NewDirection == reel.Direction) _reels.Remove(edit.ReelId);
            else _reels[edit.ReelId] = Copy(edit);
        }
        public ExecutionEditRequest BuildRequest(Guid changeId) => new ExecutionEditRequest {
            ChangeId = changeId, Query = Baseline.Query, ExpectedVersions = new Dictionary<string, long>(Baseline.Versions),
            RowEdits = _rows.Values.Select(Copy).ToList(), ReelEdits = _reels.Values.Select(Copy).ToList(), CutObservations = _observations.Values.Select(x => x.Copy()).ToList() };
        public void Reset() { _rows.Clear(); _reels.Clear(); _observations.Clear(); }
        private static ExecutionRowEdit Copy(ExecutionRowEdit e) => new ExecutionRowEdit {
            OperationToken = e.OperationToken, NewPerformerUsername = e.NewPerformerUsername, Undo = e.Undo, Reason = e.Reason, Note = e.Note };
        private static ReelMarkerEdit Copy(ReelMarkerEdit e) => new ReelMarkerEdit {
            ReelId = e.ReelId, NewEnd = e.NewEnd, NewDirection = e.NewDirection, Reason = e.Reason, Note = e.Note };
    }
}
