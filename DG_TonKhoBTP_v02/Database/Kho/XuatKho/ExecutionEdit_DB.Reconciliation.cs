using DG_TonKhoBTP_v02.Models.Kho.XuatKho;
using System;
using System.Data;
using System.Data.SQLite;
using System.Linq;

namespace DG_TonKhoBTP_v02.Database.Kho.XuatKho
{
    internal static partial class ExecutionEdit_DB
    {
        private const string ActualCutReason = "CUT_ACTUAL";

        private static void LoadReconciliationChain(SQLiteConnection conn, SQLiteTransaction tx, ExecutionUndoContext context)
        {
            foreach (var op in context.Operations.Where(x => x.Kind == "CUT" && x.ReelId.HasValue).OrderBy(x => x.Sequence))
            {
                if (!context.LiveCuts.TryGetValue(op.HistoryId, out var h)) continue;
                var metadata = Table(conn, tx, @"SELECT k.id AS PlanId,k.MaKeHoach,k.TrangThai,n.id AS GroupId,
                    c.id AS DetailId,c.ChieuDaiCanCat,p.MaBin AS SourceLabel FROM KeHoachCatChiTiet c
                    JOIN KeHoachCatNhom n ON n.id=c.KeHoachCatNhom_ID JOIN KeHoachHang i ON i.id=n.KeHoachHang_ID
                    JOIN KeHoach k ON k.id=i.KeHoach_ID JOIN TTCuonDay d ON d.id=@source
                    JOIN TTNhapKhoTP nh ON nh.id=d.ThongTinNhapKho_ID JOIN TTThanhPham p ON p.id=nh.TTThanhPham_ID
                    WHERE c.id=@detail", "@source", op.SourceId, "@detail", ExecutionEditAudit.Number(h, "KeHoachCatChiTiet_ID"));
                if (metadata.Rows.Count != 1 || N(metadata.Rows[0], "PlanId") != op.PlanId)
                    throw new ExecutionEditException(op.Token, "Nhóm/kế hoạch của lần cắt không khớp sổ gốc.");
                var m = metadata.Rows[0];
                int Number(string key) => checked((int)ExecutionEditAudit.Number(h, key));
                var row = new ExecutionDetailRow {
                    RowKey = "CUT:" + N(m, "DetailId"), Kind = "CUT", Done = true, Quantity = 1,
                    PlanId = op.PlanId, PlanCode = T(m, "MaKeHoach"), PlanStatus = T(m, "TrangThai"),
                    IsInRequestedScope = context.Snapshot.Rows.Any(x => x.OperationToken == op.Token),
                    OperationToken = op.Token, HistoryId = op.HistoryId, ReelId = op.ReelId,
                    DetailId = N(m, "DetailId"), GroupId = N(m, "GroupId"), CutSequence = op.Sequence,
                    Length = checked((int)N(m, "ChieuDaiCanCat")), ActualCutLength = Number("ChieuDaiCat"),
                    CutDirection = Number("HeSoChieu"), SourceId = op.SourceId, SourceLabel = T(m, "SourceLabel"),
                    SourceKind = Convert.ToString(h["LoaiNguon"]) ?? "", RawQr = op.Qr,
                    PerformerUsername = Convert.ToString(h["NguoiThucHien"]) ?? "",
                    PerformedAt = h.TryGetValue("ThoiGianThucHien", out var at) ? Convert.ToString(at) ?? "" : "",
                    BeforeStart = Number("SoDauTruoc"), BeforeEnd = Number("SoCuoiTruoc"),
                    CutStart = Number("SoDauCat"), CutEnd = Number("SoCuoiCat"),
                    AfterStart = Number("SoDauSau"), AfterEnd = Number("SoCuoiSau")
                };
                context.ChainRows.Add(row);
                long reelId = op.ReelId!.Value;
                if (!context.SourceLengths.ContainsKey(reelId))
                {
                    // Read the immutable first operation, never an already corrected or current stock length.
                    var original = Table(conn, tx, "SELECT TruocJson,SauJson FROM B3ThaoTac WHERE MaThaoTac=@token", "@token", op.Token);
                    var before = ExecutionEditAudit.Parse(T(original.Rows[0], "TruocJson"));
                    var reel = ExecutionEditAudit.Object(before, "reel");
                    long length;
                    if (reel != null) length = CutMarkers.Read(reel).Length;
                    else
                    {
                        var originalAfter = ExecutionEditAudit.Parse(T(original.Rows[0], "SauJson"));
                        var originalHistory = ExecutionEditAudit.Object(originalAfter, "history")
                            ?? throw new ExecutionEditException(op.Token, "Thiếu ranh giới gốc trước chuyển cuộn chẵn.");
                        var initial = CutMarkers.Read(originalHistory, "Truoc");
                        context.InitialConversionMarkers.Add(reelId, new ExecutionReelState {
                            ReelId = reelId, Start = initial.Start, End = initial.End });
                        var source = Table(conn, tx, "SELECT ChieuDai_1cuon FROM TTCuonDay WHERE id=@id", "@id", op.SourceId);
                        if (source.Rows.Count != 1) throw new ExecutionEditException(op.Token, "Thiếu nguồn cuộn chẵn.");
                        length = N(source.Rows[0], "ChieuDai_1cuon");
                    }
                    if (length <= 0 || length > int.MaxValue) throw new ExecutionEditException(op.Token, "Chiều dài gốc của cuộn không hợp lệ.");
                    context.SourceLengths.Add(reelId, length);
                }
            }
            context.Snapshot.ReelChainRows = context.ChainRows.ToList();
        }

        private static ExecutionReconciliationPlan BuildReconciliation(SQLiteConnection conn, SQLiteTransaction tx,
            ExecutionEditRequest request, ExecutionDetailSnapshot snapshot)
        {
            var plan = ExecutionReconciliationPlanner.Build(UndoContext(conn, tx, snapshot), request.CutObservations);
            foreach (var pair in plan.Cuts.Remaining)
            {
                var balance = ReadReelBalance(conn, tx, pair.Key);
                balance.StockLength = pair.Value.Length;
                plan.Preview.ReelBalances[pair.Key] = balance;
            }
            return plan;
        }

        private static void RequireValidReconciliation(ExecutionReconciliationPlan plan)
        {
            if (plan.Preview.Valid) return;
            var error = plan.Preview.ErrorsByKey.First();
            throw new ExecutionEditException(error.Key, error.Value);
        }

        private static CutLengthPlan MergeCutPlans(CutLengthPlan first, CutLengthPlan second)
        {
            var all = new CutLengthPlan();
            all.Cuts.AddRange(first.Cuts); all.Cuts.AddRange(second.Cuts);
            foreach (var p in first.Remaining.Concat(second.Remaining))
            {
                if (all.Remaining.ContainsKey(p.Key)) throw new ExecutionEditException("REEL:" + p.Key, "Cuộn có hai yêu cầu điều chỉnh cạnh tranh.");
                all.Remaining.Add(p.Key, p.Value);
            }
            return all;
        }

        private static void ApplyReconciliation(SQLiteConnection conn, SQLiteTransaction tx, ExecutionEditRequest request,
            ExecutionReconciliationPlan plan) => ApplyCutLengths(conn, tx, request, plan.Cuts, ActualCutReason);
    }
}
