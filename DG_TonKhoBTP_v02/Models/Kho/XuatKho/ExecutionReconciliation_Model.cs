using System;
using System.Collections.Generic;
namespace DG_TonKhoBTP_v02.Models.Kho.XuatKho
{
    internal sealed class ExecutionCutObservation
    {
        public string OperationToken { get; set; } = "";
        public int ActualLength { get; set; }
        public int AfterStart { get; set; }
        public int AfterEnd { get; set; }
        public int CutDirection { get; set; }
        public bool Confirmed { get; set; }
        public bool ConfirmNumberingChange { get; set; }
        public string Note { get; set; } = "";
        public ExecutionCutObservation Copy() => (ExecutionCutObservation)MemberwiseClone();
    }
    internal enum ExecutionReconciliationState { Unreviewed, Confirmed, NeedsPrevious, Recalculated }
    internal sealed class ExecutionReelBalance
    {
        public long ReelId { get; set; }
        public long StockLength { get; set; }
        public long ReservedLength { get; set; }
        public long Shortage => Math.Max(0, ReservedLength - StockLength);
    }
    internal sealed class ExecutionCutComparison
    {
        public ExecutionDetailRow Stored { get; set; } = null!;
        public ExecutionDetailRow Proposed { get; set; } = null!;
        public ExecutionReconciliationState State { get; set; }
        public ExecutionCutObservation? Observation { get; set; }
        public string PreviousOperationToken { get; set; } = "";
        public string Message { get; set; } = "";
    }
    internal sealed class ExecutionNumberingBoundary
    {
        public string NextOperationToken { get; set; } = "";
        public int BeforeStart { get; set; }
        public int BeforeEnd { get; set; }
        public int AfterStart { get; set; }
        public int AfterEnd { get; set; }
    }
    internal sealed class ExecutionReconciliationPreview
    {
        public List<ExecutionCutComparison> Rows { get; set; } = new List<ExecutionCutComparison>();
        public Dictionary<string, string> ErrorsByKey { get; set; } = new Dictionary<string, string>();
        public Dictionary<long, ExecutionReelBalance> ReelBalances { get; set; } = new Dictionary<long, ExecutionReelBalance>();
        public bool Valid => ErrorsByKey.Count == 0;
    }
}
