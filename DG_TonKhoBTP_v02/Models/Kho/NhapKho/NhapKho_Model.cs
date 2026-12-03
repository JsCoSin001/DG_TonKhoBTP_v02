using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace DG_TonKhoBTP_v02.Models
{
    public class ThongTinCuonDay
    {
        /// <summary>
        /// PK của TTCuonDay. Chỉ có giá trị khi dữ liệu đại diện cho chi tiết nhập kho đã tồn tại.
        /// Được giữ nguyên xuyên suốt luồng Edit để UPDATE in-place và bảo toàn liên kết downstream.
        /// </summary>
        public long? TTCuonDay_ID { get; set; } = null;

        /// <summary>FK tới TTCuonDay_CD.id. Null nếu chưa có nguồn sản xuất hoặc là phiếu tồn đầu.</summary>
        public long? TTCuonDay_CD_ID { get; set; } = null;

        public bool LaTonDau { get; set; }

        /// <summary>
        /// Được caller nạp từ DB trước khi mở Frm_DLCuon. Frm_DLCuon không tự truy vấn DB.
        /// Khi true, luồng NhapKhoEdit chỉ cho sửa GhiChu và không cho xoá dòng.
        /// </summary>
        public bool CoLichSuDownstream { get; set; } = false;

        public int? TTLo_ID { get; set; } = null;
        public string KichThuocLo { get; set; } = string.Empty;
        public bool TTLoHopLe { get; set; } = true;
        public int SoCuon { get; set; }
        public int TongChieuDai { get; set; }
        public int? SoDau { get; set; }
        public int? soCuoi { get; set; }
        public string Ghichu { get; set; }
    }




    /// <summary>
    /// Một dòng nguồn còn lại dùng cho chức năng nhập kho thành phẩm theo ngày.
    /// Một dòng tương ứng một TTCuonDay_CD còn số lượng chưa nhập kho.
    /// </summary>
    public sealed class NhapKhoTheoNgayDong
    {
        public long TTThanhPham_ID { get; set; }
        public string Ngay { get; set; } = string.Empty;
        public string Ca { get; set; } = string.Empty;
        public string May { get; set; } = string.Empty;
        public string MaBin { get; set; } = string.Empty;
        public string MaSP { get; set; } = string.Empty;
        public string TenSP { get; set; } = string.Empty;
        public double ChieuDaiSauSnapshot { get; set; }
        public long TTCuonDay_CD_ID { get; set; }
        public int? TTLo_ID { get; set; }
        public string KichThuocLo { get; set; } = string.Empty;
        public bool TTLoHopLe { get; set; } = true;
        public int SoLuongCon { get; set; }
        public int ChieuDai1Cuon { get; set; }
        public int? SoDau { get; set; }
        public int? SoCuoi { get; set; }
        public string GhiChu { get; set; } = string.Empty;
    }

    public sealed class NhapKhoTheoNgaySearchResult
    {
        public List<NhapKhoTheoNgayDong> Items { get; set; } = new List<NhapKhoTheoNgayDong>();
        public List<string> MaBinBatThuong { get; set; } = new List<string>();
    }

    public sealed class CongDoanComboItem
    {
        public int Id { get; set; }
        public string TenCongDoan { get; set; } = string.Empty;
    }

    public sealed class NhapKhoXuLyItem
    {
        public DataGridViewRow Row { get; set; }
        public int SttDong { get; set; }
        public NhapKhoNVL_Dong Input { get; set; }
    }

    public sealed class NhapKhoNVL_Dong
    {
        public long? TTThanhPhamId { get; set; }
        public long? DanhSachSPId { get; set; }
        public int CongDoanId { get; set; }
        public string Ten { get; set; } = string.Empty;
        public string TenKhongDau { get; set; } = string.Empty;
        public string MaSP { get; set; } = string.Empty;
        public double KhoiLuong { get; set; }
        public double ChieuDai { get; set; }
        public string MaBin { get; set; } = string.Empty;
        public string GhiChu { get; set; } = string.Empty;
    }

    public sealed class NhapKhoNVL_SanPham
    {
        public long Id { get; set; }
        public string Ten { get; set; } = string.Empty;
        public string TenKhongDau { get; set; } = string.Empty;
        public string Ma { get; set; } = string.Empty;
    }

    public sealed class NhapKhoXuLyResult
    {
        public DataGridViewRow Row { get; set; }
        public int SttDong { get; set; }
        public NhapKhoNVL_Dong Output { get; set; }
        public Exception Error { get; set; }

        public bool ThanhCong => Error == null;
    }



    /// <summary>
    /// Trạng thái một dòng nguồn TTCuonDay_CD khi sửa dữ liệu nguồn nhập kho.
    /// Được NhapKho_DB sử dụng để kiểm tra số lượng đã nhập và khóa các trường kỹ thuật khi cần.
    /// </summary>
    internal sealed class SourceEditState
    {
        public long Id { get; set; }
        public long CongDoanId { get; set; }
        public int SoCuon { get; set; }
        public int TongChieuDai { get; set; }
        public int? SoDau { get; set; }
        public int? SoCuoi { get; set; }
        public int? TTLoId { get; set; }
        public int SoCuonDaNhap { get; set; }
    }

    /// <summary>
    /// Snapshot trạng thái TTCuonDay khi Edit B1.
    /// Dùng để quyết định dòng còn được sửa nghiệp vụ hay chỉ được sửa GhiChu.
    /// </summary>
    internal sealed class TTCuonDayEditState
    {
        public long Id { get; set; }
        public long? SourceId { get; set; }
        public int SoCuon { get; set; }
        public int ChieuDai1Cuon { get; set; }
        public int? SoDau { get; set; }
        public int? SoCuoi { get; set; }
        public int? TTLoId { get; set; }
        public string GhiChu { get; set; } = string.Empty;
        public bool CoLichSuCatDay { get; set; }
        public bool CoTTXuatKho { get; set; }
        public bool CoLichSuLayCuon { get; set; }
        public bool CoKeHoachCatMoi { get; set; }
        public bool CoLichSuCatMoi { get; set; }

        public bool CoLichSuDownstream =>
            CoLichSuCatDay
            || CoTTXuatKho
            || CoLichSuLayCuon
            || CoKeHoachCatMoi
            || CoLichSuCatMoi;
    }

    /// <summary>DTO chứa kết quả từ TTBoSung và TTLo.</summary>
    public class ThongTinBoSungVaLo
    {
        public string TenChiTiet { get; set; } = string.Empty;
        public string TieuChuan { get; set; } = string.Empty;
        public double HeSoT { get; set; }
        public double? KlKhoiLuong { get; set; }
        public double? KlKhoiLuongCaNanPhu { get; set; }
    }

    /// <summary>
    /// Ánh xạ với bảng TTNhapKho (schema mới – không còn SoDau/soCuoi/TongChieuDai/ThongTinCuon).
    /// Danh sách cuộn/lô chi tiết nằm trong List&lt;ThongTinCuonDay&gt; truyền kèm.
    /// </summary>
    public class NhapKho_Model
    {
        /// <summary>id tự sinh – để trống khi INSERT, có giá trị sau khi lưu.</summary>
        public long Id { get; set; }

        /// <summary>Ngày nhập kho, định dạng dd/MM/yyyy.</summary>
        public string Ngay { get; set; }

        /// <summary>Số biên bản.</summary>
        public int SoBB { get; set; }

        /// <summary>FK → TTThanhPham.id</summary>
        public long TTThanhPham_ID { get; set; }

        /// <summary>Tên sản phẩm (denorm để hiển thị nhanh).</summary>
        public string TenSP { get; set; }

        /// <summary>Tổng số mét nhập kho.</summary>
        public double SoMet { get; set; }

        /// <summary>"Hàng đặt" hoặc "Hàng bán".</summary>
        public string LoaiDon { get; set; }

        /// <summary>Tên khách hàng (bắt buộc khi LoaiDon = "Hàng đặt").</summary>
        public string KhachHang { get; set; }

        /// <summary>Ghi chú tự do.</summary>
        public string GhiChu { get; set; }

        /// <summary>"Lô" hoặc "Cuộn".</summary>
        public string Loai { get; set; }

        /// <summary>Chiều cao lô (chỉ dùng khi Loai = "Lô").</summary>
        public double ChieuCaoLo { get; set; }

        /// <summary>Người thực hiện nhập kho.</summary>
        public string NguoiLam { get; set; }

        public string ThongTinCuonDay { get; set; }
        public string TenDuAn { get; set; }

        /// <summary>Kiểu nhập kho: 1 = Lô, 0 = Lẻ.</summary>
        public int Kieu { get; set; } = 1;
    }
}
