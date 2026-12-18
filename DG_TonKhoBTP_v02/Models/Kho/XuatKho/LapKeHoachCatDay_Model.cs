using System;
using System.Collections.Generic;
using System.Linq;

namespace DG_TonKhoBTP_v02.Models.Kho.XuatKho
{
    internal enum LapKeHoachCatDay_SearchType
    {
        ChieuDai = 0,
        Lot = 1,
        TenSanPham = 2,
        KhachHang = 3,
        TatCa = 4,
        KetHop = 5
    }

    internal enum LapKeHoachCatDay_LoaiDong
    {
        CuonChan = 0,
        CuonLe = 1
    }

    internal static class LapKeHoachCatDay_TrangThai
    {
        public const string ChuaLuu = "Chưa lưu";
        public const string ChuaThucHien = "Chưa thực hiện";
        public const string DangThucHien = "Đang thực hiện";
        public const string HoanThanh = "Hoàn thành";
        public const string HetTon = "Hết tồn";
        public const string DaThucHien = "Đã thực hiện";
    }

    internal sealed class LapKeHoachCatDay_KeHoachHeader
    {
        public long? UsersId { get; set; }
        public string NguoiCat { get; set; } = string.Empty;
        public long Id { get; set; }
        public string MaKeHoach { get; set; } = string.Empty;
        public string NgayKeHoach { get; set; } = string.Empty;
        public string TrangThai { get; set; } = "ACTIVE";
        public string NguoiNhan { get; set; } = string.Empty;
        public string GhiChu { get; set; } = string.Empty;
        public string NguoiTao { get; set; } = string.Empty;
    }

    // Mot dong hien thi trong cua so xem tien do, doc truc tiep tu lich su B3.
    internal sealed class LapKeHoachCatDay_ChiTietThucHien
    {
        public int ChieuDai { get; set; }
        public int SoLuong { get; set; }
        public string TrangThai { get; set; } = string.Empty;
        public string MaNhomCuon { get; set; } = string.Empty;
        public string GhiChu { get; set; } = string.Empty;
        public string ThoiGian { get; set; } = string.Empty;
        public string NguoiThucHien { get; set; } = string.Empty;
    }

    internal sealed class LapKeHoachCatDay_ChiTietCat
    {
        public long? Id { get; set; }
        public long? KeHoachCatNhom_ID { get; set; }
        public int ChieuDai { get; set; }
        public bool DaThucHien { get; set; }
        public bool DaXuat { get; set; }
        public bool LienKetHopLe { get; set; } = true;
        /// <summary>Lịch sử cắt (LichSuCat) của đoạn đã thực hiện; null khi chưa cắt. Dùng tra kết quả kiểm kê hiệu lực.</summary>
        public long? LichSuCat_ID { get; set; }

        public LapKeHoachCatDay_ChiTietCat Clone()
        {
            return new LapKeHoachCatDay_ChiTietCat
            {
                Id = Id,
                KeHoachCatNhom_ID = KeHoachCatNhom_ID,
                ChieuDai = ChieuDai,
                DaThucHien = DaThucHien, DaXuat = DaXuat, LienKetHopLe = LienKetHopLe,
                LichSuCat_ID = LichSuCat_ID
            };
        }
    }

    /// <summary>
    /// Một nhóm cắt = một cuộn vật lý.
    /// TonCuonLe_ID = null: nhóm chưa bắt đầu, B3 sẽ chọn một cuộn chẵn thực tế.
    /// TonCuonLe_ID != null: nhóm đã gắn với đúng cuộn lẻ đó.
    /// </summary>
    internal sealed class LapKeHoachCatDay_NhomCat
    {
        public long? Id { get; set; }
        public long? TonCuonLe_ID { get; set; }
        public long? QuyCachCuonChan_ID { get; set; }
        public List<LapKeHoachCatDay_ChiTietCat> ChiTiet { get; set; } = new List<LapKeHoachCatDay_ChiTietCat>();

        public bool CoThucHien => ChiTiet.Any(x => x.DaThucHien);
        public bool HoanThanh => ChiTiet.Count > 0 && ChiTiet.All(x => x.DaThucHien);
        public int TongChuaThucHien => ChiTiet.Where(x => !x.DaThucHien).Sum(x => x.ChieuDai);

        public LapKeHoachCatDay_NhomCat Clone()
        {
            return new LapKeHoachCatDay_NhomCat
            {
                Id = Id,
                TonCuonLe_ID = TonCuonLe_ID,
                QuyCachCuonChan_ID = QuyCachCuonChan_ID,
                ChiTiet = ChiTiet.Select(x => x.Clone()).ToList()
            };
        }
    }

    internal sealed class LapKeHoachCatDay_GridRow
    {
        public string RowKey { get; set; } = string.Empty;
        public LapKeHoachCatDay_LoaiDong LoaiDong { get; set; }

        public long DanhSachMaSP_ID { get; set; }
        public long? KeHoachHang_ID { get; set; }
        public long? QuyCachCuonChan_ID { get; set; }
        public long? TonCuonLe_ID { get; set; }
        public long? TTThanhPham_IDNguon { get; set; }
        public long? TTCuonDay_IDNguon { get; set; }

        public string TenSP { get; set; } = string.Empty;
        public string MaNguon { get; set; } = string.Empty;

        /// <summary>Cuộn chẵn: số cuộn. Cuộn lẻ: chiều dài còn thực tế.</summary>
        public int TonThucTe { get; set; }

        /// <summary>Reservation của các kế hoạch khác. Cuộn chẵn: cuộn; cuộn lẻ: chiều dài.</summary>
        public int DatTruoc { get; set; }

        /// <summary>Khả dụng = max(0, thực tế − đặt trước); nhóm mâu thuẫn chuyển lẻ không có khả dụng.</summary>
        public int TonKhaDung => CoMauThuan ? 0 : Math.Max(0, TonThucTe - DatTruoc);

        /// <summary>
        /// Cuộn chẵn: số cuộn đặt trước không được tồn dương đáp ứng (TonKhoCoDau.TinhKhaDung);
        /// pool có nhóm mâu thuẫn chuyển lẻ thì toàn bộ đặt trước là thiếu (khớp B5). Cuộn lẻ luôn 0.
        /// </summary>
        public int Thieu => LoaiDong == LapKeHoachCatDay_LoaiDong.CuonChan
            ? (int)DG_TonKhoBTP_v02.Database.Kho.TonKho.TonKhoCoDau.TinhKhaDung(TonThucTe, DatTruoc, CoMauThuan).Thieu
            : 0;

        /// <summary>Pool cuộn chẵn có nhóm Lot tồn thô âm (cảnh báo, không tự điều chỉnh).</summary>
        public bool CanhBaoTonAm { get; set; }

        /// <summary>Pool cuộn chẵn có nhóm mâu thuẫn chuyển lẻ: không công bố số của nhóm đó, khả dụng 0.</summary>
        public bool CoMauThuan { get; set; }

        /// <summary>Nội dung cảnh báo tồn của pool (tồn âm, mâu thuẫn, nguồn thường âm).</summary>
        public string CanhBaoTon { get; set; } = string.Empty;

        /// <summary>
        /// Cam kết cuộn chẵn đã lưu của chính kế hoạch đang sửa (lấy nguyên còn lại + nhóm cắt chưa xong).
        /// Thay đổi không vượt số này không làm tăng cam kết nên không bị chặn vì thiếu tồn.
        /// </summary>
        public int CamKetDaLuu { get; set; }

        /// <summary>Yêu cầu mới không vượt cam kết đã lưu (sửa giảm kế hoạch đang thiếu).</summary>
        public bool KhongTangCamKet(int yeuCau) => DaTonTaiTrongDB && yeuCau <= CamKetDaLuu;

        /// <summary>
        /// Giá trị hiển thị cột Chiều dài 1 cuộn.
        /// Cuộn chẵn: chiều dài chuẩn. Cuộn lẻ: chiều dài còn hiện tại.
        /// </summary>
        public int ChieuDai1Cuon { get; set; }

        /// <summary>Chiều dài chuẩn của cuộn chẵn dùng snapshot KeHoachHang.</summary>
        public int? ChieuDaiChuanKeHoach { get; set; }

        public int? SoDau { get; set; }
        public int? SoCuoi { get; set; }

        /// <summary>Tổng số cuộn nguyên theo kế hoạch (không phải số còn lại).</summary>
        public int SoLuongCanLay { get; set; }
        public int SoLuongDaLay { get; set; }
        public int SoLuongDaXuat { get; set; }
        public bool TienDoHopLe { get; set; } = true;
        public int SoKienYeuCau { get; set; }
        public int SoKienDaThucHien { get; set; }
        public int SoKienDaXuat { get; set; }
        /// <summary>
        /// Kiện đã thực hiện, chưa xuất kho nhưng kết quả kiểm kê hiệu lực = 0 (spec kiểm kê 6.4 mục 7).
        /// Không tính vào phần "Chờ"; chưa có kết quả kiểm kê thì 0 (hành vi cũ).
        /// </summary>
        public int SoKienThieu { get; set; }
        public string TienDoHienThi => !DaTonTaiTrongDB ? "" :
            $"B3 {SoKienDaThucHien}/{SoKienYeuCau} · B4 {SoKienDaXuat}/{SoKienYeuCau} · Chờ {Math.Max(0, SoKienDaThucHien-SoKienDaXuat-SoKienThieu)}"
            + (SoKienThieu > 0 ? $" · Thiếu {SoKienThieu}" : "");

        /// <summary>
        /// Chỉ chứa phần chưa thực hiện có thể sửa trực tiếp ở cell Chiều dài cắt.
        /// Với cuộn chẵn, chuỗi này đại diện đúng một KeHoachCatNhom.
        /// Với cuộn lẻ, tất cả đoạn chưa thực hiện của cuộn được gom để người dùng sửa.
        /// </summary>
        public string ChuoiChieuDaiCat { get; set; } = string.Empty;

        /// <summary>Các nhóm cắt nhiều cuộn chẵn được chỉnh trong Frm_CatLeCuonChan.</summary>
        public List<LapKeHoachCatDay_NhomCat> NhomCatPopup { get; set; } = new List<LapKeHoachCatDay_NhomCat>();

        /// <summary>Tất cả nhóm đã lưu của dòng, dùng để bảo toàn lịch sử B3 khi update.</summary>
        public List<LapKeHoachCatDay_NhomCat> NhomCatDaLuu { get; set; } = new List<LapKeHoachCatDay_NhomCat>();

        /// <summary>
        /// Lịch sử nguồn cuộn chẵn đã chuyển sang TonCuonLe.
        /// Chỉ phục vụ hiển thị; không được đưa các nhóm này vào phần ghi kế hoạch cuộn chẵn
        /// hoặc tính giữ chỗ một cuộn chẵn lần thứ hai.
        /// </summary>
        public List<LapKeHoachCatDay_NhomCat> NhomCatNguonDaChuyenLe { get; set; } = new List<LapKeHoachCatDay_NhomCat>();

        /// <summary>Cảnh báo tồn kho, độc lập với trạng thái tiến độ thực hiện.</summary>
        public bool CanhBaoHetTon { get; set; }

        public bool DaTonTaiTrongDB { get; set; }
        public string TrangThai { get; set; } = LapKeHoachCatDay_TrangThai.ChuaLuu;
        public bool CanEdit { get; set; } = true;
        public bool CanDelete { get; set; }

        public bool CoThucHienB3 => SoLuongDaLay > 0 || NhomCatDaLuu.Any(x => x.CoThucHien)
            || NhomCatNguonDaChuyenLe.Any(x => x.CoThucHien);
        public bool HoanThanh => string.Equals(TrangThai, LapKeHoachCatDay_TrangThai.HoanThanh, StringComparison.Ordinal);

        public List<int> LayCacDoanDaThucHien()
        {
            return NhomCatDaLuu
                .SelectMany(x => x.ChiTiet)
                .Where(x => x.DaThucHien)
                .Select(x => x.ChieuDai)
                .ToList();
        }

        public string TaoChuoiHienThiChieuDaiCat()
        {
            var daThucHien = LayCacDoanDaThucHien();
            var parts = new List<string>();

            if (daThucHien.Count > 0)
                parts.AddRange(daThucHien.Select(x => x + " (Đã thực hiện)"));

            // Hiện lịch sử nguồn đã chuyển lẻ ngay cả khi nhóm này hiện được thực hiện tiếp
            // trên một dòng cuộn lẻ riêng. Chỉ trình bày đoạn ĐÃ cắt, không sao chép đặt trước.
            if (LoaiDong == LapKeHoachCatDay_LoaiDong.CuonChan)
            {
                parts.AddRange(NhomCatNguonDaChuyenLe
                    .SelectMany(x => x.ChiTiet)
                    .Where(x => x.DaThucHien)
                    .Select(x => x.ChieuDai + " (Đã chuyển lẻ)"));
            }

            if (!string.IsNullOrWhiteSpace(ChuoiChieuDaiCat))
                parts.AddRange(ChuoiChieuDaiCat.Split(new[] { ';' }, StringSplitOptions.RemoveEmptyEntries));

            return string.Join("; ", parts);
        }
    }

    internal sealed class LapKeHoachCatDay_KeHoachContext
    {
        public long? ExecutionRevision { get; set; }
        public bool TonTai { get; set; }
        public bool CoLichSuSaiQuyCach { get; set; }
        public int SoKienYeuCau { get; set; }
        public int SoKienDaThucHien => Rows.Sum(r => r.SoKienDaThucHien);
        public int SoKienDaXuat => Rows.Sum(r => r.SoKienDaXuat);
        public bool HoanThanh => Header != null && Header.TrangThai == "ACTIVE" && SoKienYeuCau > 0 &&
            !CoLichSuSaiQuyCach && Rows.All(r => r.TienDoHopLe) && Rows.Sum(r => r.SoKienYeuCau) == SoKienYeuCau &&
            SoKienDaThucHien == SoKienYeuCau && SoKienDaXuat == SoKienYeuCau;
        public string TienDoHienThi => $"B3 {SoKienDaThucHien}/{SoKienYeuCau} · B4 {SoKienDaXuat}/{SoKienYeuCau} · " +
            (HoanThanh ? "Hoàn thành" : Header?.TrangThai == "HUY" ? "Đã hủy" : "Chưa hoàn thành");
        public LapKeHoachCatDay_KeHoachHeader Header { get; set; }
        public List<LapKeHoachCatDay_GridRow> Rows { get; set; } = new List<LapKeHoachCatDay_GridRow>();
    }

    internal sealed class LapKeHoachCatDay_SearchCriteria
    {
        public LapKeHoachCatDay_SearchType SearchType { get; set; }
        public string SearchValue { get; set; } = string.Empty;
        // Cac dieu kien co hieu luc duoc ket hop bang AND.
        // Khach hang chua duoc su dung trong B2.
        public string TenSanPham { get; set; } = string.Empty;
        public string Lot { get; set; } = string.Empty;
        public int? ChieuDaiToiThieu { get; set; }
        public long? KeHoach_IDDangSua { get; set; }
    }

    internal sealed class LapKeHoachCatDay_SaveRequest
    {
        public string NguoiCat { get; set; } = string.Empty;
        public long? KeHoach_IDDuKien { get; set; }
        public string MaKeHoach { get; set; } = string.Empty;
        public string NguoiNhan { get; set; } = string.Empty;
        public string GhiChu { get; set; } = string.Empty;
        public string NguoiTao { get; set; } = string.Empty;
        public LapKeHoachCatDay_GridRow Row { get; set; }
    }

    // Luu mot ke hoach tron ven trong mot transaction, khong luu tung dong.
    internal sealed class LapKeHoachCatDay_BatchSaveRequest
    {
        public long? ExpectedExecutionRevision { get; set; }
        public string NguoiCat { get; set; } = string.Empty;
        public long? KeHoach_IDDuKien { get; set; }
        public string MaKeHoach { get; set; } = string.Empty;
        public string NguoiNhan { get; set; } = string.Empty;
        public string GhiChu { get; set; } = string.Empty;
        public string NguoiTao { get; set; } = string.Empty;
        public List<LapKeHoachCatDay_GridRow> DongCanLuu { get; set; } = new List<LapKeHoachCatDay_GridRow>();
        public List<LapKeHoachCatDay_GridRow> DongCanXoa { get; set; } = new List<LapKeHoachCatDay_GridRow>();
    }

    internal sealed class LapKeHoachCatDay_SaveResult
    {
        public bool ThanhCong { get; set; }
        public bool TaoMoiKeHoach { get; set; }
        public bool DuLieuDaCu { get; set; }
        public long KeHoach_ID { get; set; }
        public string Loi { get; set; } = string.Empty;
    }

    internal sealed class LapKeHoachCatDay_DeletePreview
    {
        public bool CoTheXoa { get; set; }
        public bool CoThucHienMotPhan { get; set; }
        public bool SeXoaCaKeHoach { get; set; }
        public string Loi { get; set; } = string.Empty;
    }

    internal sealed class LapKeHoachCatDay_DeleteRequest
    {
        public long KeHoach_ID { get; set; }
        public LapKeHoachCatDay_GridRow Row { get; set; }
    }

    internal sealed class LapKeHoachCatDay_DeleteResult
    {
        public bool ThanhCong { get; set; }
        public bool DaXoaKeHoach { get; set; }
        public string Loi { get; set; } = string.Empty;
    }

    internal static class LapKeHoachCatDay_ChieuDaiParser
    {
        /// <summary>
        /// Chỉ chuẩn hóa khoảng trắng và dấu ';' cuối. Không tự bỏ token sai.
        /// </summary>
        public static bool TryNormalize(
            string input,
            out string normalized,
            out List<int> values,
            out string invalidValue,
            out bool syntaxError)
        {
            normalized = string.Empty;
            values = new List<int>();
            invalidValue = string.Empty;
            syntaxError = false;

            if (string.IsNullOrWhiteSpace(input))
                return true;

            string compact = new string(input.Where(c => !char.IsWhiteSpace(c)).ToArray());
            compact = compact.TrimEnd(';');

            if (compact.Length == 0)
                return true;

            string[] tokens = compact.Split(';');
            foreach (string token in tokens)
            {
                if (string.IsNullOrWhiteSpace(token))
                {
                    syntaxError = true;
                    return false;
                }

                if (!int.TryParse(token, out int value) || value <= 0)
                {
                    invalidValue = token;
                    return false;
                }

                values.Add(value);
            }

            normalized = string.Join(";", values);
            return true;
        }

        public static string TaoThongBaoLoi(string invalidValue, bool syntaxError)
        {
            if (syntaxError)
                return "Cú pháp chiều dài cắt không hợp lệ";

            if (int.TryParse(invalidValue, out int numericValue) && numericValue <= 0)
                return "Chiều dài cắt phải là số nguyên lớn hơn 0.";

            return "Giá trị " + invalidValue + " không hợp lệ";
        }
    }
}
