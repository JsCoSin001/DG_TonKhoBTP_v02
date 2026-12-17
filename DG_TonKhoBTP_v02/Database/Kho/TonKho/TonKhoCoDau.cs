using System;
using System.Collections.Generic;
using System.Data.SQLite;
using System.Globalization;

namespace DG_TonKhoBTP_v02.Database.Kho.TonKho
{
    /// <summary>
    /// Quy tắc tồn có dấu dùng chung cho B1, B2, B5 (spec kiểm kê 2026-12-17 mục 6.2).
    /// Tồn chẵn theo nhóm (sản phẩm + Lot + quy cách):
    ///   R = SUM(TTCuonDay.SoCuon có dấu) − SUM(LichSuLayCuon.SoLuong) − COUNT(DISTINCT TonCuonLe_ID chuyển từ CUON_CHAN).
    /// Không lọc SoCuon &gt; 0 trước khi cộng, không kẹp 0 từng nguồn, không bù số âm giữa các nhóm.
    /// Nhóm mâu thuẫn chuyển lẻ (số reel liên kết ≠ số reel có lịch sử CUON_CHAN) không công bố số tồn.
    /// </summary>
    internal static class TonKhoCoDau
    {
        // Mã Bin đã cắt khoảng trắng (space, tab, CR, LF) ở hai đầu; NULL coi là chuỗi rỗng.
        private const string MaBinDaCatSql = "trim(COALESCE(tp.MaBin,''),' '||char(9)||char(10)||char(13))";
        // Đoạn trước dấu '/' đầu tiên.
        private const string TienToLotSql = "substr(" + MaBinDaCatSql + ",1,instr(" + MaBinDaCatSql + ",'/')-1)";
        // Đoạn sau dấu '-' cuối cùng của tiền tố (SQLite không có tìm ngược: rtrim bỏ mọi ký tự khác '-' ở đuôi).
        private const string DuoiSauGachSql = "substr(" + TienToLotSql + ",length(rtrim(" + TienToLotSql
            + ",replace(" + TienToLotSql + ",'-','')))+1)";

        /// <summary>
        /// Khóa Lot của một nguồn, biểu thức SQL trên cột <c>tp.MaBin</c>: đoạn "mã tra cứu" nằm giữa dấu '-' cuối cùng
        /// đứng trước dấu '/' đầu tiên và dấu '/'. Thiếu '/', thiếu '-' trước '/', hoặc đoạn rỗng thì khóa là toàn bộ
        /// mã Bin đã cắt khoảng trắng. Phải cho cùng kết quả với <see cref="LayKhoaLot"/>.
        /// </summary>
        internal const string KhoaLotSql = "(CASE WHEN instr(" + MaBinDaCatSql + ",'/')>1 AND instr(" + TienToLotSql
            + ",'-')>0 AND " + DuoiSauGachSql + "<>'' THEN " + DuoiSauGachSql + " ELSE " + MaBinDaCatSql + " END)";

        private static readonly char[] KyTuCat = { ' ', '\t', '\n', '\r' };

        /// <summary>Khóa Lot tính bằng C#, cùng quy tắc với <see cref="KhoaLotSql"/> (null → chuỗi rỗng).</summary>
        internal static string LayKhoaLot(string? maBin)
        {
            string ma = (maBin ?? string.Empty).Trim(KyTuCat);
            int dauCheo = ma.IndexOf('/');
            if (dauCheo > 0)
            {
                string tienTo = ma.Substring(0, dauCheo);
                int dauGach = tienTo.LastIndexOf('-');
                if (dauGach >= 0 && dauGach < tienTo.Length - 1)
                    return tienTo.Substring(dauGach + 1);
            }
            return ma;
        }

        /// <summary>Tồn chẵn của một nhóm sản phẩm + Lot + quy cách.</summary>
        internal sealed class NhomTonChan
        {
            public long SanPhamId { get; set; }
            public string Lot { get; set; } = string.Empty;
            public long ChieuDai { get; set; }
            /// <summary>Tổng số cuộn có dấu của các phiếu (kể cả phiếu KIEM_KE âm).</summary>
            public long Nhap { get; set; }
            /// <summary>Tổng số cuộn đã lấy nguyên (LichSuLayCuon).</summary>
            public long DaLay { get; set; }
            /// <summary>Số reel liên kết nguồn chẵn có lịch sử LichSuCat loại CUON_CHAN (đếm phân biệt).</summary>
            public long DaChuyenLe { get; set; }
            /// <summary>Số reel (TonCuonLe) liên kết nguồn chẵn có SoCuon &gt; 0 của nhóm (reel phải cùng TTThanhPham với nguồn).</summary>
            public long SoReelLienKet { get; set; }
            /// <summary>Có nguồn số cuộn âm thuộc phiếu không phải KIEM_KE (dữ liệu lỗi, cần cảnh báo).</summary>
            public bool CoNguonThuongAm { get; set; }
            /// <summary>Số reel liên kết khác số reel có lịch sử chuyển lẻ: không tự chọn công thức.</summary>
            public bool MauThuanChuyenLe => SoReelLienKet != DaChuyenLe;
            /// <summary>Tồn chẵn có dấu; null khi mâu thuẫn chuyển lẻ (không công bố số).</summary>
            public long? Ton => MauThuanChuyenLe ? (long?)null : Nhap - DaLay - DaChuyenLe;
        }

        /// <summary>Pool tồn (theo sản phẩm + quy cách, hoặc theo sản phẩm khi ChieuDai = null).</summary>
        internal sealed class TonPool
        {
            public long SanPhamId { get; set; }
            public long? ChieuDai { get; set; }
            /// <summary>Tổng có dấu của các nhóm có Ton != null.</summary>
            public long ThucTe { get; set; }
            public bool CoMauThuan { get; set; }
            public bool CoNhomAm { get; set; }
            public List<string> CanhBao { get; } = new List<string>();
        }

        // Mỗi nguồn chẵn được tổng hợp thành một dòng (lấy nguyên và reel đã GROUP BY theo nguồn trước khi join),
        // sau đó mới gộp theo nhóm SP + Lot + quy cách nên không nhân bản dòng.
        private const string NhomTonChanSql = @"
SELECT g.SanPhamId, g.Lot, g.ChieuDai,
       SUM(g.SoCuon), SUM(g.DaLay), SUM(g.DaChuyenLe), SUM(g.SoReel), MAX(g.ThuongAm)
FROM (
    SELECT tp.DanhSachSP_ID AS SanPhamId,
           " + KhoaLotSql + @" AS Lot,
           COALESCE(cd.ChieuDai_1cuon,0) AS ChieuDai,
           COALESCE(cd.SoCuon,0) AS SoCuon,
           COALESCE(ls.SoLuong,0) AS DaLay,
           CASE WHEN cd.SoCuon>0 THEN COALESCE(re.SoReel,0) ELSE 0 END AS SoReel,
           CASE WHEN cd.SoCuon>0 THEN COALESCE(re.DaChuyenLe,0) ELSE 0 END AS DaChuyenLe,
           CASE WHEN COALESCE(cd.SoCuon,0)<0 AND nk.LoaiNhapKho<>'KIEM_KE' THEN 1 ELSE 0 END AS ThuongAm
    FROM TTCuonDay cd
    JOIN TTNhapKhoTP nk ON nk.id=cd.ThongTinNhapKho_ID
    JOIN TTThanhPham tp ON tp.id=nk.TTThanhPham_ID
    LEFT JOIN (SELECT TTCuonDay_ID, SUM(SoLuong) AS SoLuong
               FROM LichSuLayCuon GROUP BY TTCuonDay_ID) ls ON ls.TTCuonDay_ID=cd.id
    LEFT JOIN (SELECT cl.TTCuonDay_ID, cl.TTThanhPham_ID, COUNT(*) AS SoReel,
                      SUM(CASE WHEN h.TonCuonLe_ID IS NOT NULL THEN 1 ELSE 0 END) AS DaChuyenLe
               FROM TonCuonLe cl
               LEFT JOIN (SELECT DISTINCT TonCuonLe_ID FROM LichSuCat WHERE LoaiNguon='CUON_CHAN') h
                      ON h.TonCuonLe_ID=cl.id
               GROUP BY cl.TTCuonDay_ID, cl.TTThanhPham_ID) re
           -- Cùng quy ước BC_TonKho_DB.ConvertedReelCountSql: reel phải trỏ đúng nguồn VÀ đúng TTThanhPham của nguồn.
           ON re.TTCuonDay_ID=cd.id AND re.TTThanhPham_ID=tp.id
    WHERE tp.NhapKho=1 AND tp.Temp=0 AND cd.SoDau IS NULL AND cd.SoCuoi IS NULL
      AND (@SanPhamId IS NULL OR tp.DanhSachSP_ID=@SanPhamId)
) g
GROUP BY g.SanPhamId, g.Lot, g.ChieuDai
ORDER BY g.SanPhamId, g.ChieuDai, g.Lot;";

        /// <summary>
        /// Đọc tồn chẵn theo nhóm SP + Lot + quy cách. Chỉ nguồn chẵn (SoDau, SoCuoi NULL) của TTThanhPham
        /// NhapKho=1, Temp=0. <paramref name="sanPhamId"/> null thì đọc mọi sản phẩm.
        /// </summary>
        internal static List<NhomTonChan> DocNhomTonChan(SQLiteConnection conn, SQLiteTransaction? tx, long? sanPhamId)
        {
            if (conn == null) throw new ArgumentNullException(nameof(conn));
            var ketQua = new List<NhomTonChan>();
            using (var cmd = new SQLiteCommand(NhomTonChanSql, conn, tx))
            {
                cmd.Parameters.AddWithValue("@SanPhamId", sanPhamId.HasValue ? (object)sanPhamId.Value : DBNull.Value);
                using (var rd = cmd.ExecuteReader())
                {
                    while (rd.Read())
                    {
                        ketQua.Add(new NhomTonChan
                        {
                            SanPhamId = Convert.ToInt64(rd[0], CultureInfo.InvariantCulture),
                            Lot = rd.IsDBNull(1) ? string.Empty : Convert.ToString(rd[1], CultureInfo.InvariantCulture) ?? string.Empty,
                            ChieuDai = Convert.ToInt64(rd[2], CultureInfo.InvariantCulture),
                            Nhap = Convert.ToInt64(rd[3], CultureInfo.InvariantCulture),
                            DaLay = Convert.ToInt64(rd[4], CultureInfo.InvariantCulture),
                            DaChuyenLe = Convert.ToInt64(rd[5], CultureInfo.InvariantCulture),
                            SoReelLienKet = Convert.ToInt64(rd[6], CultureInfo.InvariantCulture),
                            CoNguonThuongAm = Convert.ToInt64(rd[7], CultureInfo.InvariantCulture) != 0
                        });
                    }
                }
            }
            return ketQua;
        }

        /// <summary>Pool theo sản phẩm + quy cách: tổng có dấu của các nhóm Lot (nhóm âm làm giảm pool).</summary>
        internal static Dictionary<(long SanPhamId, long ChieuDai), TonPool> TinhPoolTheoQuyCach(IEnumerable<NhomTonChan> nhom)
        {
            if (nhom == null) throw new ArgumentNullException(nameof(nhom));
            var ketQua = new Dictionary<(long SanPhamId, long ChieuDai), TonPool>();
            foreach (var n in nhom)
            {
                var khoa = (n.SanPhamId, n.ChieuDai);
                if (!ketQua.TryGetValue(khoa, out var pool))
                {
                    pool = new TonPool { SanPhamId = n.SanPhamId, ChieuDai = n.ChieuDai };
                    ketQua.Add(khoa, pool);
                }
                CongNhom(pool, n);
            }
            return ketQua;
        }

        /// <summary>Pool theo sản phẩm (mọi quy cách): tổng có dấu của các nhóm; ChieuDai = null.</summary>
        internal static Dictionary<long, TonPool> TinhPoolTheoSanPham(IEnumerable<NhomTonChan> nhom)
        {
            if (nhom == null) throw new ArgumentNullException(nameof(nhom));
            var ketQua = new Dictionary<long, TonPool>();
            foreach (var n in nhom)
            {
                if (!ketQua.TryGetValue(n.SanPhamId, out var pool))
                {
                    pool = new TonPool { SanPhamId = n.SanPhamId, ChieuDai = null };
                    ketQua.Add(n.SanPhamId, pool);
                }
                CongNhom(pool, n);
            }
            return ketQua;
        }

        private static void CongNhom(TonPool pool, NhomTonChan n)
        {
            if (n == null) throw new ArgumentException("Danh sách nhóm tồn chứa phần tử null.");
            string tenNhom = string.Format(CultureInfo.InvariantCulture, "Lot {0} quy cách {1} m", n.Lot, n.ChieuDai);
            long? ton = n.Ton;
            if (!ton.HasValue)
            {
                pool.CoMauThuan = true;
                pool.CanhBao.Add(string.Format(CultureInfo.InvariantCulture,
                    "{0}: mâu thuẫn chuyển lẻ ({1} reel liên kết nguồn chẵn nhưng {2} reel có lịch sử cắt từ cuộn chẵn), không công bố số tồn.",
                    tenNhom, n.SoReelLienKet, n.DaChuyenLe));
            }
            else
            {
                pool.ThucTe += ton.Value;
                if (ton.Value < 0)
                {
                    pool.CoNhomAm = true;
                    pool.CanhBao.Add(string.Format(CultureInfo.InvariantCulture,
                        "{0}: tồn thô âm ({1} cuộn).", tenNhom, ton.Value));
                }
            }
            if (n.CoNguonThuongAm)
                pool.CanhBao.Add(tenNhom + ": có nguồn nhập thường số cuộn âm (không phải phiếu kiểm kê).");
        }

        /// <summary>
        /// Khả dụng = max(0, thực tế − đặt trước). Thiếu = phần đặt trước không được tồn dương đáp ứng:
        /// max(0, đặt trước − max(0, thực tế)); tồn âm tự nó không tạo "thiếu" khi không có đặt trước.
        /// </summary>
        internal static (long ThucTe, long DatTruoc, long KhaDung, long Thieu) TinhKhaDung(long thucTe, long datTruoc)
        {
            long khaDung = Math.Max(0L, thucTe - datTruoc);
            long thieu = Math.Max(0L, datTruoc - Math.Max(0L, thucTe));
            return (thucTe, datTruoc, khaDung, thieu);
        }

        /// <summary>Như <see cref="TinhKhaDung(long, long)"/> cho một pool; pool có nhóm mâu thuẫn thì khả dụng = 0.</summary>
        internal static (long ThucTe, long DatTruoc, long KhaDung, long Thieu) TinhKhaDung(TonPool pool, long datTruoc)
        {
            if (pool == null) throw new ArgumentNullException(nameof(pool));
            var kq = TinhKhaDung(pool.ThucTe, datTruoc);
            return pool.CoMauThuan ? (kq.ThucTe, kq.DatTruoc, 0L, kq.Thieu) : kq;
        }
    }
}
