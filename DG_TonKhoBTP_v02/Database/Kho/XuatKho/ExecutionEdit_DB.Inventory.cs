using DG_TonKhoBTP_v02.Models.Kho.XuatKho;
using System;
using System.Data.SQLite;

namespace DG_TonKhoBTP_v02.Database.Kho.XuatKho
{
    internal static partial class ExecutionEdit_DB
    {
        private static ExecutionReelBalance ReadReelBalance(SQLiteConnection conn, SQLiteTransaction tx, long reelId)
        {
            var rows = ReadStockAndReservations(conn, tx, reelId);
            if (rows.Rows.Count != 1) throw new ExecutionEditException("REEL:" + reelId, "Không tìm thấy tồn cuộn để đối chiếu.");
            var row = rows.Rows[0];
            return new ExecutionReelBalance { ReelId = reelId, StockLength = Math.Abs(N(row, "SoCuoi") - N(row, "SoDau")),
                ReservedLength = N(row, "Reserved") };
        }
    }
}
