using System;
using DG_TonKhoBTP_v02.Database.SanXuat;
using DG_TonKhoBTP_v02.Models;
using System.Collections.Generic;
using System.Data;
using System.Data.SQLite;
using System.Linq;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace DG_TonKhoBTP_v02.Database.ChatLuong
{
    public static partial class NhapKho_DB
    {
        private const string SourceRemainingCte = @"
                WITH source_remaining AS (
                    SELECT
                        tcd.id AS TTCuonDay_CD_ID,
                        cdb.TTThanhPham_ID,
                        tcd.TTLo_ID,
                        lo.KichThuoc AS KichThuocLo,
                        CASE
                            WHEN tcd.TTLo_ID IS NULL THEN 1
                            WHEN lo.id IS NOT NULL THEN 1
                            ELSE 0
                        END AS TTLoHopLe,
                        MAX(0, IFNULL(tcd.SoCuon,0) - COALESCE(SUM(IFNULL(td.SoCuon,0)),0)) AS SoLuongCon,
                        tcd.TongChieuDai AS ChieuDai1Cuon,
                        tcd.SoDau,
                        tcd.SoCuoi,
                        IFNULL(tcd.GhiChu,'') AS GhiChu
                    FROM TTCuonDay_CD tcd
                    INNER JOIN CD_BocVo cbv ON cbv.id=tcd.CongDoan_ID
                    INNER JOIN CaiDatCDBoc cdb ON cdb.id=cbv.CaiDatCDBoc_ID
                    LEFT JOIN TTLo lo ON lo.id=tcd.TTLo_ID
                    LEFT JOIN TTCuonDay td ON td.TTCuonDay_CD_ID=tcd.id
                    GROUP BY
                        tcd.id, cdb.TTThanhPham_ID, tcd.TTLo_ID, lo.KichThuoc, lo.id,
                        tcd.SoCuon, tcd.TongChieuDai, tcd.SoDau, tcd.SoCuoi, tcd.GhiChu
                )";

        public static Task<DataTable> TimKiemMaBinAsync(string keyword, CancellationToken ct)
        {
            return Task.Run(() =>
            {
                ct.ThrowIfCancellationRequested();

                // UC_NhapKhoTP hiện chỉ dùng để tìm/sửa dữ liệu đã nhập kho.
                // Vì vậy danh sách gợi ý chỉ trả các MaBin đã có ít nhất một TTNhapKhoTP.
                const string sql = @"
                    SELECT DISTINCT TRIM(IFNULL(tp.MaBin, '')) AS MaBin
                    FROM TTThanhPham tp
                    WHERE TRIM(IFNULL(tp.MaBin, '')) <> ''
                      AND tp.MaBin LIKE @keyword
                      AND EXISTS (
                          SELECT 1
                          FROM TTNhapKhoTP nk
                          WHERE nk.TTThanhPham_ID = tp.id
                          LIMIT 1
                      )
                    ORDER BY tp.MaBin
                    LIMIT 50;";

                var dt = new DataTable();
                using var conn = DB_Base.OpenConnection();
                using var cmd = new SQLiteCommand(sql, conn);
                cmd.Parameters.AddWithValue("@keyword", "%" + (keyword ?? string.Empty).Trim() + "%");

                ct.ThrowIfCancellationRequested();

                using var adapter = new SQLiteDataAdapter(cmd);
                adapter.Fill(dt);
                return dt;
            }, ct);
        }


        // Dùng cùng biểu thức ngày với TimKiemNhapKhoTheoNgay để danh sách gợi ý
        // và kết quả nhập kho tuân thủ chính xác cùng một bộ lọc.
        private const string NgayKetThucChuanHoa = @"CASE
                WHEN instr(clv.NgayKetThuc, '/') > 0 AND length(clv.NgayKetThuc) >= 10
                    THEN substr(clv.NgayKetThuc, 7, 4) || '-' || substr(clv.NgayKetThuc, 4, 2) || '-' || substr(clv.NgayKetThuc, 1, 2)
                ELSE substr(clv.NgayKetThuc, 1, 10)
            END";

        private static readonly string SqlLocNgay = $@"
                  AND (@NgayBD IS NULL OR date({NgayKetThucChuanHoa}) >= date(@NgayBD))
                  AND (@NgayKT IS NULL OR date({NgayKetThucChuanHoa}) <= date(@NgayKT))
                  AND (
                      @GioiHanHienTai IS NULL
                      OR date({NgayKetThucChuanHoa}) < date(@GioiHanHienTai)
                      OR (
                          date({NgayKetThucChuanHoa}) = date(@GioiHanHienTai)
                          AND time(clv.GioKetThuc) IS NOT NULL
                          AND time(clv.GioKetThuc) <= time(@GioiHanHienTai)
                      )
                  )";

        // "Không" (-1) giữ cách tìm theo ngày/ca/sản phẩm/LOT, không xét máy.
        // "Toàn bộ" (null) chỉ lấy máy có ID hợp lệ thuộc công đoạn 5.
        // Máy cụ thể (>0) bắt buộc khớp DanhSachMay_ID, không dự phòng tên máy.
        private const int KhongLocMayId = -1;
        private const string SqlLocMayBocVo = @"
                  AND (
                      @KhongLocMay = 1
                      OR EXISTS (
                          SELECT 1 FROM DanhSachMay may
                          WHERE may.id = clv.DanhSachMay_ID
                            AND may.DanhSachCongDoan_MaCongDoan = 5
                            AND (@DanhSachMayId IS NULL OR may.id = @DanhSachMayId)
                      )
                  )";

        // Một nhóm ca/ngày hợp lệ tương đương với nhóm được phép nhập kho
        // trong truy vấn tổng hợp TimKiemNhapKhoTheoNgay.
        private static readonly string SqlMaBinHopLe = SourceRemainingCte + @",
                eligible_lots AS (
                    SELECT tp.id AS TTThanhPham_ID, tp.DanhSachSP_ID, tp.MaBin
                    FROM TTThanhPham tp
                    INNER JOIN DanhSachMaSP sp ON sp.id = tp.DanhSachSP_ID
                    INNER JOIN ThongTinCaLamViec clv ON clv.TTThanhPham_id = tp.id
                    LEFT JOIN source_remaining sr ON sr.TTThanhPham_ID = tp.id
                    WHERE tp.Temp = 0
                      AND tp.CongDoan = 5
                      AND tp.ChieuDaiSau > 0
                      AND TRIM(IFNULL(tp.MaBin, '')) <> ''
            " + SqlLocNgay + SqlLocMayBocVo + @"
                      AND (@ToanBoCa = 1 OR clv.Ca = @Ca)
                    GROUP BY tp.id, tp.MaBin, sp.Ma, sp.Ten, tp.ChieuDaiSau,
                             clv.NgayKetThuc, clv.Ca
                    HAVING SUM(CASE WHEN sr.SoLuongCon > 0 THEN 1 ELSE 0 END) > 0
                       AND SUM(CASE WHEN sr.SoLuongCon > 0 AND sr.TTLoHopLe = 0 THEN 1 ELSE 0 END) = 0
                       AND ABS(tp.ChieuDaiSau - COALESCE(SUM(
                           CASE WHEN sr.SoLuongCon > 0 THEN sr.SoLuongCon * sr.ChieuDai1Cuon ELSE 0 END
                       ), 0)) <= 0.000001
                )";

        private const string SqlGoiYLot = @"
                SELECT DISTINCT TTThanhPham_ID AS id, MaBin
                FROM eligible_lots
                WHERE MaBin LIKE @keyword COLLATE NOCASE
                ORDER BY MaBin COLLATE NOCASE
                LIMIT 50;";

        private const string SqlGoiYTenSanPham = @"
                SELECT sp.id AS id, sp.Ten AS Ten
                FROM DanhSachMaSP sp
                WHERE sp.KieuSP = 'TP'
                  AND sp.Ten_KhongDau LIKE @keyword COLLATE NOCASE
                  AND EXISTS (
                      SELECT 1 FROM eligible_lots el
                      WHERE el.DanhSachSP_ID = sp.id
                  )
                ORDER BY sp.Ten COLLATE NOCASE
                LIMIT 50;";

        private static void GanThamSoNgayCa(SQLiteCommand cmd,
            DateTime? ngayBatDau, DateTime? ngayKetThuc,
            string ca, DateTime? gioiHanHienTai, int? danhSachMayId = null)
        {
            string caFilter = (ca ?? string.Empty).Trim();
            bool toanBoCa = string.IsNullOrWhiteSpace(caFilter) ||
                string.Equals(caFilter, "Toàn bộ", StringComparison.OrdinalIgnoreCase);

            cmd.Parameters.AddWithValue("@NgayBD", ngayBatDau.HasValue
                ? (object)ngayBatDau.Value.Date.ToString("yyyy-MM-dd") : DBNull.Value);
            cmd.Parameters.AddWithValue("@NgayKT", ngayKetThuc.HasValue
                ? (object)ngayKetThuc.Value.Date.ToString("yyyy-MM-dd") : DBNull.Value);
            cmd.Parameters.AddWithValue("@GioiHanHienTai", gioiHanHienTai.HasValue
                ? (object)gioiHanHienTai.Value.ToString("yyyy-MM-dd HH:mm:ss") : DBNull.Value);
            cmd.Parameters.AddWithValue("@ToanBoCa", toanBoCa ? 1 : 0);
            cmd.Parameters.AddWithValue("@Ca", caFilter);
            cmd.Parameters.AddWithValue("@KhongLocMay", danhSachMayId == KhongLocMayId ? 1 : 0);
            cmd.Parameters.AddWithValue("@DanhSachMayId", danhSachMayId > 0
                ? (object)danhSachMayId.Value : DBNull.Value);
        }

        // Overload cũ vẫn tồn tại để không làm thay đổi các Form khác đang gọi.
        public static Task<DataTable> TimGoiYLotNhapKhoAsync(string keyword, CancellationToken ct)
            => TimGoiYLotNhapKhoAsync(keyword, null, null, "Toàn bộ", null, ct);

        /// <summary>Giữ API cũ cho những nơi chưa có bộ lọc máy.</summary>
        public static Task<DataTable> TimGoiYLotNhapKhoAsync(string keyword,
            DateTime? ngayBatDau, DateTime? ngayKetThuc, string ca,
            DateTime? gioiHanHienTai, CancellationToken ct)
            => TimGoiYLotNhapKhoAsync(keyword, ngayBatDau, ngayKetThuc,
                ca, gioiHanHienTai, null, ct);

        /// <summary>Gợi ý LOT nhập kho theo ngày, ca và mã máy công đoạn 5.</summary>
        public static Task<DataTable> TimGoiYLotNhapKhoAsync(string keyword,
            DateTime? ngayBatDau, DateTime? ngayKetThuc, string ca,
            DateTime? gioiHanHienTai, int? danhSachMayId, CancellationToken ct)
        {
            return Task.Run(() =>
            {
                ct.ThrowIfCancellationRequested();
                if (ngayBatDau.HasValue && !ngayKetThuc.HasValue)
                    gioiHanHienTai ??= DateTime.Now;
                else
                    gioiHanHienTai = null;

                var dt = new DataTable();
                using var conn = DB_Base.OpenConnection();
                using var cmd = new SQLiteCommand(SqlMaBinHopLe + SqlGoiYLot, conn);
                cmd.Parameters.AddWithValue("@keyword", "%" + (keyword ?? string.Empty).Trim() + "%");
                GanThamSoNgayCa(cmd, ngayBatDau, ngayKetThuc, ca,
                    gioiHanHienTai, danhSachMayId);
                ct.ThrowIfCancellationRequested();
                using var adapter = new SQLiteDataAdapter(cmd);
                adapter.Fill(dt);
                ct.ThrowIfCancellationRequested();
                return dt;
            }, ct);
        }

        // Giữ nguyên phạm vi API cũ cho các màn hình khác có thể đang sử dụng.
        // Frm_NhapKhoTP_TheoNgay gọi overload nhận ngày/ca ở phía dưới.
        public static Task<DataTable> TimGoiYTenSanPhamNhapKhoAsync(string keyword, CancellationToken ct)
        {
            return Task.Run(() =>
            {
                ct.ThrowIfCancellationRequested();
                const string sql = @"
                    SELECT id, Ten, Ma
                    FROM DanhSachMaSP
                    WHERE KieuSP = 'TP'
                      AND Ten_KhongDau LIKE @keyword COLLATE NOCASE
                    ORDER BY Ten COLLATE NOCASE
                    LIMIT 50;";
                string keywordKhongDau = DG_TonKhoBTP_v02.Helper.Helper.BoDauTiengViet(
                    (keyword ?? string.Empty).Trim());
                var dt = new DataTable();
                using var conn = DB_Base.OpenConnection();
                using var cmd = new SQLiteCommand(sql, conn);
                cmd.Parameters.AddWithValue("@keyword", "%" + keywordKhongDau + "%");
                ct.ThrowIfCancellationRequested();
                using var adapter = new SQLiteDataAdapter(cmd);
                adapter.Fill(dt);
                return dt;
            }, ct);
        }

        /// <summary>
        /// Chỉ gợi ý TP có ít nhất một Mã Bin nhập kho được trong phạm vi ngày/ca.
        /// Tìm không dấu theo Ten_KhongDau; không lọc Active.
        /// </summary>
        public static Task<DataTable> TimGoiYTenSanPhamNhapKhoAsync(string keyword,
            DateTime? ngayBatDau, DateTime? ngayKetThuc, string ca,
            DateTime? gioiHanHienTai, CancellationToken ct)
            => TimGoiYTenSanPhamNhapKhoAsync(keyword, ngayBatDau, ngayKetThuc,
                ca, gioiHanHienTai, null, ct);

        public static Task<DataTable> TimGoiYTenSanPhamNhapKhoAsync(string keyword,
            DateTime? ngayBatDau, DateTime? ngayKetThuc, string ca,
            DateTime? gioiHanHienTai, int? danhSachMayId, CancellationToken ct)
        {
            return Task.Run(() =>
            {
                ct.ThrowIfCancellationRequested();
                if (ngayBatDau.HasValue && !ngayKetThuc.HasValue)
                    gioiHanHienTai ??= DateTime.Now;
                else
                    gioiHanHienTai = null;

                string keywordKhongDau = DG_TonKhoBTP_v02.Helper.Helper.BoDauTiengViet(
                    (keyword ?? string.Empty).Trim());
                var dt = new DataTable();
                using var conn = DB_Base.OpenConnection();
                using var cmd = new SQLiteCommand(SqlMaBinHopLe + SqlGoiYTenSanPham, conn);
                cmd.Parameters.AddWithValue("@keyword", "%" + keywordKhongDau + "%");
                GanThamSoNgayCa(cmd, ngayBatDau, ngayKetThuc, ca,
                    gioiHanHienTai, danhSachMayId);
                ct.ThrowIfCancellationRequested();
                using var adapter = new SQLiteDataAdapter(cmd);
                adapter.Fill(dt);
                ct.ThrowIfCancellationRequested();
                return dt;
            }, ct);
        }

        /// <summary>
        /// Tìm các TTCuonDay_CD còn lại theo bộ lọc ngày tùy chọn/ca/sản phẩm để nhập kho hàng loạt.
        /// Chỉ trả MaBin có CongDoan=5, ChieuDaiSau>0 và tổng mét chi tiết còn lại
        /// khớp ChieuDaiSau. MaBin lệch dữ liệu được đưa vào MaBinBatThuong và không trả item.
        /// </summary>
        public static DG_TonKhoBTP_v02.Models.NhapKhoTheoNgaySearchResult TimKiemNhapKhoTheoNgay(
            DateTime? ngayBatDau,
            DateTime? ngayKetThuc,
            string ca,
            long? danhSachSpId = null,
            DateTime? gioiHanHienTai = null,
            long? ttThanhPhamId = null,
            int? danhSachMayId = null)
        {
            if (ngayBatDau.HasValue && ngayKetThuc.HasValue
                && ngayBatDau.Value.Date > ngayKetThuc.Value.Date)
                throw new ArgumentException("Ngày bắt đầu không được lớn hơn ngày kết thúc.");

            // Trường hợp chỉ chọn ngày bắt đầu: giới hạn đến thời điểm tìm kiếm.
            // UI truyền chính xác thời điểm click để những lần refresh giữ cùng mốc.
            if (ngayBatDau.HasValue && !ngayKetThuc.HasValue)
            {
                gioiHanHienTai ??= DateTime.Now;
                if (ngayBatDau.Value.Date > gioiHanHienTai.Value)
                    throw new ArgumentException("Ngày bắt đầu không được ở tương lai.");
            }
            else
            {
                gioiHanHienTai = null;
            }

            var result = new DG_TonKhoBTP_v02.Models.NhapKhoTheoNgaySearchResult();

            // Dùng đúng biểu thức chuẩn hóa/ngày của cả hai truy vấn gợi ý.
            string ngayFilter = SqlLocNgay;

            string sourceCte = SourceRemainingCte;

            // LOT làm ở Ghép lõi có thể mang mã tồn kho Bọc vỏ mà chưa có nguồn cuộn.
            string summarySql = sourceCte + @"
                SELECT
                    tp.id AS TTThanhPham_ID,
                    tp.MaBin,
                    sp.Ma AS MaSP,
                    sp.Ten AS TenSP,
                    tp.ChieuDaiSau,
                    clv.NgayKetThuc AS Ngay,
                    clv.Ca,
                    COALESCE(SUM(CASE WHEN sr.SoLuongCon>0 THEN sr.SoLuongCon * sr.ChieuDai1Cuon ELSE 0 END),0) AS TongMetChiTietCon,
                    COALESCE(SUM(CASE WHEN sr.SoLuongCon>0 THEN 1 ELSE 0 END),0) AS SoDongCon,
                    COALESCE(SUM(CASE WHEN sr.SoLuongCon>0 AND sr.TTLoHopLe=0 THEN 1 ELSE 0 END),0) AS SoDongLoKhongHopLe
                FROM TTThanhPham tp
                INNER JOIN DanhSachMaSP sp ON sp.id=tp.DanhSachSP_ID
                INNER JOIN ThongTinCaLamViec clv ON clv.TTThanhPham_id=tp.id
                LEFT JOIN source_remaining sr ON sr.TTThanhPham_ID=tp.id
                WHERE tp.Temp=0
                  AND tp.CongDoan=5
                  AND tp.ChieuDaiSau>0
                  AND (sr.TTCuonDay_CD_ID IS NOT NULL
                       OR tp.id NOT IN " + CongDoanThanhPham_DB.DanhSachIdCoChiTietGhepLoiSql + @")
" + ngayFilter + SqlLocMayBocVo + @"
                  AND (@ToanBoCa=1 OR clv.Ca=@Ca)
                  AND (@DanhSachSpId IS NULL OR tp.DanhSachSP_ID = @DanhSachSpId)
                  AND (@TTThanhPhamId IS NULL OR tp.id = @TTThanhPhamId)
                GROUP BY tp.id,tp.MaBin,sp.Ma,sp.Ten,tp.ChieuDaiSau,clv.NgayKetThuc,clv.Ca
                ORDER BY clv.NgayKetThuc,tp.MaBin;";

            var validIds = new HashSet<long>();
            using (var conn = DB_Base.OpenConnection())
            using (var cmd = new SQLiteCommand(summarySql, conn))
            {
                GanThamSoNgayCa(cmd, ngayBatDau, ngayKetThuc, ca,
                    gioiHanHienTai, danhSachMayId);

                cmd.Parameters.AddWithValue(
                    "@DanhSachSpId",
                    danhSachSpId.HasValue
                        ? (object)danhSachSpId.Value
                        : DBNull.Value);

                cmd.Parameters.AddWithValue("@TTThanhPhamId",
                    ttThanhPhamId.HasValue ? (object)ttThanhPhamId.Value : DBNull.Value);

                using SQLiteDataReader reader = cmd.ExecuteReader();
                while (reader.Read())
                {
                    long id = Convert.ToInt64(reader["TTThanhPham_ID"]);
                    string maBin = Convert.ToString(reader["MaBin"]) ?? string.Empty;
                    double chieuDaiSau = Convert.ToDouble(reader["ChieuDaiSau"]);
                    double tongChiTietCon = Convert.ToDouble(reader["TongMetChiTietCon"]);
                    int soDongCon = Convert.ToInt32(reader["SoDongCon"]);
                    int soDongLoKhongHopLe = Convert.ToInt32(reader["SoDongLoKhongHopLe"]);

                    bool hopLe = soDongCon > 0
                        && soDongLoKhongHopLe == 0
                        && Math.Abs(chieuDaiSau - tongChiTietCon) <= 0.000001d;

                    if (hopLe)
                        validIds.Add(id);
                    else if (!result.MaBinBatThuong.Contains(maBin))
                        result.MaBinBatThuong.Add(maBin);
                }
            }

            if (validIds.Count == 0)
                return result;

            string[] paramNames = validIds.Select((_, i) => "@id" + i).ToArray();
            string detailSql = sourceCte + @"
                SELECT
                    tp.id AS TTThanhPham_ID,
                    clv.NgayKetThuc AS Ngay,
                    clv.Ca,
                    COALESCE(NULLIF(TRIM(may.TenMay), ''), NULLIF(TRIM(clv.May), ''), '') AS May,
                    tp.MaBin,
                    sp.Ma AS MaSP,
                    sp.Ten AS TenSP,
                    tp.ChieuDaiSau,
                    sr.TTCuonDay_CD_ID,
                    sr.TTLo_ID,
                    sr.KichThuocLo,
                    sr.TTLoHopLe,
                    sr.SoLuongCon,
                    sr.ChieuDai1Cuon,
                    sr.SoDau,
                    sr.SoCuoi,
                    sr.GhiChu
                FROM TTThanhPham tp
                INNER JOIN DanhSachMaSP sp ON sp.id=tp.DanhSachSP_ID
                INNER JOIN ThongTinCaLamViec clv ON clv.TTThanhPham_id=tp.id
                LEFT JOIN DanhSachMay may ON may.id=clv.DanhSachMay_ID
                    AND may.DanhSachCongDoan_MaCongDoan=5
                INNER JOIN source_remaining sr ON sr.TTThanhPham_ID=tp.id AND sr.SoLuongCon>0
                WHERE tp.Temp=0
                  AND tp.id IN (" + string.Join(",", paramNames) + @")
" + ngayFilter + SqlLocMayBocVo + @"
                  AND (@ToanBoCa=1 OR clv.Ca=@Ca)
                  AND (@DanhSachSpId IS NULL OR tp.DanhSachSP_ID = @DanhSachSpId)
                  AND (@TTThanhPhamId IS NULL OR tp.id = @TTThanhPhamId)
                ORDER BY clv.NgayKetThuc,tp.MaBin,sr.TTCuonDay_CD_ID;";

            using (var conn = DB_Base.OpenConnection())
            using (var cmd = new SQLiteCommand(detailSql, conn))
            {
                GanThamSoNgayCa(cmd, ngayBatDau, ngayKetThuc, ca,
                    gioiHanHienTai, danhSachMayId);

                cmd.Parameters.AddWithValue(
                    "@DanhSachSpId",
                    danhSachSpId.HasValue
                        ? (object)danhSachSpId.Value
                        : DBNull.Value);

                cmd.Parameters.AddWithValue("@TTThanhPhamId",
                    ttThanhPhamId.HasValue ? (object)ttThanhPhamId.Value : DBNull.Value);

                int i = 0;
                foreach (long id in validIds)
                    cmd.Parameters.AddWithValue("@id" + i++, id);

                using SQLiteDataReader reader = cmd.ExecuteReader();
                while (reader.Read())
                {
                    result.Items.Add(new DG_TonKhoBTP_v02.Models.NhapKhoTheoNgayDong
                    {
                        TTThanhPham_ID = Convert.ToInt64(reader["TTThanhPham_ID"]),
                        Ngay = Convert.ToString(reader["Ngay"]) ?? string.Empty,
                        Ca = Convert.ToString(reader["Ca"]) ?? string.Empty,
                        May = Convert.ToString(reader["May"]) ?? string.Empty,
                        MaBin = Convert.ToString(reader["MaBin"]) ?? string.Empty,
                        MaSP = Convert.ToString(reader["MaSP"]) ?? string.Empty,
                        TenSP = Convert.ToString(reader["TenSP"]) ?? string.Empty,
                        ChieuDaiSauSnapshot = Convert.ToDouble(reader["ChieuDaiSau"]),
                        TTCuonDay_CD_ID = Convert.ToInt64(reader["TTCuonDay_CD_ID"]),
                        TTLo_ID = reader["TTLo_ID"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["TTLo_ID"]),
                        KichThuocLo = reader["KichThuocLo"] == DBNull.Value ? string.Empty : (Convert.ToString(reader["KichThuocLo"]) ?? string.Empty).Trim(),
                        TTLoHopLe = Convert.ToInt32(reader["TTLoHopLe"]) == 1,
                        SoLuongCon = Convert.ToInt32(reader["SoLuongCon"]),
                        ChieuDai1Cuon = Convert.ToInt32(reader["ChieuDai1Cuon"]),
                        SoDau = reader["SoDau"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["SoDau"]),
                        SoCuoi = reader["SoCuoi"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["SoCuoi"]),
                        GhiChu = Convert.ToString(reader["GhiChu"]) ?? string.Empty
                    });
                }
            }

            return result;
        }

        /// <summary>
        /// Lấy danh sách kích thước lô từ TTLo để đổ vào ComboBox nrChieuCaoLo.
        /// </summary>
        public static DataTable LayDanhSachKichThuocLo()
        {
            const string sql = @"
                SELECT KichThuoc
                FROM TTLo
                WHERE TRIM(IFNULL(KichThuoc, '')) <> ''
                ORDER BY CAST(KichThuoc AS REAL), KichThuoc;";

            DataTable dt = new DataTable();

            using var conn = DB_Base.OpenConnection();
            using var cmd = new SQLiteCommand(sql, conn);
            using var adapter = new SQLiteDataAdapter(cmd);
            adapter.Fill(dt);

            return dt;
        }

        /// <summary>
        /// Lấy phần TTCuonDay_CD còn chưa nhập kho của một TTThanhPham.
        /// Số cuộn trả về = SoCuon nguồn - SUM(SoCuon đã lưu trong TTCuonDay theo TTCuonDay_CD_ID).
        /// Chỉ trả các dòng còn SoCuon > 0.
        /// </summary>
        public static List<DG_TonKhoBTP_v02.Models.ThongTinCuonDay> LayTTCuonDayConLaiTheoTTThanhPhamId(long ttThanhPhamId)
        {
            var result = new List<DG_TonKhoBTP_v02.Models.ThongTinCuonDay>();
            if (ttThanhPhamId <= 0) return result;

            const string sql = @"
                SELECT
                    tcd.id AS TTCuonDay_CD_ID,
                    tcd.TTLo_ID,
                    lo.KichThuoc AS KichThuocLo,
                    CASE
                        WHEN tcd.TTLo_ID IS NULL THEN 1
                        WHEN lo.id IS NOT NULL THEN 1
                        ELSE 0
                    END AS TTLoHopLe,
                    IFNULL(tcd.SoCuon, 0) AS SoCuonNguon,
                    COALESCE(SUM(IFNULL(td.SoCuon, 0)), 0) AS SoCuonDaNhap,
                    tcd.TongChieuDai,
                    tcd.SoDau,
                    tcd.SoCuoi,
                    IFNULL(tcd.GhiChu, '') AS GhiChu
                FROM TTCuonDay_CD tcd
                INNER JOIN CD_BocVo cbv ON cbv.id = tcd.CongDoan_ID
                INNER JOIN CaiDatCDBoc cdb ON cdb.id = cbv.CaiDatCDBoc_ID
                INNER JOIN TTThanhPham tp ON tp.id = cdb.TTThanhPham_ID AND tp.Temp = 0
                LEFT JOIN TTLo lo ON lo.id = tcd.TTLo_ID
                LEFT JOIN TTCuonDay td ON td.TTCuonDay_CD_ID = tcd.id
                WHERE cdb.TTThanhPham_ID = @TTThanhPham_ID
                GROUP BY
                    tcd.id, tcd.TTLo_ID, lo.KichThuoc, lo.id,
                    tcd.SoCuon, tcd.TongChieuDai, tcd.SoDau, tcd.SoCuoi, tcd.GhiChu
                HAVING IFNULL(tcd.SoCuon, 0) - COALESCE(SUM(IFNULL(td.SoCuon, 0)), 0) > 0
                ORDER BY tcd.id;";

            using var conn = DB_Base.OpenConnection();
            using var cmd = new SQLiteCommand(sql, conn);
            cmd.Parameters.AddWithValue("@TTThanhPham_ID", ttThanhPhamId);
            using SQLiteDataReader reader = cmd.ExecuteReader();

            while (reader.Read())
            {
                int soCuonNguon = Convert.ToInt32(reader["SoCuonNguon"]);
                int soCuonDaNhap = Convert.ToInt32(reader["SoCuonDaNhap"]);
                int soCuonConLai = soCuonNguon - soCuonDaNhap;
                if (soCuonConLai <= 0) continue;

                result.Add(new DG_TonKhoBTP_v02.Models.ThongTinCuonDay
                {
                    TTCuonDay_CD_ID = Convert.ToInt64(reader["TTCuonDay_CD_ID"]),
                    TTLo_ID = reader["TTLo_ID"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["TTLo_ID"]),
                    KichThuocLo = reader["KichThuocLo"] == DBNull.Value
                        ? string.Empty
                        : (Convert.ToString(reader["KichThuocLo"]) ?? string.Empty).Trim(),
                    TTLoHopLe = Convert.ToInt32(reader["TTLoHopLe"]) == 1,
                    SoCuon = soCuonConLai,
                    // TongChieuDai của TTCuonDay_CD là chiều dài của 1 cuộn/lô.
                    TongChieuDai = Convert.ToInt32(reader["TongChieuDai"]),
                    SoDau = reader["SoDau"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["SoDau"]),
                    soCuoi = reader["SoCuoi"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["SoCuoi"]),
                    Ghichu = Convert.ToString(reader["GhiChu"]) ?? string.Empty
                });
            }

            return result;
        }

        /// <summary>
        /// Cập nhật nguồn TTCuonDay_CD từ Frm_DLCuon.
        /// Dòng đã từng nhập kho:
        /// - không được đổi TongChieuDai / TTLo_ID / SoDau / SoCuoi;
        /// - SoCuon mới không được nhỏ hơn tổng SoCuon đã nhập;
        /// - không được xoá.
        /// Dòng chưa từng nhập được phép sửa/xoá; dòng mới sẽ được thêm vào công đoạn bọc vỏ gần nhất.
        /// </summary>
        public static void CapNhatTTCuonDayCDTheoTTThanhPhamId(
            long ttThanhPhamId,
            List<DG_TonKhoBTP_v02.Models.ThongTinCuonDay> items)
        {
            if (ttThanhPhamId <= 0)
                throw new ArgumentException("TTThanhPham_ID không hợp lệ.", nameof(ttThanhPhamId));

            items = items ?? new List<DG_TonKhoBTP_v02.Models.ThongTinCuonDay>();

            const string sqlCurrent = @"
                SELECT
                    tcd.id,
                    tcd.CongDoan_ID,
                    IFNULL(tcd.SoCuon, 0) AS SoCuon,
                    tcd.TongChieuDai,
                    tcd.SoDau,
                    tcd.SoCuoi,
                    tcd.GhiChu,
                    tcd.TTLo_ID,
                    COALESCE((
                        SELECT SUM(IFNULL(td.SoCuon, 0))
                        FROM TTCuonDay td
                        WHERE td.TTCuonDay_CD_ID = tcd.id
                    ), 0) AS SoCuonDaNhap
                FROM TTCuonDay_CD tcd
                INNER JOIN CD_BocVo cbv ON cbv.id = tcd.CongDoan_ID
                INNER JOIN CaiDatCDBoc cdb ON cdb.id = cbv.CaiDatCDBoc_ID
                WHERE cdb.TTThanhPham_ID = @TTThanhPham_ID
                ORDER BY tcd.id;";

            const string sqlLatestCongDoan = @"
                SELECT cbv.id
                FROM CD_BocVo cbv
                INNER JOIN CaiDatCDBoc cdb ON cdb.id = cbv.CaiDatCDBoc_ID
                WHERE cdb.TTThanhPham_ID = @TTThanhPham_ID
                ORDER BY cbv.id DESC
                LIMIT 1;";

            const string sqlUpdateFull = @"
                UPDATE TTCuonDay_CD
                SET SoCuon = @SoCuon,
                    TongChieuDai = @TongChieuDai,
                    SoDau = @SoDau,
                    SoCuoi = @SoCuoi,
                    GhiChu = @GhiChu,
                    TTLo_ID = @TTLo_ID
                WHERE id = @id;";

            const string sqlUpdateAfterImported = @"
                UPDATE TTCuonDay_CD
                SET SoCuon = @SoCuon,
                    GhiChu = @GhiChu
                WHERE id = @id;";

            const string sqlInsert = @"
                INSERT INTO TTCuonDay_CD
                    (SoCuon, TongChieuDai, SoDau, SoCuoi, GhiChu, CongDoan_ID, TTLo_ID)
                VALUES
                    (@SoCuon, @TongChieuDai, @SoDau, @SoCuoi, @GhiChu, @CongDoan_ID, @TTLo_ID);";

            const string sqlDelete = @"DELETE FROM TTCuonDay_CD WHERE id = @id;";

            using var conn = DB_Base.OpenConnection();
            using var tran = conn.BeginTransaction();

            try
            {
                var current = new Dictionary<long, SourceEditState>();
                using (var cmd = new SQLiteCommand(sqlCurrent, conn, tran))
                {
                    cmd.Parameters.AddWithValue("@TTThanhPham_ID", ttThanhPhamId);
                    using SQLiteDataReader reader = cmd.ExecuteReader();
                    while (reader.Read())
                    {
                        long id = Convert.ToInt64(reader["id"]);
                        current[id] = new SourceEditState
                        {
                            Id = id,
                            CongDoanId = Convert.ToInt64(reader["CongDoan_ID"]),
                            SoCuon = Convert.ToInt32(reader["SoCuon"]),
                            TongChieuDai = Convert.ToInt32(reader["TongChieuDai"]),
                            SoDau = reader["SoDau"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["SoDau"]),
                            SoCuoi = reader["SoCuoi"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["SoCuoi"]),
                            TTLoId = reader["TTLo_ID"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["TTLo_ID"]),
                            SoCuonDaNhap = Convert.ToInt32(reader["SoCuonDaNhap"])
                        };
                    }
                }

                long latestCongDoanId = 0;
                using (var cmd = new SQLiteCommand(sqlLatestCongDoan, conn, tran))
                {
                    cmd.Parameters.AddWithValue("@TTThanhPham_ID", ttThanhPhamId);
                    object value = cmd.ExecuteScalar();
                    if (value != null && value != DBNull.Value)
                        latestCongDoanId = Convert.ToInt64(value);
                }

                if (latestCongDoanId <= 0 && items.Any(x => x != null && !x.TTCuonDay_CD_ID.HasValue))
                    throw new InvalidOperationException("Không tìm thấy CD_BocVo để thêm mới TTCuonDay_CD.");

                var submittedIds = new HashSet<long>();

                foreach (DG_TonKhoBTP_v02.Models.ThongTinCuonDay item in items)
                {
                    if (item == null) continue;
                    if (item.SoCuon < 0)
                        throw new InvalidOperationException("Số cuộn không được âm.");

                    if (item.TTCuonDay_CD_ID.HasValue && item.TTCuonDay_CD_ID.Value > 0)
                    {
                        long id = item.TTCuonDay_CD_ID.Value;
                        if (!current.TryGetValue(id, out SourceEditState old))
                            throw new InvalidOperationException($"TTCuonDay_CD id={id} không thuộc TTThanhPham hiện tại.");

                        submittedIds.Add(id);

                        if (item.SoCuon < old.SoCuonDaNhap)
                        {
                            throw new InvalidOperationException(
                                $"TTCuonDay_CD id={id}: đã nhập {old.SoCuonDaNhap} cuộn, " +
                                $"không thể giảm số cuộn nguồn xuống {item.SoCuon}.");
                        }

                        if (old.SoCuonDaNhap > 0)
                        {
                            bool technicalChanged =
                                item.TongChieuDai != old.TongChieuDai ||
                                item.SoDau != old.SoDau ||
                                item.soCuoi != old.SoCuoi ||
                                item.TTLo_ID != old.TTLoId;

                            if (technicalChanged)
                            {
                                throw new InvalidOperationException(
                                    $"TTCuonDay_CD id={id} đã có lịch sử nhập kho. " +
                                    "Không được đổi chiều dài, loại lô, số đầu hoặc số cuối.");
                            }

                            using var cmd = new SQLiteCommand(sqlUpdateAfterImported, conn, tran);
                            cmd.Parameters.AddWithValue("@id", id);
                            cmd.Parameters.AddWithValue("@SoCuon", item.SoCuon);
                            cmd.Parameters.AddWithValue("@GhiChu", string.IsNullOrWhiteSpace(item.Ghichu)
                                ? (object)DBNull.Value
                                : item.Ghichu.Trim());
                            cmd.ExecuteNonQuery();
                        }
                        else
                        {
                            using var cmd = new SQLiteCommand(sqlUpdateFull, conn, tran);
                            BindSourceEditParameters(cmd, item);
                            cmd.Parameters.AddWithValue("@id", id);
                            cmd.ExecuteNonQuery();
                        }
                    }
                    else
                    {
                        using var cmd = new SQLiteCommand(sqlInsert, conn, tran);
                        BindSourceEditParameters(cmd, item);
                        cmd.Parameters.AddWithValue("@CongDoan_ID", latestCongDoanId);
                        cmd.ExecuteNonQuery();
                    }
                }

                foreach (SourceEditState old in current.Values)
                {
                    if (submittedIds.Contains(old.Id)) continue;

                    if (old.SoCuonDaNhap > 0)
                    {
                        throw new InvalidOperationException(
                            $"TTCuonDay_CD id={old.Id} đã có {old.SoCuonDaNhap} cuộn được nhập kho, không thể xoá dòng nguồn.");
                    }

                    using var delete = new SQLiteCommand(sqlDelete, conn, tran);
                    delete.Parameters.AddWithValue("@id", old.Id);
                    delete.ExecuteNonQuery();
                }

                tran.Commit();
            }
            catch
            {
                tran.Rollback();
                throw;
            }
        }
        private static void BindSourceEditParameters(
            SQLiteCommand cmd,
            DG_TonKhoBTP_v02.Models.ThongTinCuonDay item)
        {
            cmd.Parameters.AddWithValue("@SoCuon", item.SoCuon);
            cmd.Parameters.AddWithValue("@TongChieuDai", item.TongChieuDai);
            cmd.Parameters.AddWithValue("@SoDau", item.SoDau.HasValue ? (object)item.SoDau.Value : DBNull.Value);
            cmd.Parameters.AddWithValue("@SoCuoi", item.soCuoi.HasValue ? (object)item.soCuoi.Value : DBNull.Value);
            cmd.Parameters.AddWithValue("@GhiChu", string.IsNullOrWhiteSpace(item.Ghichu)
                ? (object)DBNull.Value
                : item.Ghichu.Trim());
            cmd.Parameters.AddWithValue("@TTLo_ID", item.TTLo_ID.HasValue
                ? (object)item.TTLo_ID.Value
                : DBNull.Value);
        }
        private static bool TableExists(SQLiteConnection conn, SQLiteTransaction? tran, string tableName)
        {
            using var cmd = new SQLiteCommand(@"
                SELECT 1
                FROM sqlite_master
                WHERE type='table' AND name=@name
                LIMIT 1;", conn, tran);
            cmd.Parameters.AddWithValue("@name", tableName);
            object value = cmd.ExecuteScalar();
            return value != null && value != DBNull.Value;
        }

        private static bool LaCuonChan(int? soDau, int? soCuoi)
            => !soDau.HasValue && !soCuoi.HasValue;

        private static bool LaCuonLe(int? soDau, int? soCuoi)
            => soDau.HasValue && soCuoi.HasValue;

        private static void KiemTraKieuCuonHopLe(
            long ttCuonDayId,
            int soCuon,
            int chieuDai1Cuon,
            int? soDau,
            int? soCuoi)
        {
            if (soDau.HasValue != soCuoi.HasValue)
            {
                throw new InvalidOperationException(
                    $"TTCuonDay id={ttCuonDayId}: Số đầu và Số cuối phải cùng có giá trị hoặc cùng để trống.");
            }

            if (soCuon <= 0)
                throw new InvalidOperationException($"TTCuonDay id={ttCuonDayId}: số cuộn phải lớn hơn 0.");

            if (chieuDai1Cuon <= 0)
                throw new InvalidOperationException($"TTCuonDay id={ttCuonDayId}: chiều dài 1 cuộn phải lớn hơn 0.");

            if (LaCuonLe(soDau, soCuoi))
            {
                if (soCuon != 1)
                    throw new InvalidOperationException($"TTCuonDay id={ttCuonDayId}: cuộn lẻ phải có Số cuộn = 1.");

                int chieuDaiTheoMoc = Math.Abs(soCuoi.Value - soDau.Value);
                if (chieuDaiTheoMoc <= 0)
                    throw new InvalidOperationException($"TTCuonDay id={ttCuonDayId}: cuộn lẻ phải có chiều dài còn lại lớn hơn 0.");

                if (chieuDai1Cuon != chieuDaiTheoMoc)
                {
                    throw new InvalidOperationException(
                        $"TTCuonDay id={ttCuonDayId}: chiều dài 1 cuộn phải bằng ABS(Số cuối - Số đầu) = {chieuDaiTheoMoc}.");
                }
            }
        }

        /// <summary>
        /// Sau khi sửa/xoá B1, tồn cuộn chẵn thực tế của sản phẩm không được nhỏ hơn
        /// lượng các kế hoạch ACTIVE đang giữ chỗ. Không tạo bảng reservation riêng;
        /// reservation được suy ra trực tiếp từ KeHoachHang/KeHoachCatNhom.
        /// </summary>
        private static void KiemTraTonCuonChanSauThayDoi(
            SQLiteConnection conn,
            SQLiteTransaction tran,
            long ttThanhPhamId)
        {
            if (!TableExists(conn, tran, "KeHoach")
                || !TableExists(conn, tran, "KeHoachHang"))
                return;

            long danhSachMaSpId;
            using (var cmd = new SQLiteCommand(@"
                SELECT DanhSachSP_ID
                FROM TTThanhPham
                WHERE id=@TTThanhPham_ID
                LIMIT 1;", conn, tran))
            {
                cmd.Parameters.AddWithValue("@TTThanhPham_ID", ttThanhPhamId);
                object value = cmd.ExecuteScalar();
                if (value == null || value == DBNull.Value)
                    throw new InvalidOperationException($"Không xác định được sản phẩm của TTThanhPham id={ttThanhPhamId}.");
                danhSachMaSpId = Convert.ToInt64(value);
            }

            int tongCuonChanNhap;
            using (var cmd = new SQLiteCommand(@"
                SELECT COALESCE(SUM(IFNULL(td.SoCuon,0)),0)
                FROM TTCuonDay td
                INNER JOIN TTNhapKhoTP nk ON nk.id = td.ThongTinNhapKho_ID
                INNER JOIN TTThanhPham tp ON tp.id = nk.TTThanhPham_ID
                WHERE tp.DanhSachSP_ID = @DanhSachMaSP_ID
                  AND td.SoDau IS NULL
                  AND td.SoCuoi IS NULL;", conn, tran))
            {
                cmd.Parameters.AddWithValue("@DanhSachMaSP_ID", danhSachMaSpId);
                tongCuonChanNhap = Convert.ToInt32(cmd.ExecuteScalar());
            }

            int daLayNguyen = 0;
            if (TableExists(conn, tran, "LichSuLayCuon"))
            {
                using var cmd = new SQLiteCommand(@"
                    SELECT COALESCE(SUM(IFNULL(ls.SoLuong,0)),0)
                    FROM LichSuLayCuon ls
                    INNER JOIN TTCuonDay td ON td.id = ls.TTCuonDay_ID
                    INNER JOIN TTNhapKhoTP nk ON nk.id = td.ThongTinNhapKho_ID
                    INNER JOIN TTThanhPham tp ON tp.id = nk.TTThanhPham_ID
                    WHERE tp.DanhSachSP_ID = @DanhSachMaSP_ID
                      AND td.SoDau IS NULL
                      AND td.SoCuoi IS NULL;", conn, tran);
                cmd.Parameters.AddWithValue("@DanhSachMaSP_ID", danhSachMaSpId);
                daLayNguyen = Convert.ToInt32(cmd.ExecuteScalar());
            }

            int daChuyenThanhLe = 0;
            if (TableExists(conn, tran, "TonCuonLe"))
            {
                using var cmd = new SQLiteCommand(@"
                    SELECT COUNT(*)
                    FROM TonCuonLe tl
                    INNER JOIN TTCuonDay td ON td.id = tl.TTCuonDay_ID
                    INNER JOIN TTNhapKhoTP nk ON nk.id = td.ThongTinNhapKho_ID
                    INNER JOIN TTThanhPham tp ON tp.id = nk.TTThanhPham_ID
                    WHERE tp.DanhSachSP_ID = @DanhSachMaSP_ID
                      AND td.SoDau IS NULL
                      AND td.SoCuoi IS NULL;", conn, tran);
                cmd.Parameters.AddWithValue("@DanhSachMaSP_ID", danhSachMaSpId);
                daChuyenThanhLe = Convert.ToInt32(cmd.ExecuteScalar());
            }

            int tonThucTe = tongCuonChanNhap - daLayNguyen - daChuyenThanhLe;
            if (tonThucTe < 0) tonThucTe = 0;

            string lichSuLaySubquery = TableExists(conn, tran, "LichSuLayCuon")
                ? "COALESCE((SELECT SUM(IFNULL(ls.SoLuong,0)) FROM LichSuLayCuon ls WHERE ls.KeHoachHang_ID = kh.id),0)"
                : "0";

            int datTruocLayNguyen;
            string sqlDatTruocLay = $@"
                SELECT COALESCE(SUM(
                    CASE
                        WHEN kh.SoLuongCuonCanLay - ({lichSuLaySubquery}) > 0
                            THEN kh.SoLuongCuonCanLay - ({lichSuLaySubquery})
                        ELSE 0
                    END
                ),0)
                FROM KeHoachHang kh
                INNER JOIN KeHoach k ON k.id = kh.KeHoach_ID
                WHERE kh.DanhSachMaSP_ID = @DanhSachMaSP_ID
                  AND k.TrangThai = 'ACTIVE';";
            using (var cmd = new SQLiteCommand(sqlDatTruocLay, conn, tran))
            {
                cmd.Parameters.AddWithValue("@DanhSachMaSP_ID", danhSachMaSpId);
                datTruocLayNguyen = Convert.ToInt32(cmd.ExecuteScalar());
            }

            int datTruocDeCat = 0;
            if (TableExists(conn, tran, "KeHoachCatNhom")
                && TableExists(conn, tran, "KeHoachCatChiTiet"))
            {
                string chiTietChuaLamExpr = TableExists(conn, tran, "LichSuCat")
                    ? @"EXISTS (
                            SELECT 1
                            FROM KeHoachCatChiTiet ct
                            WHERE ct.KeHoachCatNhom_ID = n.id
                              AND NOT EXISTS (
                                  SELECT 1 FROM LichSuCat lc
                                  WHERE lc.KeHoachCatChiTiet_ID = ct.id
                              )
                        )"
                    : @"EXISTS (
                            SELECT 1
                            FROM KeHoachCatChiTiet ct
                            WHERE ct.KeHoachCatNhom_ID = n.id
                        )";

                string sql = $@"
                    SELECT COUNT(*)
                    FROM KeHoachCatNhom n
                    INNER JOIN KeHoachHang kh ON kh.id = n.KeHoachHang_ID
                    INNER JOIN KeHoach k ON k.id = kh.KeHoach_ID
                    WHERE kh.DanhSachMaSP_ID = @DanhSachMaSP_ID
                      AND k.TrangThai = 'ACTIVE'
                      AND n.TonCuonLe_ID IS NULL
                      AND {chiTietChuaLamExpr};";

                using var cmd = new SQLiteCommand(sql, conn, tran);
                cmd.Parameters.AddWithValue("@DanhSachMaSP_ID", danhSachMaSpId);
                datTruocDeCat = Convert.ToInt32(cmd.ExecuteScalar());
            }

            int datTruoc = datTruocLayNguyen + datTruocDeCat;
            if (tonThucTe < datTruoc)
            {
                throw new InvalidOperationException(
                    $"Không thể cập nhật do đã có kế hoạch cắt/xuất.");
            }
        }

        private static Dictionary<long, TTCuonDayEditState> LayTrangThaiTTCuonDayDeSua(
            SQLiteConnection conn,
            SQLiteTransaction tran,
            long idNhapKho)
        {
            bool coBangLichSuCatDay = TableExists(conn, tran, "LichSuCatDay");
            bool coBangTTXuatKho = TableExists(conn, tran, "TTXuatKho");
            bool coBangLichSuLayCuon = TableExists(conn, tran, "LichSuLayCuon");
            bool coBangTonCuonLe = TableExists(conn, tran, "TonCuonLe");
            bool coBangKeHoachCatNhom = TableExists(conn, tran, "KeHoachCatNhom");
            bool coBangLichSuCatMoi = TableExists(conn, tran, "LichSuCat");

            string lichSuCatExpr = coBangLichSuCatDay
                ? "EXISTS(SELECT 1 FROM LichSuCatDay ls WHERE ls.TTCuonDay_ID = td.id LIMIT 1)"
                : "0";
            string xuatKhoExpr = coBangTTXuatKho
                ? "EXISTS(SELECT 1 FROM TTXuatKho xk WHERE xk.TTCuonDay_ID = td.id LIMIT 1)"
                : "0";
            string lichSuLayCuonExpr = coBangLichSuLayCuon
                ? "EXISTS(SELECT 1 FROM LichSuLayCuon ls WHERE ls.TTCuonDay_ID = td.id LIMIT 1)"
                : "0";
            string keHoachCatMoiExpr = coBangTonCuonLe && coBangKeHoachCatNhom
                ? @"EXISTS(
                        SELECT 1
                        FROM TonCuonLe tl
                        INNER JOIN KeHoachCatNhom n ON n.TonCuonLe_ID = tl.id
                        WHERE tl.TTCuonDay_ID = td.id
                        LIMIT 1
                    )"
                : "0";
            string lichSuCatMoiExpr = coBangTonCuonLe && coBangLichSuCatMoi
                ? @"EXISTS(
                        SELECT 1
                        FROM TonCuonLe tl
                        INNER JOIN LichSuCat lc ON lc.TonCuonLe_ID = tl.id
                        WHERE tl.TTCuonDay_ID = td.id
                        LIMIT 1
                    )"
                : "0";

            string sql = $@"
                SELECT
                    td.id,
                    td.TTCuonDay_CD_ID,
                    IFNULL(td.SoCuon, 0) AS SoCuon,
                    IFNULL(td.ChieuDai_1cuon, 0) AS ChieuDai_1cuon,
                    td.SoDau,
                    td.SoCuoi,
                    td.TTLo_ID,
                    IFNULL(td.GhiChu, '') AS GhiChu,
                    CASE WHEN {lichSuCatExpr} THEN 1 ELSE 0 END AS CoLichSuCatDay,
                    CASE WHEN {xuatKhoExpr} THEN 1 ELSE 0 END AS CoTTXuatKho,
                    CASE WHEN {lichSuLayCuonExpr} THEN 1 ELSE 0 END AS CoLichSuLayCuon,
                    CASE WHEN {keHoachCatMoiExpr} THEN 1 ELSE 0 END AS CoKeHoachCatMoi,
                    CASE WHEN {lichSuCatMoiExpr} THEN 1 ELSE 0 END AS CoLichSuCatMoi
                FROM TTCuonDay td
                WHERE td.ThongTinNhapKho_ID = @HeaderId
                ORDER BY td.id;";

            var result = new Dictionary<long, TTCuonDayEditState>();
            using var cmd = new SQLiteCommand(sql, conn, tran);
            cmd.Parameters.AddWithValue("@HeaderId", idNhapKho);
            using SQLiteDataReader reader = cmd.ExecuteReader();
            while (reader.Read())
            {
                var item = new TTCuonDayEditState
                {
                    Id = Convert.ToInt64(reader["id"]),
                    SourceId = reader["TTCuonDay_CD_ID"] == DBNull.Value
                        ? (long?)null
                        : Convert.ToInt64(reader["TTCuonDay_CD_ID"]),
                    SoCuon = Convert.ToInt32(reader["SoCuon"]),
                    ChieuDai1Cuon = Convert.ToInt32(reader["ChieuDai_1cuon"]),
                    SoDau = reader["SoDau"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["SoDau"]),
                    SoCuoi = reader["SoCuoi"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["SoCuoi"]),
                    TTLoId = reader["TTLo_ID"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["TTLo_ID"]),
                    GhiChu = Convert.ToString(reader["GhiChu"]) ?? string.Empty,
                    CoLichSuCatDay = Convert.ToInt32(reader["CoLichSuCatDay"]) == 1,
                    CoTTXuatKho = Convert.ToInt32(reader["CoTTXuatKho"]) == 1,
                    CoLichSuLayCuon = Convert.ToInt32(reader["CoLichSuLayCuon"]) == 1,
                    CoKeHoachCatMoi = Convert.ToInt32(reader["CoKeHoachCatMoi"]) == 1,
                    CoLichSuCatMoi = Convert.ToInt32(reader["CoLichSuCatMoi"]) == 1
                };
                result[item.Id] = item;
            }

            return result;
        }

        // ════════════════════════════════════════════════════════════════════════
        // CHỨC NĂNG 1 – NHẬP KHO (INSERT TTNhapKho + TTCuonDay), trả về id vừa tạo
        // ════════════════════════════════════════════════════════════════════════

        /// <summary>
        /// INSERT một bản ghi vào TTNhapKho, sau đó INSERT từng dòng cuộn/lô
        /// vào TTCuonDay (ThongTinNhapKho_ID = id vừa tạo), và cập nhật TTThanhPham.
        /// Toàn bộ thực hiện trong 1 transaction – ném ngoại lệ nếu thất bại.
        /// </summary>
        /// <param name="model">Thông tin header nhập kho.</param>
        /// <param name="dsCuon">
        /// Danh sách cuộn / lô chi tiết (từ Frm_DLCuon).
        /// Không được null; có thể rỗng nếu người dùng chưa nhập chi tiết.
        /// </param>
        /// <returns>id (rowid) của bản ghi TTNhapKho vừa tạo.</returns>
        public static long NhapKho(
            DG_TonKhoBTP_v02.Models.NhapKho_Model model,
            List<DG_TonKhoBTP_v02.Models.ThongTinCuonDay> dsCuon)
        {
            if (model == null) throw new ArgumentNullException(nameof(model));
            if (model.TTThanhPham_ID <= 0)
                throw new ArgumentException("TTThanhPham_ID không hợp lệ.", nameof(model));
            if (dsCuon == null || dsCuon.Count == 0)
                throw new InvalidOperationException("Không có dữ liệu cuộn/lô để nhập kho.");

            if (dsCuon.Any(x => x == null || !x.TTCuonDay_CD_ID.HasValue || x.TTCuonDay_CD_ID.Value <= 0))
                throw new InvalidOperationException("Có dòng cuộn/lô không xác định được TTCuonDay_CD_ID nguồn.");

            double tongNhapLanNay = dsCuon.Sum(x => (double)x.SoCuon * x.TongChieuDai);
            if (tongNhapLanNay <= 0)
                throw new InvalidOperationException("Tổng chiều dài nhập kho phải lớn hơn 0.");
            if (tongNhapLanNay - model.SoMet > 0.000001d)
                throw new InvalidOperationException(
                    $"Tổng chiều dài trên danh sách ({tongNhapLanNay:G}) lớn hơn chiều dài còn lại ({model.SoMet:G}).");

            const string sqlGetThanhPham = @"
                SELECT ChieuDaiSau, MaBin
                FROM TTThanhPham
                WHERE id = @id AND Temp = 0
                LIMIT 1;";

            // Mỗi lần bấm btnNhapKho luôn tạo một TTNhapKhoTP mới (phiếu nhập sản xuất: LoaiNhapKho = SAN_XUAT).
            const string sqlInsertHeader = @"
                INSERT INTO TTNhapKhoTP
                    (NgayNhapKho, SoBB, TTThanhPham_ID, TenSP, TongChieuDai, GhiChu, NguoiLam, LoaiNhapKho)
                VALUES
                    (@NgayNhapKho, @SoBB, @TTThanhPham_ID, @TenSP, @TongChieuDai, @GhiChu, @NguoiLam, 'SAN_XUAT');
                SELECT last_insert_rowid();";

            const string sqlGetSource = @"
                SELECT
                    cd.id,
                    IFNULL(cd.SoCuon, 0) AS SoCuonNguon,
                    cd.TongChieuDai,
                    cd.SoDau,
                    cd.SoCuoi,
                    cd.TTLo_ID,
                    COALESCE((
                        SELECT SUM(IFNULL(td.SoCuon, 0))
                        FROM TTCuonDay td
                        WHERE td.TTCuonDay_CD_ID = cd.id
                    ), 0) AS SoCuonDaNhap
                FROM TTCuonDay_CD cd
                INNER JOIN CD_BocVo cbv ON cbv.id = cd.CongDoan_ID
                INNER JOIN CaiDatCDBoc cdb ON cdb.id = cbv.CaiDatCDBoc_ID
                WHERE cd.id = @TTCuonDay_CD_ID
                  AND cdb.TTThanhPham_ID = @TTThanhPham_ID
                LIMIT 1;";

            const string sqlInsertDetail = @"
                INSERT INTO TTCuonDay
                    (SoCuon, ChieuDai_1cuon, SoDau, SoCuoi, GhiChu,
                     ThongTinNhapKho_ID, LoaiDon, KhachHang, TenDuAn,
                     TTLo_ID, Ngay, TTCuonDay_CD_ID)
                VALUES
                    (@SoCuon, @ChieuDai_1cuon, @SoDau, @SoCuoi, @GhiChu,
                     @ThongTinNhapKho_ID, NULL, NULL, NULL,
                     @TTLo_ID, @Ngay, @TTCuonDay_CD_ID);
                SELECT last_insert_rowid();";

            const string sqlCheckTonCuonLe = @"
                SELECT id
                FROM TonCuonLe
                WHERE MaCuon = @MaCuon
                LIMIT 1;";

            const string sqlInsertTonCuonLe = @"
                INSERT INTO TonCuonLe
                    (MaCuon, TTThanhPham_ID, TTCuonDay_ID, SoDau, SoCuoi, TrangThai, GhiChu)
                VALUES
                    (@MaCuon, @TTThanhPham_ID, @TTCuonDay_ID, @SoDau, @SoCuoi, 'ACTIVE', @GhiChu);";

            const string sqlUpdateThanhPham = @"
                UPDATE TTThanhPham
                SET KhoiLuongSau = NULL,
                    ChieuDaiSau = CASE
                        WHEN @ChieuDaiConLai < 0 THEN 0
                        ELSE @ChieuDaiConLai
                    END,
                    NhapKho = 1
                WHERE id = @id AND Temp = 0;";

            using var conn = DB_Base.OpenConnection();
            using var tran = conn.BeginTransaction();

            try
            {
                long headerId;

                // Tạo header mới trước để giữ đúng nghĩa: 1 lần btnNhapKho = 1 TTNhapKhoTP.
                using (var insertHeader = new SQLiteCommand(sqlInsertHeader, conn, tran))
                {
                    insertHeader.Parameters.AddWithValue("@NgayNhapKho",
                        string.IsNullOrWhiteSpace(model.Ngay) ? (object)DBNull.Value : model.Ngay);
                    insertHeader.Parameters.AddWithValue("@SoBB", model.SoBB > 0 ? (object)model.SoBB : DBNull.Value);
                    insertHeader.Parameters.AddWithValue("@TTThanhPham_ID", model.TTThanhPham_ID);
                    insertHeader.Parameters.AddWithValue("@TenSP", model.TenSP ?? string.Empty);
                    insertHeader.Parameters.AddWithValue("@TongChieuDai", model.SoMet);
                    insertHeader.Parameters.AddWithValue("@GhiChu", model.GhiChu ?? string.Empty);
                    insertHeader.Parameters.AddWithValue("@NguoiLam", model.NguoiLam ?? string.Empty);
                    headerId = Convert.ToInt64(insertHeader.ExecuteScalar());
                }

                // Header INSERT đã đưa transaction vào trạng thái ghi.
                // Sau đó kiểm tra lại ChieuDaiSau để tránh dùng snapshot cũ khi có phiên nhập kho đồng thời.
                // Đồng thời lấy MaBin để dùng làm MaCuon khi dòng nhập kho là cuộn lẻ.
                string maBinThanhPham;
                using (var getTp = new SQLiteCommand(sqlGetThanhPham, conn, tran))
                {
                    getTp.Parameters.AddWithValue("@id", model.TTThanhPham_ID);
                    using SQLiteDataReader reader = getTp.ExecuteReader();
                    if (!reader.Read())
                        throw new InvalidOperationException($"Không tìm thấy TTThanhPham id={model.TTThanhPham_ID}.");

                    double chieuDaiSauHienTai = Convert.ToDouble(reader["ChieuDaiSau"]);
                    maBinThanhPham = Convert.ToString(reader["MaBin"])?.Trim() ?? string.Empty;

                    if (Math.Abs(chieuDaiSauHienTai - model.SoMet) > 0.000001d)
                    {
                        throw new InvalidOperationException(
                            $"Chiều dài còn lại của MaBin đã thay đổi từ {model.SoMet:G} thành {chieuDaiSauHienTai:G}. " +
                            "Vui lòng tải lại MaBin trước khi nhập kho.");
                    }
                }

                bool coCuonLeCanTao = dsCuon.Any(x => x != null && x.SoDau.HasValue && x.soCuoi.HasValue);
                if (coCuonLeCanTao && !TableExists(conn, tran, "TonCuonLe"))
                {
                    throw new InvalidOperationException(
                        "Không tìm thấy bảng TonCuonLe. Vui lòng cập nhật database theo schema tồn kho mới trước khi nhập cuộn lẻ.");
                }

                using var getSource = new SQLiteCommand(sqlGetSource, conn, tran);
                getSource.Parameters.Add("@TTCuonDay_CD_ID", DbType.Int64);
                getSource.Parameters.Add("@TTThanhPham_ID", DbType.Int64);

                using var insertDetail = new SQLiteCommand(sqlInsertDetail, conn, tran);
                insertDetail.Parameters.Add("@SoCuon", DbType.Int32);
                insertDetail.Parameters.Add("@ChieuDai_1cuon", DbType.Int32);
                insertDetail.Parameters.Add("@SoDau", DbType.Int32);
                insertDetail.Parameters.Add("@SoCuoi", DbType.Int32);
                insertDetail.Parameters.Add("@GhiChu", DbType.String);
                insertDetail.Parameters.Add("@ThongTinNhapKho_ID", DbType.Int64);
                insertDetail.Parameters.Add("@TTLo_ID", DbType.Int32);
                insertDetail.Parameters.Add("@Ngay", DbType.String);
                insertDetail.Parameters.Add("@TTCuonDay_CD_ID", DbType.Int64);

                using var checkTonCuonLe = new SQLiteCommand(sqlCheckTonCuonLe, conn, tran);
                checkTonCuonLe.Parameters.Add("@MaCuon", DbType.String);

                using var insertTonCuonLe = new SQLiteCommand(sqlInsertTonCuonLe, conn, tran);
                insertTonCuonLe.Parameters.Add("@MaCuon", DbType.String);
                insertTonCuonLe.Parameters.Add("@TTThanhPham_ID", DbType.Int64);
                insertTonCuonLe.Parameters.Add("@TTCuonDay_ID", DbType.Int64);
                insertTonCuonLe.Parameters.Add("@SoDau", DbType.Int32);
                insertTonCuonLe.Parameters.Add("@SoCuoi", DbType.Int32);
                insertTonCuonLe.Parameters.Add("@GhiChu", DbType.String);

                double tongNhapThucTe = 0;

                foreach (DG_TonKhoBTP_v02.Models.ThongTinCuonDay requested in dsCuon)
                {
                    long sourceId = requested.TTCuonDay_CD_ID.Value;
                    getSource.Parameters["@TTCuonDay_CD_ID"].Value = sourceId;
                    getSource.Parameters["@TTThanhPham_ID"].Value = model.TTThanhPham_ID;

                    int soCuonNguon;
                    int soCuonDaNhap;
                    int chieuDai1Cuon;
                    int? soDau;
                    int? soCuoi;
                    object ttLoId;

                    using (SQLiteDataReader reader = getSource.ExecuteReader())
                    {
                        if (!reader.Read())
                            throw new InvalidOperationException(
                                $"Không tìm thấy TTCuonDay_CD id={sourceId} thuộc TTThanhPham id={model.TTThanhPham_ID}.");

                        soCuonNguon = reader["SoCuonNguon"] == DBNull.Value ? 0 : Convert.ToInt32(reader["SoCuonNguon"]);
                        soCuonDaNhap = reader["SoCuonDaNhap"] == DBNull.Value ? 0 : Convert.ToInt32(reader["SoCuonDaNhap"]);
                        chieuDai1Cuon = Convert.ToInt32(reader["TongChieuDai"]);
                        soDau = reader["SoDau"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["SoDau"]);
                        soCuoi = reader["SoCuoi"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["SoCuoi"]);
                        ttLoId = reader["TTLo_ID"] == DBNull.Value ? (object)DBNull.Value : Convert.ToInt32(reader["TTLo_ID"]);
                    }

                    int soCuonConLai = soCuonNguon - soCuonDaNhap;
                    if (soCuonConLai < 0) soCuonConLai = 0;

                    if (requested.SoCuon <= 0)
                        throw new InvalidOperationException($"TTCuonDay_CD id={sourceId}: số cuộn nhập phải lớn hơn 0.");

                    if (requested.SoCuon > soCuonConLai)
                    {
                        throw new InvalidOperationException(
                            $"Thông tin cuộn/lô đã thay đổi. TTCuonDay_CD id={sourceId}: " +
                            $"muốn nhập {requested.SoCuon} cuộn nhưng chỉ còn {soCuonConLai} cuộn. " +
                            "Vui lòng tải lại dữ liệu.");
                    }

                    insertDetail.Parameters["@SoCuon"].Value = requested.SoCuon;
                    insertDetail.Parameters["@ChieuDai_1cuon"].Value = chieuDai1Cuon;

                    // Trạng thái trên UI là trạng thái cuối cần ghi. Không dùng ?? fallback vì
                    // thao tác đảo chiều hợp lệ có thể tạo NULL <=> số.
                    int? soDauFinal = requested.SoDau;
                    int? soCuoiFinal = requested.soCuoi;

                    // Quy ước tồn kho mới:
                    // - Cuộn chẵn: SoDau = NULL và SoCuoi = NULL.
                    // - Cuộn lẻ:   SoDau != NULL và SoCuoi != NULL, SoCuon = 1.
                    // NULL một phía là dữ liệu bất thường, không cho phép ghi xuống kho.
                    bool coSoDau = soDauFinal.HasValue;
                    bool coSoCuoi = soCuoiFinal.HasValue;
                    if (coSoDau != coSoCuoi)
                    {
                        throw new InvalidOperationException(
                            $"TTCuonDay_CD id={sourceId}: Số đầu và Số cuối phải cùng có giá trị hoặc cùng để trống.");
                    }

                    bool laCuonLe = coSoDau && coSoCuoi;
                    if (laCuonLe && requested.SoCuon != 1)
                    {
                        throw new InvalidOperationException(
                            $"TTCuonDay_CD id={sourceId}: cuộn lẻ phải có Số cuộn = 1.");
                    }

                    if (laCuonLe && chieuDai1Cuon != Math.Abs(soDauFinal.Value - soCuoiFinal.Value))
                    {
                        throw new InvalidOperationException(
                            $"TTCuonDay_CD id={sourceId}: chiều dài cuộn lẻ phải bằng ABS(Số đầu - Số cuối).");
                    }

                    insertDetail.Parameters["@SoDau"].Value = soDauFinal.HasValue ? (object)soDauFinal.Value : DBNull.Value;
                    insertDetail.Parameters["@SoCuoi"].Value = soCuoiFinal.HasValue ? (object)soCuoiFinal.Value : DBNull.Value;
                    insertDetail.Parameters["@GhiChu"].Value = requested.Ghichu ?? string.Empty;
                    insertDetail.Parameters["@ThongTinNhapKho_ID"].Value = headerId;
                    insertDetail.Parameters["@TTLo_ID"].Value = ttLoId;
                    insertDetail.Parameters["@Ngay"].Value = string.IsNullOrWhiteSpace(model.Ngay)
                        ? (object)DBNull.Value
                        : model.Ngay;
                    insertDetail.Parameters["@TTCuonDay_CD_ID"].Value = sourceId;

                    tongNhapThucTe += (double)requested.SoCuon * chieuDai1Cuon;
                    if (tongNhapThucTe - model.SoMet > 0.000001d)
                    {
                        throw new InvalidOperationException(
                            $"Tổng chiều dài thực tế theo TTCuonDay_CD ({tongNhapThucTe:G}) " +
                            $"lớn hơn chiều dài còn lại ({model.SoMet:G}). Vui lòng tải lại dữ liệu.");
                    }

                    long ttCuonDayId = Convert.ToInt64(insertDetail.ExecuteScalar());

                    // Chỉ cuộn lẻ mới được quản lý riêng trong TonCuonLe.
                    // Cuộn chẵn tiếp tục được quản lý theo số lượng trên TTCuonDay.
                    if (laCuonLe)
                    {
                        if (string.IsNullOrWhiteSpace(maBinThanhPham))
                        {
                            throw new InvalidOperationException(
                                $"TTThanhPham id={model.TTThanhPham_ID}: MaBin trống, không thể tạo TonCuonLe.");
                        }

                        checkTonCuonLe.Parameters["@MaCuon"].Value = maBinThanhPham;
                        object tonCuonLeDaCo = checkTonCuonLe.ExecuteScalar();
                        if (tonCuonLeDaCo != null && tonCuonLeDaCo != DBNull.Value)
                        {
                            throw new InvalidOperationException(
                                $"MaBin '{maBinThanhPham}' đã tồn tại trong TonCuonLe, không thể tạo thêm một cuộn lẻ cùng mã.");
                        }

                        insertTonCuonLe.Parameters["@MaCuon"].Value = maBinThanhPham;
                        insertTonCuonLe.Parameters["@TTThanhPham_ID"].Value = model.TTThanhPham_ID;
                        insertTonCuonLe.Parameters["@TTCuonDay_ID"].Value = ttCuonDayId;
                        insertTonCuonLe.Parameters["@SoDau"].Value = soDauFinal.Value;
                        insertTonCuonLe.Parameters["@SoCuoi"].Value = soCuoiFinal.Value;
                        insertTonCuonLe.Parameters["@GhiChu"].Value = string.IsNullOrWhiteSpace(requested.Ghichu)
                            ? (object)DBNull.Value
                            : requested.Ghichu.Trim();
                        insertTonCuonLe.ExecuteNonQuery();
                    }
                }

                double chieuDaiConLai = model.SoMet - tongNhapThucTe;
                if (chieuDaiConLai < 0) chieuDaiConLai = 0;

                using (var updateTp = new SQLiteCommand(sqlUpdateThanhPham, conn, tran))
                {
                    updateTp.Parameters.AddWithValue("@ChieuDaiConLai", chieuDaiConLai);
                    updateTp.Parameters.AddWithValue("@id", model.TTThanhPham_ID);
                    if (updateTp.ExecuteNonQuery() == 0)
                        throw new InvalidOperationException(
                            $"Không cập nhật được TTThanhPham id={model.TTThanhPham_ID} sau khi nhập kho.");
                }

                tran.Commit();
                model.Id = headerId;
                return headerId;
            }
            catch
            {
                tran.Rollback();
                throw;
            }
        }

        // ════════════════════════════════════════════════════════════════════════
        // CHỨC NĂNG 2 – CẬP NHẬT MỘT DÒNG ĐÃ CÓ (UPDATE theo id_NhapKho)
        // ════════════════════════════════════════════════════════════════════════
        public static void CapNhatNhapKho(
            long idNhapKho,
            long ttThanhPhamIdCu,
            double soMetCu,
            DG_TonKhoBTP_v02.Models.NhapKho_Model model,
            List<DG_TonKhoBTP_v02.Models.ThongTinCuonDay> dsCuon,
            bool capNhatTTCuonDay)
        {
            if (idNhapKho <= 0)
                throw new ArgumentException("idNhapKho không hợp lệ.", nameof(idNhapKho));
            if (model == null)
                throw new ArgumentNullException(nameof(model));
            if (dsCuon == null || dsCuon.Count == 0)
                throw new InvalidOperationException("Không có dữ liệu cuộn/lô để cập nhật.");

            if (capNhatTTCuonDay)
            {
                if (dsCuon.Any(x => x == null
                    || !x.TTCuonDay_ID.HasValue || x.TTCuonDay_ID.Value <= 0))
                {
                    throw new InvalidOperationException(
                        "Có dòng cuộn/lô không xác định được TTCuonDay_ID.");
                }

                long duplicateId = dsCuon
                    .GroupBy(x => x.TTCuonDay_ID.Value)
                    .Where(g => g.Count() > 1)
                    .Select(g => g.Key)
                    .FirstOrDefault();
                if (duplicateId > 0)
                    throw new InvalidOperationException($"TTCuonDay id={duplicateId} bị lặp trong dữ liệu cập nhật.");
            }

            using var conn = DB_Base.OpenConnection();
            using var tran = conn.BeginTransaction();
            try
            {
                // Đọc lại nguồn trong giao dịch. ID nguồn trên form dùng để nhận biết phiếu đã bị thay thế.
                long ttThanhPhamIdThucTe;
                using (var cmd = new SQLiteCommand(@"
                    SELECT TTThanhPham_ID
                    FROM TTNhapKhoTP
                    WHERE id=@id
                    LIMIT 1;", conn, tran))
                {
                    cmd.Parameters.AddWithValue("@id", idNhapKho);
                    object value = cmd.ExecuteScalar();
                    if (value == null || value == DBNull.Value)
                        throw new InvalidOperationException($"Không tìm thấy TTNhapKhoTP id={idNhapKho}.");

                    ttThanhPhamIdThucTe = Convert.ToInt64(value);
                    if (ttThanhPhamIdThucTe <= 0)
                        throw new InvalidOperationException(
                            $"TTNhapKhoTP id={idNhapKho} không có TTThanhPham_ID hợp lệ.");
                }
                if (ttThanhPhamIdCu > 0 && ttThanhPhamIdCu != ttThanhPhamIdThucTe)
                    throw new InvalidOperationException("Phiếu nhập đã thay đổi. Hãy tải lại danh sách và chọn lại phiếu.");

                // Phiếu kiểm kê hoặc phiếu thường nhập trước phiếu kiểm kê mới nhất của nhóm: khóa mọi sửa (kể cả ghi chú).
                string? lyDoKhoa = LyDoKhoaKiemKe(conn, tran, idNhapKho);
                if (lyDoKhoa != null)
                    throw new InvalidOperationException(lyDoKhoa);
                // Đổi chiều dài 1 cuộn không được đưa phiếu vào nhóm đã kiểm kê "trước" phiếu kiểm kê của nhóm đó.
                if (capNhatTTCuonDay)
                    ChanNeuDoiQuyCachVaoNhomDaKiemKe(conn, tran, idNhapKho, ttThanhPhamIdThucTe, dsCuon);

                bool laTonDau = LaPhieuTonDau(conn, tran, idNhapKho, out bool coQrTonDauDaDung);
                if (capNhatTTCuonDay && laTonDau && dsCuon.Count != 1)
                    throw new InvalidOperationException("Phiếu tồn đầu phải giữ đúng một dòng cuộn/lô.");

                // Header chỉ cho sửa GhiChu.
                using (var cmd = new SQLiteCommand(@"
                    UPDATE TTNhapKhoTP
                    SET GhiChu=@GhiChu
                    WHERE id=@id;", conn, tran))
                {
                    cmd.Parameters.AddWithValue("@id", idNhapKho);
                    cmd.Parameters.AddWithValue("@GhiChu", model.GhiChu ?? string.Empty);
                    if (cmd.ExecuteNonQuery() != 1)
                        throw new InvalidOperationException($"Không cập nhật được TTNhapKhoTP id={idNhapKho}.");
                }

                if (capNhatTTCuonDay)
                {
                    double tongCu;
                    using (var cmd = new SQLiteCommand(@"
                        SELECT COALESCE(SUM(IFNULL(SoCuon,0) * IFNULL(ChieuDai_1cuon,0)),0)
                        FROM TTCuonDay
                        WHERE ThongTinNhapKho_ID=@id;", conn, tran))
                    {
                        cmd.Parameters.AddWithValue("@id", idNhapKho);
                        tongCu = Convert.ToDouble(cmd.ExecuteScalar());
                    }

                    Dictionary<long, TTCuonDayEditState> hienTai =
                        LayTrangThaiTTCuonDayDeSua(conn, tran, idNhapKho);
                    if (hienTai.Count == 0)
                        throw new InvalidOperationException(
                            $"TTNhapKhoTP id={idNhapKho} không có TTCuonDay để cập nhật.");

                    var submitted = dsCuon.ToDictionary(x => x.TTCuonDay_ID.Value, x => x);
                    bool coBangTonCuonLe = TableExists(conn, tran, "TonCuonLe");

                    // Kiểm tra từng dòng trước khi ghi DB.
                    foreach (var pair in submitted)
                    {
                        long ttCuonDayId = pair.Key;
                        DG_TonKhoBTP_v02.Models.ThongTinCuonDay item = pair.Value;

                        if (!hienTai.TryGetValue(ttCuonDayId, out TTCuonDayEditState old))
                            throw new InvalidOperationException(
                                $"TTCuonDay id={ttCuonDayId} không thuộc TTNhapKhoTP id={idNhapKho}.");

                        if (laTonDau ? old.SourceId.HasValue || item.TTCuonDay_CD_ID.HasValue
                            : !old.SourceId.HasValue || old.SourceId <= 0 || old.SourceId != item.TTCuonDay_CD_ID)
                            throw new InvalidOperationException(
                                $"TTCuonDay id={ttCuonDayId}: TTCuonDay_CD_ID nguồn không được thay đổi khi sửa phiếu.");

                        KiemTraKieuCuonHopLe(
                            ttCuonDayId,
                            old.SoCuon,
                            old.ChieuDai1Cuon,
                            old.SoDau,
                            old.SoCuoi);

                        KiemTraKieuCuonHopLe(
                            ttCuonDayId,
                            item.SoCuon,
                            item.TongChieuDai,
                            item.SoDau,
                            item.soCuoi);

                        bool oldLaCuonChan = LaCuonChan(old.SoDau, old.SoCuoi);
                        bool newLaCuonChan = LaCuonChan(item.SoDau, item.soCuoi);
                        if (oldLaCuonChan != newLaCuonChan)
                        {
                            throw new InvalidOperationException(
                                $"TTCuonDay id={ttCuonDayId}: Edit nhập kho không được đổi loại cuộn chẵn ↔ cuộn lẻ. " +
                                "Việc cuộn chẵn chuyển thành cuộn lẻ chỉ được thực hiện tại B3 khi cắt lần đầu.");
                        }

                        if (laTonDau && (item.TTLo_ID != old.TTLoId || item.SoDau < 0 || item.soCuoi < 0))
                            throw new InvalidOperationException("Giữ kích thước lô và dùng mốc không âm khi sửa phiếu tồn đầu.");

                        if (old.CoLichSuDownstream || coQrTonDauDaDung)
                        {
                            bool protectedChanged =
                                old.SoCuon != item.SoCuon
                                || old.ChieuDai1Cuon != item.TongChieuDai
                                || old.SoDau != item.SoDau
                                || old.SoCuoi != item.soCuoi
                                || old.TTLoId != item.TTLo_ID;

                            if (protectedChanged)
                            {
                                throw new InvalidOperationException(
                                    $"TTCuonDay id={ttCuonDayId} đã được nghiệp vụ phía sau sử dụng; chỉ được sửa GhiChu.");
                            }
                        }
                        else if (LaCuonLe(old.SoDau, old.SoCuoi) && !coBangTonCuonLe)
                        {
                            throw new InvalidOperationException(
                                $"TTCuonDay id={ttCuonDayId} là cuộn lẻ nhưng database chưa có bảng TonCuonLe. " +
                                "Vui lòng cập nhật schema trước khi sửa dữ liệu nhập kho.");
                        }
                    }

                    // Dòng bị loại khỏi Frm_DLCuon chỉ được xoá khi chưa có downstream.
                    foreach (TTCuonDayEditState old in hienTai.Values)
                    {
                        if (submitted.ContainsKey(old.Id)) continue;
                        if (old.CoLichSuDownstream)
                        {
                            throw new InvalidOperationException(
                                $"Không thể xoá TTCuonDay id={old.Id} vì dữ liệu đã được nghiệp vụ phía sau sử dụng.");
                        }
                    }

                    // Giữ rule nguồn hiện tại: tổng số cuộn theo TTCuonDay_CD không được vượt nguồn.
                    const string sqlSource = @"
                        SELECT
                            IFNULL(cd.SoCuon, 0) AS SoCuonNguon,
                            COALESCE((
                                SELECT SUM(IFNULL(td.SoCuon,0))
                                FROM TTCuonDay td
                                WHERE td.TTCuonDay_CD_ID = cd.id
                                  AND td.ThongTinNhapKho_ID <> @HeaderId
                            ),0) AS DaNhapKhac
                        FROM TTCuonDay_CD cd
                        WHERE cd.id=@SourceId
                        LIMIT 1;";

                    using var getSource = new SQLiteCommand(sqlSource, conn, tran);
                    getSource.Parameters.Add("@HeaderId", DbType.Int64);
                    getSource.Parameters.Add("@SourceId", DbType.Int64);
                    getSource.Parameters["@HeaderId"].Value = idNhapKho;

                    foreach (var group in dsCuon.Where(x => x.TTCuonDay_CD_ID.HasValue).GroupBy(x => x.TTCuonDay_CD_ID.Value))
                    {
                        long sourceId = group.Key;
                        int tongSoCuonYeuCau = group.Sum(x => x.SoCuon);
                        if (tongSoCuonYeuCau <= 0)
                            throw new InvalidOperationException(
                                $"TTCuonDay_CD id={sourceId}: số cuộn cập nhật phải lớn hơn 0.");

                        getSource.Parameters["@SourceId"].Value = sourceId;
                        using var reader = getSource.ExecuteReader();
                        if (!reader.Read())
                            throw new InvalidOperationException($"Không tìm thấy TTCuonDay_CD id={sourceId}.");

                        int soCuonNguon = reader["SoCuonNguon"] == DBNull.Value
                            ? 0
                            : Convert.ToInt32(reader["SoCuonNguon"]);
                        int daNhapKhac = reader["DaNhapKhac"] == DBNull.Value
                            ? 0
                            : Convert.ToInt32(reader["DaNhapKhac"]);
                        int conKhaDung = soCuonNguon - daNhapKhac;
                        if (conKhaDung < 0) conKhaDung = 0;

                        if (tongSoCuonYeuCau > conKhaDung)
                        {
                            throw new InvalidOperationException(
                                $"TTCuonDay_CD id={sourceId}: tổng số cuộn cập nhật ({tongSoCuonYeuCau}) " +
                                $"vượt quá số còn khả dụng ({conKhaDung}).");
                        }
                    }

                    // Xoá TonCuonLe mirror trước khi xoá TTCuonDay để không phụ thuộc
                    // vào việc database thực tế có bật/khai báo FK CASCADE hay không.
                    if (coBangTonCuonLe)
                    {
                        using var delTonCuonLe = new SQLiteCommand(@"
                            DELETE FROM TonCuonLe
                            WHERE TTCuonDay_ID=@TTCuonDay_ID;", conn, tran);
                        delTonCuonLe.Parameters.Add("@TTCuonDay_ID", DbType.Int64);

                        foreach (TTCuonDayEditState old in hienTai.Values)
                        {
                            if (submitted.ContainsKey(old.Id)) continue;
                            delTonCuonLe.Parameters["@TTCuonDay_ID"].Value = old.Id;
                            delTonCuonLe.ExecuteNonQuery();
                        }
                    }

                    using (var del = new SQLiteCommand(@"
                        DELETE FROM TTCuonDay
                        WHERE id=@Id AND ThongTinNhapKho_ID=@HeaderId;", conn, tran))
                    {
                        del.Parameters.Add("@Id", DbType.Int64);
                        del.Parameters.Add("@HeaderId", DbType.Int64);
                        del.Parameters["@HeaderId"].Value = idNhapKho;

                        foreach (TTCuonDayEditState old in hienTai.Values)
                        {
                            if (submitted.ContainsKey(old.Id)) continue;
                            del.Parameters["@Id"].Value = old.Id;
                            if (del.ExecuteNonQuery() != 1)
                                throw new InvalidOperationException($"Không xoá được TTCuonDay id={old.Id}.");
                        }
                    }

                    const string sqlUpdateDetail = @"
                        UPDATE TTCuonDay
                        SET SoCuon=@SoCuon,
                            ChieuDai_1cuon=@ChieuDai,
                            SoDau=@SoDau,
                            SoCuoi=@SoCuoi,
                            GhiChu=@GhiChu,
                            TTLo_ID=@TTLo_ID
                        WHERE id=@Id AND ThongTinNhapKho_ID=@HeaderId;";

                    const string sqlUpdateLockedNote = @"
                        UPDATE TTCuonDay
                        SET GhiChu=@GhiChu
                        WHERE id=@Id AND ThongTinNhapKho_ID=@HeaderId;";

                    using var updateDetail = new SQLiteCommand(sqlUpdateDetail, conn, tran);
                    updateDetail.Parameters.Add("@SoCuon", DbType.Int32);
                    updateDetail.Parameters.Add("@ChieuDai", DbType.Int32);
                    updateDetail.Parameters.Add("@SoDau", DbType.Int32);
                    updateDetail.Parameters.Add("@SoCuoi", DbType.Int32);
                    updateDetail.Parameters.Add("@GhiChu", DbType.String);
                    updateDetail.Parameters.Add("@TTLo_ID", DbType.Int32);
                    updateDetail.Parameters.Add("@Id", DbType.Int64);
                    updateDetail.Parameters.Add("@HeaderId", DbType.Int64);
                    updateDetail.Parameters["@HeaderId"].Value = idNhapKho;

                    using var updateLockedNote = new SQLiteCommand(sqlUpdateLockedNote, conn, tran);
                    updateLockedNote.Parameters.Add("@GhiChu", DbType.String);
                    updateLockedNote.Parameters.Add("@Id", DbType.Int64);
                    updateLockedNote.Parameters.Add("@HeaderId", DbType.Int64);
                    updateLockedNote.Parameters["@HeaderId"].Value = idNhapKho;

                    SQLiteCommand updateTonCuonLe = null;
                    if (coBangTonCuonLe)
                    {
                        updateTonCuonLe = new SQLiteCommand(@"
                            UPDATE TonCuonLe
                            SET SoDau=@SoDau,
                                SoCuoi=@SoCuoi,
                                TrangThai='ACTIVE',
                                GhiChu=@GhiChu
                            WHERE TTCuonDay_ID=@TTCuonDay_ID;", conn, tran);
                        updateTonCuonLe.Parameters.Add("@SoDau", DbType.Int32);
                        updateTonCuonLe.Parameters.Add("@SoCuoi", DbType.Int32);
                        updateTonCuonLe.Parameters.Add("@GhiChu", DbType.String);
                        updateTonCuonLe.Parameters.Add("@TTCuonDay_ID", DbType.Int64);
                    }

                    try
                    {
                        foreach (DG_TonKhoBTP_v02.Models.ThongTinCuonDay item in dsCuon)
                        {
                            long id = item.TTCuonDay_ID.Value;
                            TTCuonDayEditState old = hienTai[id];

                            if (old.CoLichSuDownstream || coQrTonDauDaDung)
                            {
                                updateLockedNote.Parameters["@GhiChu"].Value = item.Ghichu ?? string.Empty;
                                updateLockedNote.Parameters["@Id"].Value = id;
                                if (updateLockedNote.ExecuteNonQuery() != 1)
                                    throw new InvalidOperationException(
                                        $"Không cập nhật được GhiChu của TTCuonDay id={id}.");
                                continue;
                            }

                            updateDetail.Parameters["@SoCuon"].Value = item.SoCuon;
                            updateDetail.Parameters["@ChieuDai"].Value = item.TongChieuDai;
                            updateDetail.Parameters["@SoDau"].Value = item.SoDau.HasValue
                                ? (object)item.SoDau.Value
                                : DBNull.Value;
                            updateDetail.Parameters["@SoCuoi"].Value = item.soCuoi.HasValue
                                ? (object)item.soCuoi.Value
                                : DBNull.Value;
                            updateDetail.Parameters["@GhiChu"].Value = item.Ghichu ?? string.Empty;
                            updateDetail.Parameters["@TTLo_ID"].Value = item.TTLo_ID.HasValue
                                ? (object)item.TTLo_ID.Value
                                : DBNull.Value;
                            updateDetail.Parameters["@Id"].Value = id;

                            if (updateDetail.ExecuteNonQuery() != 1)
                                throw new InvalidOperationException($"Không cập nhật được TTCuonDay id={id}.");

                            // Cuộn lẻ chưa downstream phải cập nhật đồng thời trạng thái mirror.
                            if (LaCuonLe(item.SoDau, item.soCuoi))
                            {
                                if (updateTonCuonLe == null)
                                    throw new InvalidOperationException(
                                        $"TTCuonDay id={id}: không thể đồng bộ cuộn lẻ vì chưa có bảng TonCuonLe.");

                                updateTonCuonLe.Parameters["@SoDau"].Value = item.SoDau.Value;
                                updateTonCuonLe.Parameters["@SoCuoi"].Value = item.soCuoi.Value;
                                updateTonCuonLe.Parameters["@GhiChu"].Value = string.IsNullOrWhiteSpace(item.Ghichu)
                                    ? (object)DBNull.Value
                                    : item.Ghichu.Trim();
                                updateTonCuonLe.Parameters["@TTCuonDay_ID"].Value = id;

                                int affected = updateTonCuonLe.ExecuteNonQuery();
                                if (affected != 1)
                                {
                                    throw new InvalidOperationException(
                                        $"TTCuonDay id={id}: phải có đúng 1 TonCuonLe để đồng bộ nhưng tìm thấy {affected}. " +
                                        "Vui lòng kiểm tra/backfill dữ liệu tồn cuộn lẻ trước khi sửa phiếu.");
                                }
                            }
                        }
                    }
                    finally
                    {
                        updateTonCuonLe?.Dispose();
                    }

                    // Hoàn/trừ chênh lệch chiều dài thực tế về TTThanhPham.ChieuDaiSau.
                    double tongMoi = dsCuon.Sum(x => (double)x.SoCuon * x.TongChieuDai);
                    double delta = tongCu - tongMoi;
                    using (var updateTp = new SQLiteCommand(@"
                        UPDATE TTThanhPham
                        SET ChieuDaiSau = CASE WHEN @TonDau=1 THEN 0 ELSE MAX(0, IFNULL(ChieuDaiSau,0) + @Delta) END
                        WHERE id=@id;", conn, tran))
                    {
                        updateTp.Parameters.AddWithValue("@Delta", delta);
                        updateTp.Parameters.AddWithValue("@TonDau", laTonDau ? 1 : 0);
                        updateTp.Parameters.AddWithValue("@id", ttThanhPhamIdThucTe);
                        if (updateTp.ExecuteNonQuery() != 1)
                            throw new InvalidOperationException(
                                $"Không cập nhật được TTThanhPham id={ttThanhPhamIdThucTe}.");
                    }

                    // Cuộn chẵn không được sửa/xoá đến mức tồn sau thay đổi nhỏ hơn lượng
                    // các kế hoạch ACTIVE đang giữ chỗ.
                    KiemTraTonCuonChanSauThayDoi(conn, tran, ttThanhPhamIdThucTe);
                    if (laTonDau)
                    {
                        var dongCu = hienTai.Values.Single();
                        var dongMoi = dsCuon[0];
                        if (LaCuonChan(dongCu.SoDau, dongCu.SoCuoi)
                            && (dongMoi.SoCuon < dongCu.SoCuon || dongMoi.TongChieuDai != dongCu.ChieuDai1Cuon))
                            KiemTraQuyCachTonDauSauThayDoi(conn, tran, ttThanhPhamIdThucTe, dongCu.ChieuDai1Cuon);
                    }
                }

                tran.Commit();
            }
            catch
            {
                tran.Rollback();
                throw;
            }
        }


        public static DataTable LayTTNhapKhoTPTheoTTThanhPhamId(long ttThanhPhamId)
        {
            const string sql = @"
                SELECT id, SoBB, GhiChu, NguoiLam, NgayNhapKho, TongChieuDai
                FROM TTNhapKhoTP
                WHERE TTThanhPham_ID = @TTThanhPham_ID
                LIMIT 1;";

            DataTable dt = new DataTable();
            using var conn = DB_Base.OpenConnection();
            using var cmd = new SQLiteCommand(sql, conn);
            cmd.Parameters.AddWithValue("@TTThanhPham_ID", ttThanhPhamId);
            using var adapter = new SQLiteDataAdapter(cmd);
            adapter.Fill(dt);
            return dt;
        }

        public static DataTable LayTTNhapKhoTPTheoId(long idNhapKho)
        {
            const string sql = @"
                SELECT
                    nk.id AS id_NhapKho,
                    nk.TTThanhPham_ID,
                    nk.NgayNhapKho AS ngay,
                    nk.SoBB AS soBB,
                    nk.NguoiLam AS nguoiLam,
                    nk.TenSP AS tenSP,
                    nk.TongChieuDai AS soMet,
                    tp.MaBin AS maBin2,
                    nk.GhiChu AS ghiChu
                FROM TTNhapKhoTP nk
                INNER JOIN TTThanhPham tp ON tp.id = nk.TTThanhPham_ID AND tp.Temp = 0
                WHERE nk.id = @id
                LIMIT 1;";

            DataTable dt = new DataTable();
            using var conn = DB_Base.OpenConnection();
            using var cmd = new SQLiteCommand(sql, conn);
            cmd.Parameters.AddWithValue("@id", idNhapKho);
            using var adapter = new SQLiteDataAdapter(cmd);
            adapter.Fill(dt);
            return dt;
        }

        // ════════════════════════════════════════════════════════════════════════
        // GIỮ NGUYÊN – LuuDanhSachNhapKho (batch insert từ grid – dùng nếu cần)
        // ════════════════════════════════════════════════════════════════════════

        public static int LuuDanhSachNhapKho(DataGridView grid, string nguoiLam)
        {
            if (grid == null || grid.Rows.Count == 0)
                return 0;

            const string sqlInsert = @"
            INSERT INTO TTNhapKho
                (Ngay, SoBB, TTThanhPham_ID, TenSP, SoMet,
                 LoaiDon, KhachHang, GhiChu,
                 Loai, ChieuCaoLo, TongChieuDai, SoDau, soCuoi, ThongTinCuon,
                 NguoiLam)
            VALUES
                (@Ngay, @SoBB, @TTThanhPham_ID, @TenSP, @SoMet,
                 @LoaiDon, @KhachHang, @GhiChu,
                 @Loai, @ChieuCaoLo, @TongChieuDai, @SoDau, @soCuoi, @ThongTinCuon,
                 @NguoiLam);";

            int rowsInserted = 0;
            List<long> dsTTThanhPhamId = new List<long>();

            using var conn = DB_Base.OpenConnection();
            using var tran = conn.BeginTransaction();

            try
            {
                using var cmdInsert = new SQLiteCommand(sqlInsert, conn, tran);

                cmdInsert.Parameters.Add("@Ngay", DbType.String);
                cmdInsert.Parameters.Add("@SoBB", DbType.Int32);
                cmdInsert.Parameters.Add("@TTThanhPham_ID", DbType.Int64);
                cmdInsert.Parameters.Add("@TenSP", DbType.String);
                cmdInsert.Parameters.Add("@SoMet", DbType.Double);
                cmdInsert.Parameters.Add("@LoaiDon", DbType.String);
                cmdInsert.Parameters.Add("@KhachHang", DbType.String);
                cmdInsert.Parameters.Add("@GhiChu", DbType.String);
                cmdInsert.Parameters.Add("@Loai", DbType.String);
                cmdInsert.Parameters.Add("@ChieuCaoLo", DbType.Double);
                cmdInsert.Parameters.Add("@TongChieuDai", DbType.Double);
                cmdInsert.Parameters.Add("@SoDau", DbType.Int32);
                cmdInsert.Parameters.Add("@soCuoi", DbType.Int32);
                cmdInsert.Parameters.Add("@ThongTinCuon", DbType.String);
                cmdInsert.Parameters.Add("@NguoiLam", DbType.String);

                foreach (DataGridViewRow row in grid.Rows)
                {
                    if (row.IsNewRow) continue;

                    long? ttThanhPhamId = ParseLong(row, "TTThanhPham_ID");
                    if (!ttThanhPhamId.HasValue)
                        throw new InvalidOperationException("Không tìm thấy TTThanhPham_ID để cập nhật nhập kho.");

                    string loai = ParseStr(row, "loai");
                    bool isLo = loai == "Lô";

                    cmdInsert.Parameters["@Ngay"].Value = ParseStr(row, "ngay") ?? (object)DBNull.Value;
                    cmdInsert.Parameters["@SoBB"].Value = ParseInt(row, "soBB") ?? (object)DBNull.Value;
                    cmdInsert.Parameters["@TTThanhPham_ID"].Value = ttThanhPhamId.Value;
                    cmdInsert.Parameters["@TenSP"].Value = ParseStr(row, "tenSP") ?? (object)DBNull.Value;
                    cmdInsert.Parameters["@SoMet"].Value = ParseDbl(row, "soMet") ?? (object)DBNull.Value;
                    cmdInsert.Parameters["@LoaiDon"].Value = ParseStr(row, "loaiDon") ?? (object)DBNull.Value;
                    cmdInsert.Parameters["@KhachHang"].Value = ParseStr(row, "khachHang") ?? (object)DBNull.Value;
                    cmdInsert.Parameters["@GhiChu"].Value = ParseStr(row, "ghiChu") ?? (object)DBNull.Value;
                    cmdInsert.Parameters["@Loai"].Value = loai ?? (object)DBNull.Value;
                    cmdInsert.Parameters["@ChieuCaoLo"].Value = isLo ? ParseDbl(row, "chieuCaoLo") ?? (object)DBNull.Value : DBNull.Value;
                    cmdInsert.Parameters["@TongChieuDai"].Value = isLo ? ParseDbl(row, "tongChieuDai") ?? (object)DBNull.Value : DBNull.Value;
                    cmdInsert.Parameters["@SoDau"].Value = isLo ? ParseInt(row, "soDau") ?? (object)DBNull.Value : DBNull.Value;
                    cmdInsert.Parameters["@soCuoi"].Value = isLo ? ParseInt(row, "soCuoi") ?? (object)DBNull.Value : DBNull.Value;
                    cmdInsert.Parameters["@ThongTinCuon"].Value = isLo ? DBNull.Value : ParseStr(row, "cuon") ?? (object)DBNull.Value;
                    cmdInsert.Parameters["@NguoiLam"].Value = string.IsNullOrWhiteSpace(nguoiLam) ? (object)DBNull.Value : nguoiLam.Trim();

                    cmdInsert.ExecuteNonQuery();
                    dsTTThanhPhamId.Add(ttThanhPhamId.Value);
                    rowsInserted++;
                }

                List<long> dsIdKhongTrung = dsTTThanhPhamId.Distinct().ToList();

                if (dsIdKhongTrung.Count > 0)
                {
                    List<string> paramNames = new List<string>();
                    for (int i = 0; i < dsIdKhongTrung.Count; i++)
                        paramNames.Add("@id" + i);

                    string sqlUpdateThanhPham = $@"
                        UPDATE TTThanhPham
                        SET KhoiLuongSau = 0,
                            ChieuDaiSau = 0,
                            NhapKho = 1
                        WHERE id IN ({string.Join(",", paramNames)}) AND Temp = 0;";

                    using var cmdUpdateThanhPham = new SQLiteCommand(sqlUpdateThanhPham, conn, tran);
                    for (int i = 0; i < dsIdKhongTrung.Count; i++)
                        cmdUpdateThanhPham.Parameters.AddWithValue("@id" + i, dsIdKhongTrung[i]);

                    int updated = cmdUpdateThanhPham.ExecuteNonQuery();
                    if (updated == 0)
                        throw new InvalidOperationException("Không cập nhật được dữ liệu TTThanhPham sau khi nhập kho.");
                }

                tran.Commit();
                return rowsInserted;
            }
            catch
            {
                tran.Rollback();
                throw;
            }
        }

        // ════════════════════════════════════════════════════════════════════════
        // CHỨC NĂNG 3 – TÌM KIẾM
        // ════════════════════════════════════════════════════════════════════════

        /// <summary>
        /// Tìm các lần nhập kho theo đúng MaBin. Mỗi dòng trả về tương ứng 1 TTNhapKhoTP.
        /// Dùng cho UC_NhapKhoTP ở chế độ tìm/sửa dữ liệu đã nhập kho.
        /// </summary>
        public static DataTable TimKiemNhapKhoTheoMaBin(string maBin)
        {
            maBin = maBin?.Trim() ?? string.Empty;
            if (string.IsNullOrWhiteSpace(maBin))
                return TaoBangKetQuaNhapKhoRong();

            const string whereSql = @"
                TRIM(IFNULL(tp.MaBin, '')) = @MaBin COLLATE NOCASE";

            var parameters = new Dictionary<string, object>
            {
                ["@MaBin"] = maBin
            };

            return TimKiemNhapKhoHeader(whereSql, parameters);
        }

        /// <summary>
        /// Tìm các lần nhập kho theo ngày. Mỗi dòng trả về tương ứng 1 TTNhapKhoTP.
        /// </summary>
        public static DataTable TimKiemNhapKhoTheoNgay(DateTime ngay)
        {
            const string whereSql = @"
                   TRIM(IFNULL(nk.NgayNhapKho, '')) = @NgayISO
                OR TRIM(IFNULL(nk.NgayNhapKho, '')) = @NgayDMY
                OR TRIM(IFNULL(nk.NgayNhapKho, '')) = @NgayDMYShort
                OR TRIM(IFNULL(nk.NgayNhapKho, '')) = @NgayDash
                OR TRIM(IFNULL(nk.NgayNhapKho, '')) = @NgayDashShort";

            var parameters = new Dictionary<string, object>
            {
                ["@NgayISO"] = ngay.Date.ToString("yyyy-MM-dd"),
                ["@NgayDMY"] = ngay.Date.ToString("dd/MM/yyyy"),
                ["@NgayDMYShort"] = ngay.Date.ToString("d/M/yyyy"),
                ["@NgayDash"] = ngay.Date.ToString("dd-MM-yyyy"),
                ["@NgayDashShort"] = ngay.Date.ToString("d-M-yyyy")
            };

            return TimKiemNhapKhoHeader(whereSql, parameters);
        }

        private static DataTable TimKiemNhapKhoHeader(
            string whereSql,
            IDictionary<string, object> parameters)
        {
            string sql = $@"
                SELECT
                    nk.id AS id_NhapKho,
                    nk.TTThanhPham_ID,
                    CASE
                        WHEN nk.NgayNhapKho LIKE '____-__-__%'
                        THEN strftime('%d/%m/%Y', substr(nk.NgayNhapKho, 1, 10))
                        ELSE nk.NgayNhapKho
                    END AS ngay,
                    nk.SoBB AS soBB,
                    nk.NguoiLam AS nguoiLam,
                    nk.TenSP AS tenSP,
                    IFNULL(tp.MaBin, '') AS maBin2,
                    nk.TongChieuDai AS soMet,
                    nk.GhiChu AS ghiChu
                FROM TTNhapKhoTP nk
                LEFT JOIN TTThanhPham tp ON tp.id = nk.TTThanhPham_ID
                WHERE {whereSql}
                ORDER BY
                    CASE
                        WHEN nk.NgayNhapKho LIKE '____-__-__%'
                            THEN substr(nk.NgayNhapKho, 1, 10)
                        WHEN length(nk.NgayNhapKho) = 10 AND substr(nk.NgayNhapKho, 3, 1) = '/'
                            THEN substr(nk.NgayNhapKho, 7, 4) || '-' || substr(nk.NgayNhapKho, 4, 2) || '-' || substr(nk.NgayNhapKho, 1, 2)
                        WHEN length(nk.NgayNhapKho) = 10 AND substr(nk.NgayNhapKho, 3, 1) = '-'
                            THEN substr(nk.NgayNhapKho, 7, 4) || '-' || substr(nk.NgayNhapKho, 4, 2) || '-' || substr(nk.NgayNhapKho, 1, 2)
                        ELSE ''
                    END DESC,
                    nk.id DESC
                LIMIT 500;";

            var dt = new DataTable();
            using var conn = DB_Base.OpenConnection();
            using var cmd = new SQLiteCommand(sql, conn);
            if (parameters != null)
            {
                foreach (var pair in parameters)
                    cmd.Parameters.AddWithValue(pair.Key, pair.Value ?? DBNull.Value);
            }

            using var adapter = new SQLiteDataAdapter(cmd);
            adapter.Fill(dt);
            return dt;
        }

        private static DataTable TaoBangKetQuaNhapKhoRong()
        {
            var dt = new DataTable();
            dt.Columns.Add("id_NhapKho", typeof(long));
            dt.Columns.Add("TTThanhPham_ID", typeof(long));
            dt.Columns.Add("ngay", typeof(string));
            dt.Columns.Add("soBB", typeof(int));
            dt.Columns.Add("nguoiLam", typeof(string));
            dt.Columns.Add("tenSP", typeof(string));
            dt.Columns.Add("maBin2", typeof(string));
            dt.Columns.Add("soMet", typeof(double));
            dt.Columns.Add("ghiChu", typeof(string));
            return dt;
        }

        public static DataTable TimKiemNhapKho(string keyword)
        {
            keyword = keyword?.Trim() ?? string.Empty;

            string keywordDateDMY = keyword;
            string keywordDateISO = keyword;
            int? keywordSoBB = int.TryParse(keyword, out int soBB) ? soBB : (int?)null;

            string[] dateFormats =
            {
                "dd/MM/yyyy", "d/M/yyyy", "yyyy-MM-dd", "dd-MM-yyyy", "d-M-yyyy"
            };

            if (DateTime.TryParseExact(
                    keyword,
                    dateFormats,
                    System.Globalization.CultureInfo.InvariantCulture,
                    System.Globalization.DateTimeStyles.None,
                    out DateTime parsedDate))
            {
                keywordDateDMY = parsedDate.ToString("dd/MM/yyyy");
                keywordDateISO = parsedDate.ToString("yyyy-MM-dd");
            }

            const string sql = @"
                WITH found AS
                (
                    SELECT
                        nk.id AS id_NhapKho,
                        nk.TTThanhPham_ID,
                        CASE
                            WHEN nk.NgayNhapKho LIKE '____-__-__'
                            THEN strftime('%d/%m/%Y', nk.NgayNhapKho)
                            ELSE nk.NgayNhapKho
                        END AS ngay,
                        nk.SoBB AS soBB,
                        nk.NguoiLam AS nguoiLam,
                        nk.TenSP AS tenSP,
                        IFNULL(tp.MaBin, '') AS maBin2,
                        nk.TongChieuDai AS soMet,
                        nk.GhiChu AS ghiChu,
                        bs.TenChiTiet AS tenChiTiet,
                        bs.TieuChuan AS tieuChuan,
                        CAST(IFNULL(bs.T, 0) AS REAL) AS heSoT
                    FROM TTNhapKhoTP nk
                    LEFT JOIN TTThanhPham tp ON tp.id = nk.TTThanhPham_ID AND tp.Temp = 0
                    LEFT JOIN TTBoSung bs ON bs.DanhSachMaSP_ID = tp.DanhSachSP_ID
                    WHERE
                           TRIM(IFNULL(nk.TenSP, '')) = @keyword COLLATE NOCASE
                        OR TRIM(IFNULL(nk.NgayNhapKho, '')) = @keyword COLLATE NOCASE
                        OR TRIM(IFNULL(nk.NgayNhapKho, '')) = @keywordDateDMY COLLATE NOCASE
                        OR TRIM(IFNULL(nk.NgayNhapKho, '')) = @keywordDateISO COLLATE NOCASE
                        OR (@keywordSoBB IS NOT NULL AND nk.SoBB = @keywordSoBB)
                        OR TRIM(IFNULL(tp.MaBin, '')) = @keyword COLLATE NOCASE
                    ORDER BY nk.id DESC
                    LIMIT 200
                )
                SELECT
                    f.*,
                    cd.LoaiDon AS loaiDon,
                    cd.KhachHang AS khachHang,
                    CASE WHEN cd.TTLo_ID IS NULL THEN 'Cuộn' ELSE 'Lô' END AS loai,
                    lo.KichThuoc AS chieuCaoLo,
                    cd.TenDuAn AS tenDuAn,
                    lo.KhoiLuong AS klLoKhoiLuong,
                    lo.KhoiLuongCaNanPhu AS klLoKhoiLuongCaNanPhu,
                    cd.TTCuonDay_CD_ID AS ct_TTCuonDay_CD_ID,
                    cd.SoCuon AS ct_SoCuon,
                    cd.ChieuDai_1cuon AS ct_TongChieuDai,
                    cd.SoDau AS ct_SoDau,
                    cd.SoCuoi AS ct_soCuoi,
                    cd.GhiChu AS ct_GhiChu,
                    cd.TTLo_ID AS ct_TTLo_ID,
                    lo.KichThuoc AS ct_KichThuocLo
                FROM found f
                LEFT JOIN TTCuonDay cd ON cd.ThongTinNhapKho_ID = f.id_NhapKho
                LEFT JOIN TTLo lo ON lo.id = cd.TTLo_ID
                ORDER BY f.id_NhapKho DESC, cd.id;";

            DataTable dt = new DataTable();
            using var conn = DB_Base.OpenConnection();
            using var cmd = new SQLiteCommand(sql, conn);
            cmd.Parameters.AddWithValue("@keyword", keyword);
            cmd.Parameters.AddWithValue("@keywordDateDMY", keywordDateDMY);
            cmd.Parameters.AddWithValue("@keywordDateISO", keywordDateISO);
            cmd.Parameters.AddWithValue("@keywordSoBB", keywordSoBB.HasValue ? (object)keywordSoBB.Value : DBNull.Value);
            using var adapter = new SQLiteDataAdapter(cmd);
            adapter.Fill(dt);
            return dt;
        }

        /// <summary>
        /// Tìm chính xác một mã bin trong TTThanhPham để lấy TTThanhPham_ID khi import Excel.
        /// Không dùng LIKE để tránh lấy nhầm mã bin gần giống.
        /// </summary>
        public static DataTable LayTTThanhPhamTheoMaBin(string maBin)
        {
            const string sql = @"
                SELECT  tp.id          AS TTThanhPham_ID,
                        tp.MaBin,
                        sp.Ten,
                        tp.ChieuDaiSau,
                        tp.GhiChu,
                        tp.NhapKho
                FROM    TTThanhPham   tp
                LEFT JOIN DanhSachMaSP sp ON sp.id = tp.DanhSachSP_ID
                WHERE   tp.Temp = 0
                  AND   TRIM(tp.MaBin) = TRIM(@MaBin)
                LIMIT   2;";

            DataTable dt = new DataTable();

            using var conn = DB_Base.OpenConnection();
            using var cmd = new SQLiteCommand(sql, conn);
            cmd.Parameters.AddWithValue("@MaBin", maBin ?? string.Empty);

            using var adapter = new SQLiteDataAdapter(cmd);
            adapter.Fill(dt);

            return dt;
        }

        /// <summary>
        /// Lấy lại danh sách nhập kho theo id vừa import, trả về đúng shape dữ liệu mà LoadNhapKhoVaoGrid đang dùng.
        /// </summary>
        public static DataTable LayNhapKhoTheoIds(IEnumerable<long> ids)
        {
            List<long> idList = ids == null
                ? new List<long>()
                : ids.Where(x => x > 0).Distinct().ToList();

            DataTable dt = new DataTable();
            if (idList.Count == 0) return dt;

            List<string> paramNames = new List<string>();
            for (int i = 0; i < idList.Count; i++) paramNames.Add("@id" + i);

            string sql = $@"
                SELECT
                    nk.id AS id_NhapKho,
                    nk.TTThanhPham_ID,
                    CASE
                        WHEN nk.NgayNhapKho LIKE '____-__-__'
                        THEN strftime('%d/%m/%Y', nk.NgayNhapKho)
                        ELSE nk.NgayNhapKho
                    END AS ngay,
                    nk.SoBB AS soBB,
                    nk.NguoiLam AS nguoiLam,
                    nk.TenSP AS tenSP,
                    IFNULL(tp.MaBin, '') AS maBin2,
                    nk.TongChieuDai AS soMet,
                    nk.GhiChu AS ghiChu,
                    cd.LoaiDon AS loaiDon,
                    cd.KhachHang AS khachHang,
                    CASE WHEN cd.TTLo_ID IS NULL THEN 'Cuộn' ELSE 'Lô' END AS loai,
                    lo.KichThuoc AS chieuCaoLo,
                    cd.TenDuAn AS tenDuAn,
                    bs.TenChiTiet AS tenChiTiet,
                    bs.TieuChuan AS tieuChuan,
                    CAST(IFNULL(bs.T, 0) AS REAL) AS heSoT,
                    lo.KhoiLuong AS klLoKhoiLuong,
                    lo.KhoiLuongCaNanPhu AS klLoKhoiLuongCaNanPhu,
                    cd.TTCuonDay_CD_ID AS ct_TTCuonDay_CD_ID,
                    cd.SoCuon AS ct_SoCuon,
                    cd.ChieuDai_1cuon AS ct_TongChieuDai,
                    cd.SoDau AS ct_SoDau,
                    cd.SoCuoi AS ct_soCuoi,
                    cd.GhiChu AS ct_GhiChu,
                    cd.TTLo_ID AS ct_TTLo_ID,
                    lo.KichThuoc AS ct_KichThuocLo
                FROM TTNhapKhoTP nk
                LEFT JOIN TTThanhPham tp ON tp.id = nk.TTThanhPham_ID AND tp.Temp = 0
                LEFT JOIN TTBoSung bs ON bs.DanhSachMaSP_ID = tp.DanhSachSP_ID
                LEFT JOIN TTCuonDay cd ON cd.ThongTinNhapKho_ID = nk.id
                LEFT JOIN TTLo lo ON lo.id = cd.TTLo_ID
                WHERE nk.id IN ({string.Join(",", paramNames)})
                ORDER BY nk.id DESC, cd.id;";

            using var conn = DB_Base.OpenConnection();
            using var cmd = new SQLiteCommand(sql, conn);
            for (int i = 0; i < idList.Count; i++) cmd.Parameters.AddWithValue("@id" + i, idList[i]);
            using var adapter = new SQLiteDataAdapter(cmd);
            adapter.Fill(dt);
            return dt;
        }

        /// <summary>
        /// Xoá trọn một lần nhập kho (1 TTNhapKhoTP + toàn bộ TTCuonDay trực thuộc).
        ///
        /// Rule nghiệp vụ:
        /// - Chỉ được xoá khi KHÔNG có bất kỳ TTCuonDay nào của lần nhập đã phát sinh
        ///   LichSuCatDay hoặc TTXuatKho.
        /// - Nếu chỉ một TTCuonDay có downstream thì chặn xoá toàn bộ TTNhapKhoTP.
        /// - Xóa nguồn tồn đầu chưa dùng hoặc hoàn trả chiều dài về nguồn sản xuất.
        /// - Đọc dữ liệu để xóa trong cùng giao dịch.
        /// </summary>
        public static void XoaMotDong(long idNhapKho)
            => XoaMotDong(idNhapKho, 0);

        public static void XoaMotDong(long idNhapKho, long ttThanhPhamIdCu)
        {
            if (idNhapKho <= 0)
                throw new ArgumentException("idNhapKho không hợp lệ.", nameof(idNhapKho));

            using var conn = DB_Base.OpenConnection();
            using var tran = conn.BeginTransaction();

            try
            {
                long ttThanhPhamId;

                using (var cmd = new SQLiteCommand(@"
                    SELECT TTThanhPham_ID
                    FROM TTNhapKhoTP
                    WHERE id = @id
                    LIMIT 1;", conn, tran))
                {
                    cmd.Parameters.AddWithValue("@id", idNhapKho);
                    object value = cmd.ExecuteScalar();

                    if (value == null || value == DBNull.Value)
                        throw new InvalidOperationException($"Không tìm thấy TTNhapKhoTP id={idNhapKho}.");

                    ttThanhPhamId = Convert.ToInt64(value);
                    if (ttThanhPhamId <= 0)
                        throw new InvalidOperationException(
                            $"TTNhapKhoTP id={idNhapKho} không có TTThanhPham_ID hợp lệ.");
                }
                if (ttThanhPhamIdCu > 0 && ttThanhPhamIdCu != ttThanhPhamId)
                    throw new InvalidOperationException("Phiếu nhập đã thay đổi. Hãy tải lại danh sách và chọn lại phiếu.");

                // Phiếu kiểm kê hoặc phiếu thường nhập trước phiếu kiểm kê mới nhất của nhóm: không được xóa.
                string? lyDoKhoa = LyDoKhoaKiemKe(conn, tran, idNhapKho);
                if (lyDoKhoa != null)
                    throw new InvalidOperationException(lyDoKhoa);

                bool laTonDau = LaPhieuTonDau(conn, tran, idNhapKho, out bool coQrTonDauDaDung);
                Dictionary<long, TTCuonDayEditState> dsTTCuonDay =
                    LayTrangThaiTTCuonDayDeSua(conn, tran, idNhapKho);

                if (coQrTonDauDaDung || dsTTCuonDay.Values.Any(x => x.CoLichSuDownstream))
                {
                    throw new InvalidOperationException(
                        "Không thể xoá lần nhập kho vì có cuộn/lô đã được nghiệp vụ phía sau sử dụng.");
                }

                double tongChieuDaiHoanTra = dsTTCuonDay.Values.Sum(
                    x => (double)x.SoCuon * x.ChieuDai1Cuon);

                // Chủ động xoá TonCuonLe chưa sử dụng để không phụ thuộc FK CASCADE
                // trong database thực tế của người dùng.
                if (TableExists(conn, tran, "TonCuonLe"))
                {
                    using var cmd = new SQLiteCommand(@"
                        DELETE FROM TonCuonLe
                        WHERE TTCuonDay_ID IN (
                            SELECT id
                            FROM TTCuonDay
                            WHERE ThongTinNhapKho_ID=@id
                        );", conn, tran);
                    cmd.Parameters.AddWithValue("@id", idNhapKho);
                    cmd.ExecuteNonQuery();
                }

                using (var cmd = new SQLiteCommand(@"
                    DELETE FROM TTCuonDay
                    WHERE ThongTinNhapKho_ID = @id;", conn, tran))
                {
                    cmd.Parameters.AddWithValue("@id", idNhapKho);
                    cmd.ExecuteNonQuery();
                }

                using (var cmd = new SQLiteCommand(@"
                    DELETE FROM TTNhapKhoTP
                    WHERE id = @id;", conn, tran))
                {
                    cmd.Parameters.AddWithValue("@id", idNhapKho);
                    if (cmd.ExecuteNonQuery() != 1)
                        throw new InvalidOperationException($"Không xoá được TTNhapKhoTP id={idNhapKho}.");
                }

                if (laTonDau)
                {
                    KiemTraTonCuonChanSauThayDoi(conn, tran, ttThanhPhamId);
                    var dong = dsTTCuonDay.Values.Single();
                    if (LaCuonChan(dong.SoDau, dong.SoCuoi))
                        KiemTraQuyCachTonDauSauThayDoi(conn, tran, ttThanhPhamId, dong.ChieuDai1Cuon);
                    XoaNguonTonDauChuaDung(conn, tran, ttThanhPhamId);
                    tran.Commit();
                    return;
                }

                using (var cmd = new SQLiteCommand(@"
                    UPDATE TTThanhPham
                    SET ChieuDaiSau = IFNULL(ChieuDaiSau, 0) + @TongHoanTra,
                        NhapKho = CASE
                            WHEN EXISTS (
                                SELECT 1
                                FROM TTNhapKhoTP nk
                                WHERE nk.TTThanhPham_ID = @TTThanhPham_ID
                                LIMIT 1
                            ) THEN 1
                            ELSE 0
                        END
                    WHERE id = @TTThanhPham_ID AND Temp = 0;", conn, tran))
                {
                    cmd.Parameters.AddWithValue("@TongHoanTra", tongChieuDaiHoanTra);
                    cmd.Parameters.AddWithValue("@TTThanhPham_ID", ttThanhPhamId);

                    if (cmd.ExecuteNonQuery() != 1)
                        throw new InvalidOperationException(
                            $"Không cập nhật được TTThanhPham id={ttThanhPhamId} sau khi xoá nhập kho.");
                }

                // Xoá B1 chỉ được hoàn tất nếu phần tồn cuộn chẵn còn lại vẫn đủ cho
                // toàn bộ kế hoạch ACTIVE đã giữ chỗ.
                KiemTraTonCuonChanSauThayDoi(conn, tran, ttThanhPhamId);

                tran.Commit();
            }
            catch
            {
                tran.Rollback();
                throw;
            }
        }

        // ════════════════════════════════════════════════════════════════════════
        // KHÓA THEO KIỂM KÊ (spec kiểm kê 2026-12-17 mục 6.3, §9 mục 9)
        // ════════════════════════════════════════════════════════════════════════

        // Nhóm của từng dòng TTCuonDay: sản phẩm + khóa Lot (quy tắc chung TonKhoCoDau) + quy cách.
        private const string NhomDongNhapKhoSql = @"
            SELECT nk.id AS PhieuId,
                   tp.DanhSachSP_ID AS SanPhamId,
                   " + DG_TonKhoBTP_v02.Database.Kho.TonKho.TonKhoCoDau.KhoaLotSql + @" AS Lot,
                   COALESCE(cd.ChieuDai_1cuon, 0) AS QuyCach
            FROM TTNhapKhoTP nk
            JOIN TTThanhPham tp ON tp.id = nk.TTThanhPham_ID
            JOIN TTCuonDay cd ON cd.ThongTinNhapKho_ID = nk.id";

        // Phiếu KIEM_KE mới nhất (id lớn nhất, lớn hơn phiếu đang xét) cùng nhóm với bất kỳ dòng nào của phiếu đang xét.
        private const string PhieuKiemKeSauCungNhomSql = @"
            SELECT k.PhieuId, k.Lot, k.QuyCach
            FROM (" + NhomDongNhapKhoSql + @" WHERE nk.id = @Id) p
            JOIN (" + NhomDongNhapKhoSql + @" WHERE nk.LoaiNhapKho = 'KIEM_KE' AND nk.id > @Id) k
              ON k.SanPhamId = p.SanPhamId AND k.Lot = p.Lot AND k.QuyCach = p.QuyCach
            ORDER BY k.PhieuId DESC
            LIMIT 1;";

        /// <summary>
        /// Lý do phiếu nhập kho bị khóa sửa/xóa do kiểm kê; <c>null</c> nếu phiếu tự do (hoặc không tồn tại).
        /// Khóa khi (a) phiếu là KIEM_KE (chỉnh bằng phiếu điều chỉnh mới), hoặc (b) phiếu thường mà nhóm
        /// (sản phẩm + Lot + quy cách của bất kỳ dòng TTCuonDay nào của phiếu) có phiếu KIEM_KE với id lớn hơn.
        /// Phiếu thường nhập sau phiếu KIEM_KE mới nhất của nhóm không bị ảnh hưởng.
        /// </summary>
        internal static string? LyDoKhoaKiemKe(SQLiteConnection conn, SQLiteTransaction? tran, long idNhapKho)
        {
            if (conn == null) throw new ArgumentNullException(nameof(conn));

            string? loai;
            using (var cmd = new SQLiteCommand("SELECT LoaiNhapKho FROM TTNhapKhoTP WHERE id=@Id LIMIT 1;", conn, tran))
            {
                cmd.Parameters.AddWithValue("@Id", idNhapKho);
                object value = cmd.ExecuteScalar();
                if (value == null || value == DBNull.Value) return null;
                loai = Convert.ToString(value);
            }

            if (string.Equals(loai, "KIEM_KE", StringComparison.Ordinal))
            {
                return $"Phiếu nhập kho id={idNhapKho} là phiếu điều chỉnh kiểm kê nên không được sửa hoặc xóa. " +
                    "Muốn thay đổi tồn, hãy lập phiếu điều chỉnh mới.";
            }

            using (var cmd = new SQLiteCommand(PhieuKiemKeSauCungNhomSql, conn, tran))
            {
                cmd.Parameters.AddWithValue("@Id", idNhapKho);
                using SQLiteDataReader reader = cmd.ExecuteReader();
                if (!reader.Read()) return null;

                long phieuKiemKe = Convert.ToInt64(reader["PhieuId"]);
                string lot = Convert.ToString(reader["Lot"]) ?? string.Empty;
                long quyCach = Convert.ToInt64(reader["QuyCach"]);
                return $"Phiếu nhập kho id={idNhapKho} được nhập trước phiếu kiểm kê id={phieuKiemKe} " +
                    $"của cùng nhóm (Lot {lot}, quy cách {quyCach} m) nên đã bị khóa mọi sửa và xóa, kể cả ghi chú. " +
                    "Muốn thay đổi tồn, hãy dùng phiếu điều chỉnh.";
            }
        }

        /// <summary>
        /// Ném <see cref="InvalidOperationException"/> nếu bất kỳ phiếu nhập kho nào của TTThanhPham thuộc diện khóa
        /// kiểm kê (<see cref="LyDoKhoaKiemKe"/>). Dùng trước khi đổi sản phẩm / mã Bin hoặc xóa TTThanhPham.
        /// </summary>
        internal static void ChanNeuTTThanhPhamBiKhoa(SQLiteConnection conn, SQLiteTransaction tran, long ttThanhPhamId)
        {
            if (conn == null) throw new ArgumentNullException(nameof(conn));
            // Database chỉ có phần sản xuất (chưa có bảng phiếu nhập kho) thì không có phiếu nào để khóa.
            if (!TableExists(conn, tran, "TTNhapKhoTP")) return;

            var dsPhieu = new List<long>();
            using (var cmd = new SQLiteCommand(
                "SELECT id FROM TTNhapKhoTP WHERE TTThanhPham_ID=@TpId ORDER BY id;", conn, tran))
            {
                cmd.Parameters.AddWithValue("@TpId", ttThanhPhamId);
                using SQLiteDataReader reader = cmd.ExecuteReader();
                while (reader.Read())
                    dsPhieu.Add(Convert.ToInt64(reader[0]));
            }

            foreach (long idPhieu in dsPhieu)
            {
                string? lyDo = LyDoKhoaKiemKe(conn, tran, idPhieu);
                if (lyDo != null)
                {
                    throw new InvalidOperationException(
                        $"Không được đổi sản phẩm, mã Bin hoặc xóa thành phẩm id={ttThanhPhamId} vì nhóm tồn đã kiểm kê. {lyDo}");
                }
            }
        }

        // Phiếu KIEM_KE mới nhất của nhóm ĐÍCH (sản phẩm + Lot của mã Bin mới + quy cách) có id lớn hơn phiếu bị chuyển vào.
        // Khóa Lot của mã Bin mới tính bằng cùng biểu thức KhoaLotSql trên một dòng tạm có cột MaBin (alias tp).
        private const string PhieuKiemKeNhomDichSql = @"
            SELECT k.PhieuId, k.Lot, k.QuyCach
            FROM (" + NhomDongNhapKhoSql + @"
                  WHERE nk.LoaiNhapKho = 'KIEM_KE' AND nk.id > @PhieuId
                    AND tp.DanhSachSP_ID = @SanPham AND COALESCE(cd.ChieuDai_1cuon, 0) = @QuyCach) k
            WHERE k.Lot = (SELECT " + DG_TonKhoBTP_v02.Database.Kho.TonKho.TonKhoCoDau.KhoaLotSql + @"
                           FROM (SELECT @MaBin AS MaBin) tp)
            ORDER BY k.PhieuId DESC
            LIMIT 1;";

        /// <summary>
        /// Lý do chặn khi một phiếu (id <paramref name="idPhieu"/>) sẽ rơi vào nhóm đích (sản phẩm + Lot của mã Bin + quy cách)
        /// đứng TRƯỚC phiếu KIEM_KE mới nhất của nhóm đó (làm lệch tồn đã kiểm); <c>null</c> nếu không lệch.
        /// </summary>
        private static string? LyDoKhoaNhomDich(
            SQLiteConnection conn, SQLiteTransaction? tran, long idPhieu, long? sanPham, string? maBin, long quyCach)
        {
            if (!sanPham.HasValue) return null;
            using var cmd = new SQLiteCommand(PhieuKiemKeNhomDichSql, conn, tran);
            cmd.Parameters.AddWithValue("@PhieuId", idPhieu);
            cmd.Parameters.AddWithValue("@SanPham", sanPham.Value);
            cmd.Parameters.AddWithValue("@QuyCach", quyCach);
            cmd.Parameters.AddWithValue("@MaBin", (object?)maBin ?? DBNull.Value);
            using SQLiteDataReader reader = cmd.ExecuteReader();
            if (!reader.Read()) return null;

            long phieuKiemKe = Convert.ToInt64(reader["PhieuId"]);
            string lot = Convert.ToString(reader["Lot"]) ?? string.Empty;
            return $"Thay đổi làm phiếu nhập kho id={idPhieu} rơi vào nhóm đã kiểm kê (Lot {lot}, quy cách {quyCach} m) " +
                $"trước phiếu kiểm kê id={phieuKiemKe}, làm lệch tồn đã kiểm. Muốn thay đổi tồn, hãy dùng phiếu điều chỉnh.";
        }

        /// <summary>
        /// Sửa chiều dài 1 cuộn của phiếu nhập kho: chặn nếu dòng nào chuyển vào nhóm (cùng sản phẩm + Lot, quy cách mới)
        /// có phiếu KIEM_KE id lớn hơn phiếu này. Quy cách không đổi thì nhóm đích là chính nhóm cũ (đã qua kiểm tra khóa).
        /// </summary>
        private static void ChanNeuDoiQuyCachVaoNhomDaKiemKe(
            SQLiteConnection conn, SQLiteTransaction tran, long idNhapKho, long ttThanhPhamId,
            IEnumerable<DG_TonKhoBTP_v02.Models.ThongTinCuonDay> dsCuon)
        {
            long? sanPham;
            string? maBin;
            using (var cmd = new SQLiteCommand("SELECT DanhSachSP_ID, MaBin FROM TTThanhPham WHERE id=@Id LIMIT 1;", conn, tran))
            {
                cmd.Parameters.AddWithValue("@Id", ttThanhPhamId);
                using SQLiteDataReader reader = cmd.ExecuteReader();
                if (!reader.Read()) return;
                sanPham = reader["DanhSachSP_ID"] == DBNull.Value ? (long?)null : Convert.ToInt64(reader["DanhSachSP_ID"]);
                maBin = reader["MaBin"] == DBNull.Value ? null : Convert.ToString(reader["MaBin"]);
            }

            foreach (long quyCach in dsCuon.Where(x => x != null).Select(x => (long)x.TongChieuDai).Distinct())
            {
                string? lyDo = LyDoKhoaNhomDich(conn, tran, idNhapKho, sanPham, maBin, quyCach);
                if (lyDo != null)
                    throw new InvalidOperationException(lyDo);
            }
        }

        /// <summary>
        /// Chặn câu lệnh đổi sản phẩm và/hoặc mã Bin của TTThanhPham khi (1) TTThanhPham có phiếu bị khóa kiểm kê, hoặc
        /// (2) các phiếu của nó sẽ rơi vào nhóm đích (sản phẩm + Lot mới, từng quy cách) trước phiếu KIEM_KE mới nhất
        /// của nhóm đích. <paramref name="sanPhamMoi"/> / <paramref name="maBinMoi"/> = null nghĩa là câu lệnh không đổi
        /// trường đó. Không đổi giá trị (so khớp chính xác) thì không kiểm tra.
        /// </summary>
        internal static void ChanNeuDoiNhomTTThanhPham(
            SQLiteConnection conn, SQLiteTransaction tran, long ttThanhPhamId, long? sanPhamMoi, string? maBinMoi)
        {
            if (conn == null) throw new ArgumentNullException(nameof(conn));
            if (!sanPhamMoi.HasValue && maBinMoi == null) return;

            bool coDoi;
            long? sanPhamDich;
            string? maBinDich;
            using (var cmd = new SQLiteCommand(@"
                SELECT DanhSachSP_ID, MaBin
                FROM TTThanhPham
                WHERE id=@Id
                LIMIT 1;", conn, tran))
            {
                cmd.Parameters.AddWithValue("@Id", ttThanhPhamId);
                using SQLiteDataReader reader = cmd.ExecuteReader();
                if (!reader.Read()) return;

                long? sanPhamCu = reader["DanhSachSP_ID"] == DBNull.Value ? (long?)null : Convert.ToInt64(reader["DanhSachSP_ID"]);
                string? maBinCu = reader["MaBin"] == DBNull.Value ? null : Convert.ToString(reader["MaBin"]);
                coDoi = (sanPhamMoi.HasValue && sanPhamMoi != sanPhamCu)
                    || (maBinMoi != null && !string.Equals(maBinMoi, maBinCu, StringComparison.Ordinal));
                sanPhamDich = sanPhamMoi ?? sanPhamCu;
                maBinDich = maBinMoi ?? maBinCu;
            }

            if (!coDoi) return;
            ChanNeuTTThanhPhamBiKhoa(conn, tran, ttThanhPhamId);
            if (!TableExists(conn, tran, "TTNhapKhoTP")) return;

            // Nhóm đích: mỗi (phiếu, quy cách) của TTThanhPham này sau khi đổi sản phẩm/mã Bin.
            var dsDong = new List<(long PhieuId, long QuyCach)>();
            using (var cmd = new SQLiteCommand(@"
                SELECT DISTINCT nk.id, COALESCE(cd.ChieuDai_1cuon, 0)
                FROM TTNhapKhoTP nk
                JOIN TTCuonDay cd ON cd.ThongTinNhapKho_ID = nk.id
                WHERE nk.TTThanhPham_ID = @TpId
                ORDER BY nk.id;", conn, tran))
            {
                cmd.Parameters.AddWithValue("@TpId", ttThanhPhamId);
                using SQLiteDataReader reader = cmd.ExecuteReader();
                while (reader.Read())
                    dsDong.Add((Convert.ToInt64(reader[0]), Convert.ToInt64(reader[1])));
            }

            foreach (var dong in dsDong)
            {
                string? lyDo = LyDoKhoaNhomDich(conn, tran, dong.PhieuId, sanPhamDich, maBinDich, dong.QuyCach);
                if (lyDo != null)
                {
                    throw new InvalidOperationException(
                        $"Không được đổi sản phẩm hoặc mã Bin của thành phẩm id={ttThanhPhamId}. {lyDo}");
                }
            }
        }

        public static List<DG_TonKhoBTP_v02.Models.ThongTinCuonDay> LayThongTinCuonDay(long idNhapKho)
        {
            var result = new List<DG_TonKhoBTP_v02.Models.ThongTinCuonDay>();
            if (idNhapKho <= 0) return result;

            using var conn = DB_Base.OpenConnection();
            bool laTonDau = LaPhieuTonDau(conn, null, idNhapKho, out bool coQrTonDauDaDung);

            bool coBangLichSuCatDay = TableExists(conn, null, "LichSuCatDay");
            bool coBangTTXuatKho = TableExists(conn, null, "TTXuatKho");
            bool coBangLichSuLayCuon = TableExists(conn, null, "LichSuLayCuon");
            bool coBangTonCuonLe = TableExists(conn, null, "TonCuonLe");
            bool coBangKeHoachCatNhom = TableExists(conn, null, "KeHoachCatNhom");
            bool coBangLichSuCatMoi = TableExists(conn, null, "LichSuCat");

            string lichSuCatExpr = coBangLichSuCatDay
                ? "EXISTS(SELECT 1 FROM LichSuCatDay ls WHERE ls.TTCuonDay_ID = cd.id LIMIT 1)"
                : "0";
            string xuatKhoExpr = coBangTTXuatKho
                ? "EXISTS(SELECT 1 FROM TTXuatKho xk WHERE xk.TTCuonDay_ID = cd.id LIMIT 1)"
                : "0";
            string lichSuLayCuonExpr = coBangLichSuLayCuon
                ? "EXISTS(SELECT 1 FROM LichSuLayCuon ls WHERE ls.TTCuonDay_ID = cd.id LIMIT 1)"
                : "0";
            string keHoachCatMoiExpr = coBangTonCuonLe && coBangKeHoachCatNhom
                ? @"EXISTS(
                        SELECT 1
                        FROM TonCuonLe tl
                        INNER JOIN KeHoachCatNhom n ON n.TonCuonLe_ID = tl.id
                        WHERE tl.TTCuonDay_ID = cd.id
                        LIMIT 1
                    )"
                : "0";
            string lichSuCatMoiExpr = coBangTonCuonLe && coBangLichSuCatMoi
                ? @"EXISTS(
                        SELECT 1
                        FROM TonCuonLe tl
                        INNER JOIN LichSuCat lc ON lc.TonCuonLe_ID = tl.id
                        WHERE tl.TTCuonDay_ID = cd.id
                        LIMIT 1
                    )"
                : "0";

            string sql = $@"
                SELECT
                    cd.id AS TTCuonDay_ID,
                    cd.TTCuonDay_CD_ID,
                    cd.SoCuon,
                    cd.ChieuDai_1cuon,
                    cd.SoDau,
                    cd.SoCuoi,
                    cd.GhiChu,
                    cd.TTLo_ID,
                    lo.KichThuoc AS KichThuocLo,
                    CASE
                        WHEN cd.TTLo_ID IS NULL THEN 1
                        WHEN lo.id IS NOT NULL THEN 1
                        ELSE 0
                    END AS TTLoHopLe,
                    CASE WHEN
                        ({lichSuCatExpr})
                        OR ({xuatKhoExpr})
                        OR ({lichSuLayCuonExpr})
                        OR ({keHoachCatMoiExpr})
                        OR ({lichSuCatMoiExpr})
                    THEN 1 ELSE 0 END AS CoLichSuDownstream
                FROM TTCuonDay cd
                LEFT JOIN TTLo lo ON lo.id = cd.TTLo_ID
                WHERE cd.ThongTinNhapKho_ID = @ThongTinNhapKho_ID
                ORDER BY cd.id;";

            using var cmd = new SQLiteCommand(sql, conn);
            cmd.Parameters.AddWithValue("@ThongTinNhapKho_ID", idNhapKho);
            using SQLiteDataReader reader = cmd.ExecuteReader();

            while (reader.Read())
            {
                result.Add(new DG_TonKhoBTP_v02.Models.ThongTinCuonDay
                {
                    TTCuonDay_ID = Convert.ToInt64(reader["TTCuonDay_ID"]),
                    TTCuonDay_CD_ID = reader["TTCuonDay_CD_ID"] == DBNull.Value
                        ? (long?)null
                        : Convert.ToInt64(reader["TTCuonDay_CD_ID"]),
                    LaTonDau = laTonDau,
                    CoLichSuDownstream = coQrTonDauDaDung || Convert.ToInt32(reader["CoLichSuDownstream"]) == 1,
                    TTLo_ID = reader["TTLo_ID"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["TTLo_ID"]),
                    KichThuocLo = reader["KichThuocLo"] == DBNull.Value
                        ? string.Empty
                        : (reader["KichThuocLo"].ToString() ?? string.Empty).Trim(),
                    TTLoHopLe = Convert.ToInt32(reader["TTLoHopLe"]) == 1,
                    SoCuon = reader["SoCuon"] == DBNull.Value ? 0 : Convert.ToInt32(reader["SoCuon"]),
                    TongChieuDai = reader["ChieuDai_1cuon"] == DBNull.Value ? 0 : Convert.ToInt32(reader["ChieuDai_1cuon"]),
                    SoDau = reader["SoDau"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["SoDau"]),
                    soCuoi = reader["SoCuoi"] == DBNull.Value ? (int?)null : Convert.ToInt32(reader["SoCuoi"]),
                    Ghichu = reader["GhiChu"] == DBNull.Value ? string.Empty : reader["GhiChu"].ToString()
                });
            }

            return result;
        }

        // ════════════════════════════════════════════════════════════════════════
        // HELPERS
        // ════════════════════════════════════════════════════════════════════════

        private static string ParseStr(DataGridViewRow row, string col)
        {
            var v = row.Cells[col].Value?.ToString();
            return string.IsNullOrWhiteSpace(v) ? null : v.Trim();
        }

        private static int? ParseInt(DataGridViewRow row, string col) =>
            int.TryParse(row.Cells[col].Value?.ToString(), out int v) ? v : (int?)null;

        private static long? ParseLong(DataGridViewRow row, string col) =>
            long.TryParse(row.Cells[col].Value?.ToString(), out long v) ? v : (long?)null;

        private static double? ParseDbl(DataGridViewRow row, string col) =>
            double.TryParse(
                row.Cells[col].Value?.ToString(),
                System.Globalization.NumberStyles.Any,
                System.Globalization.CultureInfo.CurrentCulture,
                out double v) ? v : (double?)null;

        // ════════════════════════════════════════════════════════════════════════
        // LẤY THÔNG TIN TTBoSung VÀ TTLo ĐỂ ĐIỀN VÀO GRID
        // ════════════════════════════════════════════════════════════════════════

        /// <summary>
        /// Trả về thông tin từ TTBoSung (tenChiTiet, tieuChuan, heSoT)
        /// và TTLo (klKhoiLuong, klKhoiLuongCaNanPhu) theo TTThanhPham_ID và chieuCaoLo.
        /// </summary>
        public static ThongTinBoSungVaLo LayThongTinBoSungVaLo(long ttThanhPhamId, double chieuCaoLo)
        {
            const string sql = @"
                SELECT
                    bs.TenChiTiet               AS tenChiTiet,
                    bs.TieuChuan                AS tieuChuan,
                    CAST(IFNULL(bs.T, 0) AS REAL) AS heSoT,
                    lo.KhoiLuong                AS klKhoiLuong,
                    lo.KhoiLuongCaNanPhu        AS klKhoiLuongCaNanPhu
                FROM TTThanhPham tp
                LEFT JOIN TTBoSung bs ON bs.DanhSachMaSP_ID = tp.DanhSachSP_ID
                LEFT JOIN TTLo lo     ON CAST(lo.KichThuoc AS TEXT) = CAST(@chieuCaoLo AS TEXT)
                WHERE tp.id = @ttThanhPhamId
                  AND tp.Temp = 0
                LIMIT 1;";

            using var conn = DB_Base.OpenConnection();
            using var cmd = new SQLiteCommand(sql, conn);
            cmd.Parameters.AddWithValue("@ttThanhPhamId", ttThanhPhamId);
            cmd.Parameters.AddWithValue("@chieuCaoLo", chieuCaoLo);

            using var reader = cmd.ExecuteReader();
            if (!reader.Read())
                return new ThongTinBoSungVaLo();

            return new ThongTinBoSungVaLo
            {
                TenChiTiet = reader["tenChiTiet"] == DBNull.Value ? string.Empty : reader["tenChiTiet"].ToString(),
                TieuChuan = reader["tieuChuan"] == DBNull.Value ? string.Empty : reader["tieuChuan"].ToString(),
                HeSoT = reader["heSoT"] == DBNull.Value ? 0 : Convert.ToDouble(reader["heSoT"]),
                KlKhoiLuong = reader["klKhoiLuong"] == DBNull.Value ? (double?)null : Convert.ToDouble(reader["klKhoiLuong"]),
                KlKhoiLuongCaNanPhu = reader["klKhoiLuongCaNanPhu"] == DBNull.Value ? (double?)null : Convert.ToDouble(reader["klKhoiLuongCaNanPhu"]),
            };
        }
    }
}
