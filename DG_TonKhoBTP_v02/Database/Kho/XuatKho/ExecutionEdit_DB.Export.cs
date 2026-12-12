using DG_TonKhoBTP_v02.Models;
using DG_TonKhoBTP_v02.Models.Kho.XuatKho;
using System;
using System.Data;
using System.Data.SQLite;
using System.Globalization;
using System.Linq;

namespace DG_TonKhoBTP_v02.Database.Kho.XuatKho
{
    internal static partial class ExecutionEdit_DB
    {
        private static string HistoryTable(string kind) => kind == "CUT" ? "LichSuCat" : kind == "TAKE" ? "LichSuLayCuon" :
            throw new ExecutionEditException("kind", "Loại lịch sử không hợp lệ.");

        private static void RequireNotExported(SQLiteConnection conn, SQLiteTransaction tx, string kind, long historyId)
        {
            string link = kind == "CUT"
                ? " JOIN KeHoachCatChiTiet d ON d.id=l.KeHoachCatChiTiet_ID JOIN KeHoachCatNhom n ON n.id=d.KeHoachCatNhom_ID JOIN KeHoachHang h ON h.id=n.KeHoachHang_ID"
                : " JOIN KeHoachHang h ON h.id=l.KeHoachHang_ID";
            var rows = Table(conn, tx, "SELECT l.FlgXuatKho,k.MaKeHoach FROM " + HistoryTable(kind) + " l" +
                link + " JOIN KeHoach k ON k.id=h.KeHoach_ID WHERE l.id=@id", "@id", historyId);
            string key = kind + ":" + historyId;
            string item = (kind == "CUT" ? "Đoạn cắt #" : "Cuộn nguyên #") + historyId;
            if (rows.Rows.Count != 1)
                throw new ExecutionEditException(key, item + " không còn liên kết kế hoạch hợp lệ.");
            if (N(rows.Rows[0], "FlgXuatKho") != 0)
                throw new ExecutionEditException(key, item + " thuộc kế hoạch " + T(rows.Rows[0], "MaKeHoach") +
                    " đã xuất kho. Hủy xuất trước khi sửa B3.");
        }

        private static void ValidateExportProtection(SQLiteConnection conn, SQLiteTransaction tx, ExecutionEditRequest request,
            ExecutionDetailSnapshot snapshot, ExecutionUndoPlan undoPlan, CutLengthPlan cutPlan)
        {
            foreach (var op in undoPlan.UndoOperations) RequireNotExported(conn, tx, op.Kind, op.HistoryId);
            // Planner may replay unchanged downstream cuts. Only actual changes to their history are forbidden.
            foreach (var cut in cutPlan.Cuts.ToList())
            {
                var live = Table(conn, tx, "SELECT * FROM LichSuCat WHERE id=@id", "@id", cut.Operation.HistoryId);
                if (live.Rows.Count != 1) throw new ExecutionEditException(cut.Operation.Token, "Lịch sử cắt không còn tồn tại.", true);
                var prior = ExecutionEditAudit.Row(live.Rows[0]);
                if (N(live.Rows[0], "FlgXuatKho") == 1)
                {
                    if (CorrectedCutFields.Any(k => !ExecutionUndoPlanner.Same(prior, cut.History, k)))
                        RequireNotExported(conn, tx, "CUT", cut.Operation.HistoryId);
                    // A no-op replay must not update or audit an already exported segment.
                    cutPlan.Cuts.Remove(cut);
                }
            }
            // Current remaining-reel markers do not rewrite saved cut markers. Reject if edit was requested
            // on an exported row (the form disables it); for a reel-only request allow only when a pending/unexported row exists.
            foreach (var edit in request.ReelEdits)
                if (!snapshot.Rows.Any(r => r.ReelId == edit.ReelId && r.ExportFlag != 1))
                    throw new ExecutionEditException("REEL:" + edit.ReelId, "Không thể sửa mốc từ phạm vi đã xuất kho.");
        }

        // B4 and printing use the same physical lineage; the planned length is deliberately not a validity condition for CUT.
        internal static DataRow ValidateExportLineage(SQLiteConnection conn, SQLiteTransaction tx, ExecutionDetailQuery query, ExecutionDetailRow row)
        {
            string sql = row.Kind == "CUT" ? @"SELECT h.DanhSachMaSP_ID,sp.Ma AS ProductCode,sp.Ten AS ProductName,k.MaKeHoach,
                t.MaCuon AS SourceCode,t.TTCuonDay_ID AS SourceId,ls.ChieuDaiCat AS ActualLength,ls.SoDauCat AS StartMarker,ls.SoCuoiCat AS EndMarker,
                ls.MaQuetThucTe AS RawQr,g.QuyCachCuonChan_ID AS QcId
                FROM LichSuCat ls JOIN KeHoachCatChiTiet d ON d.id=ls.KeHoachCatChiTiet_ID
                JOIN KeHoachCatNhom g ON g.id=d.KeHoachCatNhom_ID JOIN KeHoachHang h ON h.id=g.KeHoachHang_ID
                JOIN KeHoach k ON k.id=h.KeHoach_ID JOIN DanhSachMaSP sp ON sp.id=h.DanhSachMaSP_ID
                JOIN TonCuonLe t ON t.id=ls.TonCuonLe_ID AND g.TonCuonLe_ID=t.id
                JOIN TTCuonDay cd ON cd.id=t.TTCuonDay_ID JOIN TTNhapKhoTP nk ON nk.id=cd.ThongTinNhapKho_ID
                JOIN TTThanhPham tp ON tp.id=nk.TTThanhPham_ID AND tp.id=t.TTThanhPham_ID AND tp.DanhSachSP_ID=h.DanhSachMaSP_ID
                WHERE ls.id=@id AND h.id=@item AND k.id=@plan AND tp.NhapKho=1 AND tp.Temp=0
                AND ls.ChieuDaiCat>0 AND ls.SoDauCat>=0 AND ls.SoCuoiCat>=0
                AND ABS(ls.SoDauCat-ls.SoCuoiCat)=ls.ChieuDaiCat" : row.Kind == "TAKE" ? @"SELECT h.DanhSachMaSP_ID,sp.Ma AS ProductCode,sp.Ten AS ProductName,k.MaKeHoach,
                tp.MaBin AS SourceCode,cd.id AS SourceId,cd.ChieuDai_1cuon AS ActualLength,NULL AS StartMarker,NULL AS EndMarker,q.RawQr,ls.QuyCachCuonChan_ID AS QcId
                FROM LichSuLayCuon ls JOIN KeHoachHang h ON h.id=ls.KeHoachHang_ID JOIN KeHoach k ON k.id=h.KeHoach_ID
                JOIN DanhSachMaSP sp ON sp.id=h.DanhSachMaSP_ID JOIN TTCuonDay cd ON cd.id=ls.TTCuonDay_ID
                JOIN TTNhapKhoTP nk ON nk.id=cd.ThongTinNhapKho_ID JOIN TTThanhPham tp ON tp.id=nk.TTThanhPham_ID AND tp.DanhSachSP_ID=h.DanhSachMaSP_ID
                JOIN KeHoachHangQuyCachCuonChan qc ON qc.id=ls.QuyCachCuonChan_ID AND qc.KeHoachHang_ID=h.id
                JOIN B3QrSuDung q ON q.LichSuLayCuon_ID=ls.id AND q.TrangThai='DA_LAY_NGUYEN'
                WHERE ls.id=@id AND h.id=@item AND k.id=@plan AND tp.NhapKho=1 AND tp.Temp=0 AND ls.SoLuong=1
                AND cd.SoDau IS NULL AND cd.SoCuoi IS NULL AND cd.ChieuDai_1cuon>0 AND cd.ChieuDai_1cuon=qc.ChieuDai1Cuon" : "";
            if (sql.Length == 0) throw new ExecutionEditException("kind", "Loại kiện không hợp lệ.");
            var data = Table(conn, tx, sql, "@id", row.HistoryId, "@item", query.ItemId, "@plan", query.PlanId);
            if (data.Rows.Count != 1) throw new ExecutionEditException(row.RowKey, "Liên kết nguồn/kế hoạch hoặc QR không hợp lệ.");
            var actual = data.Rows[0];
            if (row.Kind == "TAKE")
            {
                var raw = T(actual, "RawQr");
                if (raw.Length > 2000 || raw.Any(char.IsControl)) throw new ExecutionEditException(row.RowKey, "QR lấy nguyên không hợp lệ.");
                var qr = raw.Trim().Split(';');
                if (qr.Length < 3 || !string.Equals(qr[0].Trim(), "cuontp", StringComparison.OrdinalIgnoreCase) ||
                    string.IsNullOrWhiteSpace(qr[1]) || !long.TryParse(qr[2].Trim(), NumberStyles.None, CultureInfo.InvariantCulture, out long length) ||
                    length != N(actual, "ActualLength") || qr[2].Trim() != length.ToString(CultureInfo.InvariantCulture) || !T(actual, "SourceCode").Contains("-" + qr[1].Trim() + "/") ||
                    Table(conn, tx, "SELECT RawQr FROM B3QrSuDung WHERE LichSuLayCuon_ID=@id", "@id", row.HistoryId).Rows.Count != 1)
                    throw new ExecutionEditException(row.RowKey, "QR lấy nguyên không khớp nguồn.");
            }
            var ledger = Table(conn, tx, "SELECT * FROM B3ThaoTac WHERE Loai=@kind AND LichSu_ID=@id", "@kind", row.Kind, "@id", row.HistoryId);
            if (ledger.Rows.Count > 1 || (ledger.Rows.Count == 1 &&
                (T(ledger.Rows[0], "TrangThai") != "ACTIVE" || N(ledger.Rows[0], "KeHoach_ID") != query.PlanId ||
                 N(ledger.Rows[0], "KeHoachHang_ID") != query.ItemId || N(ledger.Rows[0], "TTCuonDay_ID") != N(actual, "SourceId") ||
                 T(ledger.Rows[0], "RawQr") != T(actual, "RawQr") || N(ledger.Rows[0], "QuyCachCuonChan_ID") != N(actual, "QcId") || (row.Kind == "CUT" && N(ledger.Rows[0], "TonCuonLe_ID") != row.ReelId))))
                throw new ExecutionEditException(row.RowKey, "Sổ thao tác không khớp lịch sử.");
            return actual;
        }

        public static ExecutionEditResult SetExportStatus(ExecutionExportRequest request)
        {
            if (request == null || request.Query == null || request.ExpectedRow == null || request.HistoryId <= 0 ||
                (request.ExpectedFlag != 0 && request.ExpectedFlag != 1) || (request.TargetFlag != 0 && request.TargetFlag != 1))
                return Error("request", "Yêu cầu xuất không hợp lệ.");
            int actorId = UserContext.UserId; string actorName = UserContext.UserName; bool authenticated = UserContext.IsAuthenticated;
            try
            {
                using var conn = DB_Base.OpenConnection(); conn.DefaultTimeout = 2;
                using var tx = conn.BeginTransaction(false);
                ValidateActor(conn, tx, actorId, actorName, authenticated);
                var snapshot = Load(conn, tx, request.Query);
                if (!snapshot.EditingEnabled) throw new ExecutionEditException("plan", "Kế hoạch không cho phép chỉnh sửa.");
                if (!snapshot.Versions.TryGetValue("FACTORY", out long version) || version != request.ExpectedFactoryVersion)
                    throw new ExecutionEditException("version", "Dữ liệu đã thay đổi; vui lòng tải lại trước khi xác nhận xuất.", true);
                var row = snapshot.Rows.SingleOrDefault(r => r.Done && r.Kind == request.Kind && r.HistoryId == request.HistoryId);
                if (row == null || row.ExportFlag != request.ExpectedFlag ||
                    ExecutionEditAudit.Json(row) != ExecutionEditAudit.Json(request.ExpectedRow))
                    throw new ExecutionEditException("version", "Kiện hàng đã thay đổi; vui lòng tải lại.", true);
                string table = HistoryTable(row.Kind);
                ValidateExportLineage(conn, tx, request.Query, row);
                if (request.ExpectedFlag != request.TargetFlag)
                {
                    bool export = request.TargetFlag == 1;
                    if (Exec(conn, tx, "UPDATE " + table + " SET FlgXuatKho=@target,NguoiXacNhanXuat=@actor,ThoiGianXuatKho=@time,GhiChuXuatKho=NULL WHERE id=@id AND FlgXuatKho=@old",
                        "@target", request.TargetFlag, "@actor", export ? (object)actorName : DBNull.Value,
                        "@time", export ? (object)DateTime.UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ", CultureInfo.InvariantCulture) : DBNull.Value,
                        "@id", request.HistoryId, "@old", request.ExpectedFlag) != 1)
                        throw new ExecutionEditException("version", "Trạng thái xuất đã thay đổi.", true);
                }
                // Read inside the same write transaction, so B3 may safely adopt only our own version advance.
                var result = new ExecutionEditResult { Success = true };
                try { result.NewSnapshot = LoadForEditor(conn, tx, request.Query); }
                catch (InvalidOperationException) { /* Do not roll back independent B4 for an unavailable B3 editor snapshot. */ }
                catch (ExecutionEditException) { }
                catch (ArgumentException) { }
                result.ChangedPlanIds.Add(request.Query.PlanId);
                if (row.ReelId.HasValue) result.ChangedReelIds.Add(row.ReelId.Value);
                tx.Commit(); return result;
            }
            catch (ExecutionEditException ex) { return Error(ex.Key, ex.Message, ex.Conflict); }
            catch (Exception ex) { return Error("database", "Không xác nhận được thay đổi xuất kho: " + ex.Message); }
        }
    }
}
