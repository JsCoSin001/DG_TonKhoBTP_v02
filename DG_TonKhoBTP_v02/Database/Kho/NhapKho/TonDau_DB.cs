using System;
using System.Collections.Generic;
using System.Data;
using System.Data.SQLite;
using System.Globalization;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using DG_TonKhoBTP_v02.Models;

namespace DG_TonKhoBTP_v02.Database.ChatLuong
{
    public static partial class NhapKho_DB
    {
        internal const string GhiChuNguonTonDau = "Tạo tồn đầu cho Nhập kho";

        private const string SoCuonChanDaDung = @"
            COALESCE((SELECT SUM(ls.SoLuong) FROM LichSuLayCuon ls WHERE ls.TTCuonDay_ID=cd.id),0)
            + (SELECT COUNT(DISTINCT lc.TonCuonLe_ID) FROM LichSuCat lc
               JOIN TonCuonLe tl ON tl.id=lc.TonCuonLe_ID
               WHERE lc.LoaiNguon='CUON_CHAN' AND tl.TTCuonDay_ID=cd.id)";

        private const string NguonCuonChanCungMa = @"
            FROM TTThanhPham tp
            JOIN TTNhapKhoTP nk ON nk.TTThanhPham_ID = tp.id
            JOIN TTCuonDay cd ON cd.ThongTinNhapKho_ID = nk.id
            WHERE instr(tp.MaBin, @DoanMa) > 0 AND tp.NhapKho = 1 AND tp.Temp = 0
              AND cd.SoDau IS NULL AND cd.SoCuoi IS NULL";

        public static string ChuanHoaMaBinTonDau(string maBin, out bool maSo)
        {
            string ma = (maBin ?? string.Empty).Trim();
            maSo = ma.Length > 0 && ma.All(c => c >= '0' && c <= '9');
            return maSo ? $"TD-{ma}/0-01-00" : ma;
        }

        public static Task<DataTable> TimGoiYMaBinTonDauAsync(string keyword, CancellationToken ct)
        {
            return Task.Run(() =>
            {
                ct.ThrowIfCancellationRequested();
                using var conn = DB_Base.OpenConnection();
                return BangTonDau(conn, null, @"
                    SELECT tp.MaBin
                    FROM TTThanhPham tp
                    INNER JOIN DanhSachMaSP sp ON sp.id = tp.DanhSachSP_ID
                    WHERE sp.KieuSP = 'TP'
                      AND instr(UPPER(tp.MaBin), UPPER(@Tim)) > 0
                    ORDER BY tp.MaBin
                    LIMIT 30", P("@Tim", (keyword ?? string.Empty).Trim()));
            }, ct);
        }

        public static long TaoTonDau(string maBin, long sanPhamId, ThongTinCuonDay cuon, string nguoiLam)
            => TaoTonDau(maBin, sanPhamId, cuon, nguoiLam, out _);

        internal static long TaoTonDau(string maBin, long sanPhamId, ThongTinCuonDay cuon, string nguoiLam, out long tpId)
        {
            if (cuon == null) throw new ArgumentNullException(nameof(cuon));
            string ma = ChuanHoaMaBinTonDau(maBin, out bool maSo);
            if (ma.Length == 0 || ma.Contains(";") || ma.Any(char.IsControl))
                throw new InvalidOperationException("Nhập mã LOT hợp lệ, không chứa dấu chấm phẩy.");
            if (string.IsNullOrWhiteSpace(nguoiLam))
                throw new InvalidOperationException("Không xác định được người nhập kho.");
            if (cuon.SoDau < 0 || cuon.soCuoi < 0)
                throw new InvalidOperationException("Số đầu và số cuối phải lớn hơn hoặc bằng 0.");

            KiemTraKieuCuonHopLe(0, cuon.SoCuon, cuon.TongChieuDai, cuon.SoDau, cuon.soCuoi);
            bool le = LaCuonLe(cuon.SoDau, cuon.soCuoi);
            if (maSo && le)
                throw new InvalidOperationException("LOT chỉ gồm chữ số được dùng để tạo cuộn chẵn.");
            if (le != cuon.TTLo_ID.HasValue)
                throw new InvalidOperationException(le ? "Chọn kích thước lô của cuộn lẻ." : "Cuộn chẵn không có kích thước lô.");

            using var conn = DB_Base.OpenConnection();
            using var tran = conn.BeginTransaction();
            if (GiaTriTonDau(conn, tran, "SELECT 1 FROM TTThanhPham WHERE TRIM(MaBin)=@MaBin LIMIT 1", P("@MaBin", ma)) != null)
                throw new InvalidOperationException($"LOT {ma} đã tồn tại. Tra lại LOT để xem hoặc in tem.");

            object? ten = GiaTriTonDau(conn, tran, "SELECT Ten FROM DanhSachMaSP WHERE id=@Id AND KieuSP='TP'", P("@Id", sanPhamId));
            if (ten == null || ten == DBNull.Value)
                throw new InvalidOperationException("Chọn sản phẩm thành phẩm từ danh sách gợi ý.");

            if (le)
            {
                if (GiaTriTonDau(conn, tran, "SELECT 1 FROM TTLo WHERE id=@Id AND Active=1 AND TRIM(IFNULL(KichThuoc,''))<>''", P("@Id", cuon.TTLo_ID)) == null)
                    throw new InvalidOperationException("Kích thước lô không còn trong danh mục đang sử dụng.");
                if (GiaTriTonDau(conn, tran, "SELECT 1 FROM TonCuonLe WHERE MaCuon=@MaBin", P("@MaBin", ma)) != null)
                    throw new InvalidOperationException($"Mã cuộn lẻ {ma} đã tồn tại.");
            }
            else
            {
                string maQr = LayMaQrCuonChanTonDau(ma);
                if (CoMaCuonChanMoHo(conn, tran, maQr, sanPhamId))
                    throw new InvalidOperationException($"Mã QR {maQr} đang khớp với nguồn cuộn chẵn của sản phẩm khác.");
            }

            DateTime lucNhap = DateTime.Now;
            string ngay = lucNhap.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
            tpId = Convert.ToInt64(GiaTriTonDau(conn, tran, @"
                INSERT INTO TTThanhPham
                    (DanhSachSP_ID, MaBin, NhapKho, Temp, ChieuDaiSau, KhoiLuongSau, GhiChu, DateInsert, CongDoan)
                VALUES (@SpId, @MaBin, 1, 0, 0, NULL, @GhiChu, @LucNhap, '5');
                SELECT last_insert_rowid();",
                P("@SpId", sanPhamId), P("@MaBin", ma), P("@GhiChu", GhiChuNguonTonDau),
                P("@LucNhap", lucNhap.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture))));
            long nhapKhoId = Convert.ToInt64(GiaTriTonDau(conn, tran, @"
                INSERT INTO TTNhapKhoTP (NgayNhapKho, TTThanhPham_ID, TenSP, TongChieuDai, GhiChu, NguoiLam, LoaiNhapKho)
                VALUES (@Ngay, @TpId, @TenSP, @Tong, '', @NguoiLam, 'TON_DAU');
                SELECT last_insert_rowid();",
                P("@Ngay", ngay), P("@TpId", tpId), P("@TenSP", ten),
                P("@Tong", (long)cuon.SoCuon * cuon.TongChieuDai), P("@NguoiLam", nguoiLam.Trim())));
            long cuonId = Convert.ToInt64(GiaTriTonDau(conn, tran, @"
                INSERT INTO TTCuonDay (ThongTinNhapKho_ID, SoCuon, ChieuDai_1cuon, SoDau, SoCuoi, TTLo_ID, GhiChu, Ngay)
                VALUES (@NhapKhoId, @SoCuon, @ChieuDai, @SoDau, @SoCuoi, @TTLoId, @GhiChu, @Ngay);
                SELECT last_insert_rowid();",
                P("@NhapKhoId", nhapKhoId), P("@SoCuon", cuon.SoCuon), P("@ChieuDai", cuon.TongChieuDai),
                P("@SoDau", cuon.SoDau), P("@SoCuoi", cuon.soCuoi), P("@TTLoId", cuon.TTLo_ID),
                P("@GhiChu", cuon.Ghichu ?? string.Empty), P("@Ngay", ngay)));
            if (le)
            {
                using var cmd = new SQLiteCommand(@"
                    INSERT INTO TonCuonLe (MaCuon, TTThanhPham_ID, TTCuonDay_ID, SoDau, SoCuoi, TrangThai, GhiChu)
                    VALUES (@MaBin, @TpId, @CuonId, @SoDau, @SoCuoi, 'ACTIVE', @GhiChu)", conn, tran);
                cmd.Parameters.AddRange(new[] { P("@MaBin", ma), P("@TpId", tpId), P("@CuonId", cuonId),
                    P("@SoDau", cuon.SoDau), P("@SoCuoi", cuon.soCuoi), P("@GhiChu", cuon.Ghichu ?? string.Empty) });
                cmd.ExecuteNonQuery();
            }

            tran.Commit();
            return nhapKhoId;
        }

        // Tra nguyên mã đã được form xác nhận. Một hồ sơ được chọn từ danh sách có thể mang mã số cũ.
        public static NhapKhoTonDau? DocLotTonDau(string maBin)
        {
            using var conn = DB_Base.OpenConnection();
            using var tran = conn.BeginTransaction(IsolationLevel.ReadCommitted);
            var bangTp = BangTonDau(conn, tran, @"
                SELECT tp.id, tp.MaBin, tp.NhapKho, tp.Temp, tp.GhiChu, tp.DanhSachSP_ID, sp.Ten, sp.Ma
                FROM TTThanhPham tp LEFT JOIN DanhSachMaSP sp ON sp.id=tp.DanhSachSP_ID
                WHERE TRIM(tp.MaBin)=@MaBin LIMIT 2", P("@MaBin", (maBin ?? string.Empty).Trim()));
            if (bangTp.Rows.Count == 0) return null;
            if (bangTp.Rows.Count > 1) throw new InvalidOperationException("LOT khớp với nhiều bản ghi. Kiểm tra lại mã Bin.");

            DataRow tp = bangTp.Rows[0];
            var lot = new NhapKhoTonDau
            {
                TTThanhPhamId = Convert.ToInt64(tp["id"]),
                MaBin = ChuoiTonDau(tp, "MaBin"),
                TenSP = ChuoiTonDau(tp, "Ten"),
                MaSP = ChuoiTonDau(tp, "Ma")
            };
            var chiTiet = BangTonDau(conn, tran, @"
                SELECT nk.id AS NhapKhoId, nk.NgayNhapKho, nk.NguoiLam, cd.id AS CuonId,
                       cd.TTCuonDay_CD_ID, cd.SoCuon, cd.ChieuDai_1cuon, cd.SoDau, cd.SoCuoi,
                       cd.TTLo_ID, lo.KichThuoc, cd.GhiChu
                FROM TTNhapKhoTP nk LEFT JOIN TTCuonDay cd ON cd.ThongTinNhapKho_ID=nk.id
                LEFT JOIN TTLo lo ON lo.id=cd.TTLo_ID
                WHERE nk.TTThanhPham_ID=@Id AND nk.LoaiNhapKho='TON_DAU' LIMIT 2", P("@Id", lot.TTThanhPhamId));
            // Chỉ dựng chi tiết từ phiếu TON_DAU: phiếu KIEM_KE gắn cùng LOT không làm mất điều kiện "đúng một dòng"
            // và không được coi là cuộn vật lý (spec kiểm kê 2026-12-17 mục 6.3.4).
            if (chiTiet.Rows.Count == 1 && chiTiet.Rows[0]["CuonId"] != DBNull.Value)
            {
                var row = chiTiet.Rows[0];
                lot.NhapKhoId = Convert.ToInt64(row["NhapKhoId"]);
                lot.NgayNhapKho = ChuoiTonDau(row, "NgayNhapKho");
                lot.NguoiLam = ChuoiTonDau(row, "NguoiLam");
                lot.ChiTietNhap = new ThongTinCuonDay
                {
                    TTCuonDay_ID = Convert.ToInt64(row["CuonId"]),
                    TTCuonDay_CD_ID = row["TTCuonDay_CD_ID"] == DBNull.Value ? (long?)null : Convert.ToInt64(row["TTCuonDay_CD_ID"]),
                    SoCuon = SoTonDau(row, "SoCuon") ?? 0,
                    TongChieuDai = SoTonDau(row, "ChieuDai_1cuon") ?? 0,
                    SoDau = SoTonDau(row, "SoDau"),
                    soCuoi = SoTonDau(row, "SoCuoi"),
                    TTLo_ID = SoTonDau(row, "TTLo_ID"),
                    KichThuocLo = ChuoiTonDau(row, "KichThuoc"),
                    Ghichu = ChuoiTonDau(row, "GhiChu")
                };
            }

            if (SoTonDau(tp, "NhapKho") != 1 || SoTonDau(tp, "Temp") != 0)
                lot.ThongBao = "LOT đã có nhưng chưa nhập kho chính thức.";
            else if (ChuoiTonDau(tp, "GhiChu") != GhiChuNguonTonDau)
                lot.ThongBao = "LOT đã có. Tra phiếu nhập kho để xem nguồn nhập này.";
            else if (lot.ChiTietNhap == null || lot.ChiTietNhap.TTCuonDay_CD_ID.HasValue || lot.TenSP.Length == 0)
                lot.ThongBao = "LOT tồn đầu thiếu dữ liệu nguồn hợp lệ.";
            else
            {
                lot.LaTonDau = true;
                long sanPhamId = Convert.ToInt64(tp["DanhSachSP_ID"]);
                var cuon = lot.ChiTietNhap;
                if (LaCuonLe(cuon.SoDau, cuon.soCuoi))
                    lot.Tem = new[] { DocTemLeTonDau(conn, tran, lot.MaBin, 1, sanPhamId, cuon.TTCuonDay_ID) };
                else if (LaCuonChan(cuon.SoDau, cuon.soCuoi) && cuon.SoCuon > 0 && cuon.TongChieuDai > 0)
                    lot.Tem = DocTemCuonChanTonDau(conn, tran, lot, sanPhamId, cuon);
                else
                    lot.ThongBao = "Thông số cuộn nhập chưa hợp lệ để in tem.";
            }

            tran.Commit();
            return lot;
        }

        private static string LayMaQrCuonChanTonDau(string maBin)
        {
            int dauCheo = maBin.IndexOf('/');
            int dauGach = dauCheo > 0 ? maBin.LastIndexOf('-', dauCheo - 1) : -1;
            if (dauGach < 0 || dauCheo <= dauGach + 1)
                throw new InvalidOperationException("Mã Bin cuộn chẵn phải có đoạn -mã tra cứu/ để B3 nhận diện.");
            string ma = maBin.Substring(dauGach + 1, dauCheo - dauGach - 1);
            if (ma != ma.Trim() || ma.Contains(";") || ma.Any(char.IsControl))
                throw new InvalidOperationException("Phần mã tra cứu của LOT cuộn chẵn không hợp lệ.");
            return ma;
        }

        private static bool CoMaCuonChanMoHo(SQLiteConnection conn, SQLiteTransaction tran, string maQr, long sanPhamId)
            => GiaTriTonDau(conn, tran, "SELECT 1 " + NguonCuonChanCungMa + " AND tp.DanhSachSP_ID<>@SpId LIMIT 1",
                P("@DoanMa", $"-{maQr}/"), P("@SpId", sanPhamId)) != null;

        private static IReadOnlyList<NhapKhoTonDauTem> DocTemCuonChanTonDau(SQLiteConnection conn, SQLiteTransaction tran,
            NhapKhoTonDau lot, long sanPhamId, ThongTinCuonDay cuon)
        {
            string maQr = LayMaQrCuonChanTonDau(lot.MaBin);
            string prefixQr = $"cuontp;{maQr};";
            string prefixTem = TienToTemTonDau(lot.TTThanhPhamId);
            bool maMoHo = CoMaCuonChanMoHo(conn, tran, maQr, sanPhamId);
            // Phiếu điều chỉnh kiểm kê không phải cuộn vật lý: không mở in tem từ phiếu KIEM_KE (dương hay âm).
            bool coTonChan = !maMoHo && GiaTriTonDau(conn, tran, @"
                SELECT 1 " + NguonCuonChanCungMa + @"
                  AND nk.LoaiNhapKho<>'KIEM_KE'
                  AND tp.DanhSachSP_ID=@SpId AND cd.ChieuDai_1cuon=@ChieuDai
                  AND IFNULL(cd.SoCuon,0) > (" + SoCuonChanDaDung + @")
                LIMIT 1", P("@DoanMa", $"-{maQr}/"), P("@SpId", sanPhamId), P("@ChieuDai", cuon.TongChieuDai)) != null;
            // Spec kiểm kê 6.3(4): kiểm tra tồn dương theo quy tắc 6.2 — nhóm SP + Lot + quy cách phải còn tồn có dấu > 0
            // (tính cả phiếu KIEM_KE âm); nhóm mâu thuẫn chuyển lẻ (Ton null) coi như không còn tồn. Giữ thêm điều kiện
            // theo nguồn ở trên để chỗ nào trước đây bị chặn thì vẫn bị chặn.
            if (coTonChan)
            {
                string khoaLot = DG_TonKhoBTP_v02.Database.Kho.TonKho.TonKhoCoDau.LayKhoaLot(lot.MaBin);
                coTonChan = DG_TonKhoBTP_v02.Database.Kho.TonKho.TonKhoCoDau.DocNhomTonChan(conn, tran, sanPhamId)
                    .Any(n => n.Lot == khoaLot && n.ChieuDai == cuon.TongChieuDai && n.Ton.HasValue && n.Ton.Value > 0);
            }

            var tem = new List<NhapKhoTonDauTem>();
            var daDung = new HashSet<int>();
            var lichSu = BangTonDau(conn, tran, @"
                SELECT RawQr, TrangThai, TonCuonLe_ID FROM B3QrSuDung
                WHERE instr(RawQr,@PrefixQr)=1 AND instr(RawQr,@PrefixTem)>0",
                P("@PrefixQr", prefixQr), P("@PrefixTem", ";" + prefixTem));
            foreach (DataRow row in lichSu.Rows)
            {
                string raw = ChuoiTonDau(row, "RawQr");
                string[] fields = raw.Split(';');
                if (fields.Length != 4 || !fields[3].StartsWith(prefixTem, StringComparison.Ordinal)
                    || !int.TryParse(fields[3].Substring(prefixTem.Length), NumberStyles.None, CultureInfo.InvariantCulture, out int thuTu)
                    || thuTu <= 0 || fields[3] != prefixTem + thuTu.ToString("D2", CultureInfo.InvariantCulture))
                    continue;

                daDung.Add(thuTu);
                if (ChuoiTonDau(row, "TrangThai") == "DA_CHUYEN_LE" && row["TonCuonLe_ID"] != DBNull.Value)
                    tem.Add(DocTemLeTonDau(conn, tran, raw, thuTu, sanPhamId, tonLeId: Convert.ToInt64(row["TonCuonLe_ID"])));
                else
                    tem.Add(new NhapKhoTonDauTem { RawQr = raw, SoThuTu = thuTu, TrangThai = "Đã lấy nguyên" });
            }

            for (int i = 0; i < cuon.SoCuon; i++)
            {
                int thuTu = i + 1;
                if (daDung.Contains(thuTu)) continue;
                tem.Add(new NhapKhoTonDauTem
                {
                    RawQr = prefixQr + cuon.TongChieuDai.ToString(CultureInfo.InvariantCulture) + ";"
                        + prefixTem + thuTu.ToString("D2", CultureInfo.InvariantCulture),
                    SoThuTu = thuTu,
                    ChieuDai = cuon.TongChieuDai,
                    CoTheIn = coTonChan,
                    TrangThai = maMoHo ? "Mã khớp nhiều sản phẩm" : coTonChan ? "Cuộn chẵn" : "Không còn tồn cuộn chẵn"
                });
            }
            return tem.OrderBy(x => x.SoThuTu).ToList();
        }

        private static NhapKhoTonDauTem DocTemLeTonDau(SQLiteConnection conn, SQLiteTransaction tran, string raw,
            int thuTu, long sanPhamId, long? cuonId = null, long? tonLeId = null)
        {
            var tem = new NhapKhoTonDauTem { RawQr = raw, SoThuTu = thuTu, LaCuonLe = true, TrangThai = "Nguồn cuộn lẻ không hợp lệ" };
            var rows = BangTonDau(conn, tran, @"
                SELECT tl.SoDau, tl.SoCuoi, tl.TrangThai, cd.TTLo_ID, lo.KichThuoc
                FROM TonCuonLe tl JOIN TTCuonDay cd ON cd.id=tl.TTCuonDay_ID
                JOIN TTNhapKhoTP nk ON nk.id=cd.ThongTinNhapKho_ID AND nk.TTThanhPham_ID=tl.TTThanhPham_ID
                JOIN TTThanhPham tp ON tp.id=nk.TTThanhPham_ID
                LEFT JOIN TTLo lo ON lo.id=cd.TTLo_ID
                WHERE tl.MaCuon=@RawQr AND tp.NhapKho=1 AND tp.Temp=0 AND tp.DanhSachSP_ID=@SpId
                  AND ((cd.SoDau IS NULL)=(cd.SoCuoi IS NULL))
                  AND (@CuonId IS NULL OR cd.id=@CuonId) AND (@TonLeId IS NULL OR tl.id=@TonLeId)",
                P("@RawQr", raw), P("@SpId", sanPhamId), P("@CuonId", cuonId), P("@TonLeId", tonLeId));
            if (rows.Rows.Count != 1) return tem;

            DataRow row = rows.Rows[0];
            tem.SoDau = SoTonDau(row, "SoDau");
            tem.SoCuoi = SoTonDau(row, "SoCuoi");
            tem.TTLoId = SoTonDau(row, "TTLo_ID");
            tem.KichThuocLo = ChuoiTonDau(row, "KichThuoc");
            if (!tem.SoDau.HasValue || !tem.SoCuoi.HasValue || tem.SoDau < 0 || tem.SoCuoi < 0) return tem;
            tem.ChieuDai = Math.Abs(tem.SoDau.Value - tem.SoCuoi.Value);
            string trangThai = ChuoiTonDau(row, "TrangThai");
            tem.CoTheIn = trangThai == "ACTIVE" && tem.ChieuDai > 0;
            if (tem.CoTheIn) tem.TrangThai = "Cuộn lẻ còn " + tem.ChieuDai + " m";
            else if (trangThai == "HET" && tem.ChieuDai == 0) tem.TrangThai = "Đã hết dây";
            return tem;
        }

        private static string TienToTemTonDau(long ttThanhPhamId)
            => "TD" + ttThanhPhamId.ToString(CultureInfo.InvariantCulture) + "-";

        // B2 giữ chỗ theo chiều dài một cuộn. Tồn ở quy cách khác không bù được cho phần bị sửa hoặc xóa.
        private static void KiemTraQuyCachTonDauSauThayDoi(SQLiteConnection conn, SQLiteTransaction tran, long ttThanhPhamId, int chieuDai)
        {
            if (!TableExists(conn, tran, "KeHoachHangQuyCachCuonChan")) return;
            long datTruoc = Convert.ToInt64(GiaTriTonDau(conn, tran, @"
                SELECT COALESCE(SUM(
                    MAX(0,IFNULL(qc.SoLuongCuonCanLay,0)-COALESCE((SELECT SUM(ls.SoLuong) FROM LichSuLayCuon ls
                        WHERE ls.QuyCachCuonChan_ID=qc.id),0))
                    + (SELECT COUNT(*) FROM KeHoachCatNhom n
                       WHERE n.QuyCachCuonChan_ID=qc.id AND n.TonCuonLe_ID IS NULL
                         AND EXISTS (SELECT 1 FROM KeHoachCatChiTiet ct LEFT JOIN LichSuCat lc ON lc.KeHoachCatChiTiet_ID=ct.id
                                     WHERE ct.KeHoachCatNhom_ID=n.id AND lc.id IS NULL))
                    ),0)
                FROM KeHoachHangQuyCachCuonChan qc JOIN KeHoachHang kh ON kh.id=qc.KeHoachHang_ID
                JOIN KeHoach k ON k.id=kh.KeHoach_ID
                JOIN TTThanhPham tp ON tp.DanhSachSP_ID=kh.DanhSachMaSP_ID
                WHERE tp.id=@TpId AND k.TrangThai='ACTIVE' AND qc.ChieuDai1Cuon=@ChieuDai",
                P("@TpId", ttThanhPhamId), P("@ChieuDai", chieuDai)));
            if (datTruoc <= 0) return;

            // Tồn còn lại của (sản phẩm, quy cách) theo quy tắc tồn có dấu dùng chung (spec kiểm kê 2026-12-17 mục 6.2):
            // tổng các nhóm Lot, phiếu KIEM_KE âm làm giảm tồn, không kẹp 0 từng nguồn.
            long sanPhamId = Convert.ToInt64(GiaTriTonDau(conn, tran,
                "SELECT DanhSachSP_ID FROM TTThanhPham WHERE id=@TpId", P("@TpId", ttThanhPhamId)));
            var poolTheoQuyCach = DG_TonKhoBTP_v02.Database.Kho.TonKho.TonKhoCoDau.TinhPoolTheoQuyCach(
                DG_TonKhoBTP_v02.Database.Kho.TonKho.TonKhoCoDau.DocNhomTonChan(conn, tran, sanPhamId));
            long conLai = poolTheoQuyCach.TryGetValue((sanPhamId, (long)chieuDai), out var pool) ? pool.ThucTe : 0L;
            if (conLai < datTruoc)
                throw new InvalidOperationException($"Tồn cuộn chẵn quy cách {chieuDai} m còn {conLai} cuộn, kế hoạch đang giữ {datTruoc} cuộn.");
        }

        private static bool LaPhieuTonDau(SQLiteConnection conn, SQLiteTransaction? tran, long idNhapKho, out bool coQrDaDung)
        {
            coQrDaDung = false;
            // Phiếu KIEM_KE gắn cùng LOT không phải phiếu tồn đầu và không tính vào điều kiện "đúng một phiếu".
            var rows = BangTonDau(conn, tran, @"
                SELECT tp.id, tp.MaBin,
                       (SELECT COUNT(*) FROM TTNhapKhoTP f WHERE f.TTThanhPham_ID=tp.id AND f.LoaiNhapKho<>'KIEM_KE') AS SoPhieu,
                       (SELECT COUNT(*) FROM TTCuonDay cd WHERE cd.ThongTinNhapKho_ID=nk.id) AS SoDong,
                       EXISTS(SELECT 1 FROM TTCuonDay cd WHERE cd.ThongTinNhapKho_ID=nk.id AND cd.TTCuonDay_CD_ID IS NULL) AS NguonHopLe
                FROM TTNhapKhoTP nk JOIN TTThanhPham tp ON tp.id=nk.TTThanhPham_ID
                WHERE nk.id=@Id AND nk.LoaiNhapKho<>'KIEM_KE' AND tp.GhiChu=@GhiChu AND tp.NhapKho=1 AND tp.Temp=0",
                P("@Id", idNhapKho), P("@GhiChu", GhiChuNguonTonDau));
            if (rows.Rows.Count == 0) return false;
            DataRow row = rows.Rows[0];
            if (SoTonDau(row, "SoPhieu") != 1 || SoTonDau(row, "SoDong") != 1 || SoTonDau(row, "NguonHopLe") != 1)
                throw new InvalidOperationException("Phiếu tồn đầu không có đúng một dòng nguồn hợp lệ.");

            // Tem của LOT này có thể đã được B3 hạch toán vào dòng FIFO của một LOT khác.
            coQrDaDung = TableExists(conn, tran, "B3QrSuDung") && GiaTriTonDau(conn, tran, @"
                SELECT 1 FROM B3QrSuDung WHERE RawQr=@MaBin
                    OR (instr(RawQr,'cuontp;')=1 AND instr(RawQr,@TienToTem)>0) LIMIT 1",
                P("@MaBin", ChuoiTonDau(row, "MaBin")), P("@TienToTem", ";" + TienToTemTonDau(Convert.ToInt64(row["id"])))) != null;
            return true;
        }

        private static void XoaNguonTonDauChuaDung(SQLiteConnection conn, SQLiteTransaction tran, long ttThanhPhamId)
        {
            // LOT còn phiếu nhập khác (ví dụ phiếu KIEM_KE khác quy cách) thì không xóa nguồn: kiểm tra trực tiếp,
            // không dựa vào việc database có khai báo khóa ngoại TTNhapKhoTP → TTThanhPham hay không.
            if (GiaTriTonDau(conn, tran, "SELECT 1 FROM TTNhapKhoTP WHERE TTThanhPham_ID=@Id LIMIT 1", P("@Id", ttThanhPhamId)) != null)
                throw new InvalidOperationException("Không thể xóa nguồn tồn đầu vì LOT còn phiếu nhập khác (phiếu điều chỉnh kiểm kê). "
                    + "Muốn thay đổi tồn, hãy lập phiếu điều chỉnh mới.");

            // Đã gỡ phiếu và chi tiết. Kiểm tra cả khóa ngoại và liên kết mà sản xuất tra theo cột dữ liệu.
            var refs = BangTonDau(conn, tran, @"
                SELECT m.name AS Bang, f.""from"" AS Cot, COALESCE(NULLIF(f.""to"",''),'id') AS CotNguon
                FROM sqlite_master m JOIN pragma_foreign_key_list(m.name) f
                WHERE m.type='table' AND f.""table""='TTThanhPham' COLLATE NOCASE
                UNION
                SELECT 'TTNVL', name, 'MaBin' FROM pragma_table_info('TTNVL') WHERE name='BinNVL' COLLATE NOCASE
                UNION
                SELECT 'TTThanhPham', name, 'id' FROM pragma_table_info('TTThanhPham') WHERE name='LastEdit_id' COLLATE NOCASE");
            foreach (DataRow row in refs.Rows)
            {
                string bang = TenSqlTonDau(ChuoiTonDau(row, "Bang"));
                string cot = TenSqlTonDau(ChuoiTonDau(row, "Cot"));
                string cotNguon = TenSqlTonDau(ChuoiTonDau(row, "CotNguon"));
                if (GiaTriTonDau(conn, tran, $@"SELECT 1 FROM {bang} r JOIN TTThanhPham tp
                    ON tp.{cotNguon}=r.{cot} WHERE tp.id=@Id LIMIT 1", P("@Id", ttThanhPhamId)) != null)
                    throw new InvalidOperationException("Không thể xóa nguồn tồn đầu vì dữ liệu còn được nghiệp vụ khác sử dụng.");
            }

            using var cmd = new SQLiteCommand("DELETE FROM TTThanhPham WHERE id=@Id AND GhiChu=@GhiChu", conn, tran);
            cmd.Parameters.AddRange(new[] { P("@Id", ttThanhPhamId), P("@GhiChu", GhiChuNguonTonDau) });
            if (cmd.ExecuteNonQuery() != 1) throw new InvalidOperationException("Không xóa được nguồn tồn đầu.");
        }

        private static string TenSqlTonDau(string name) => "\"" + name.Replace("\"", "\"\"") + "\"";

        private static SQLiteParameter P(string name, object? value) => new SQLiteParameter(name, value ?? DBNull.Value);

        private static object? GiaTriTonDau(SQLiteConnection conn, SQLiteTransaction? tran, string sql, params SQLiteParameter[] parameters)
        {
            using var cmd = new SQLiteCommand(sql, conn, tran);
            cmd.Parameters.AddRange(parameters);
            return cmd.ExecuteScalar();
        }

        private static DataTable BangTonDau(SQLiteConnection conn, SQLiteTransaction? tran, string sql, params SQLiteParameter[] parameters)
        {
            using var cmd = new SQLiteCommand(sql, conn, tran);
            cmd.Parameters.AddRange(parameters);
            using var adapter = new SQLiteDataAdapter(cmd);
            var rows = new DataTable();
            adapter.Fill(rows);
            return rows;
        }

        private static string ChuoiTonDau(DataRow row, string column) => Convert.ToString(row[column]) ?? string.Empty;
        private static int? SoTonDau(DataRow row, string column) => row[column] == DBNull.Value ? (int?)null : Convert.ToInt32(row[column]);
    }
}
