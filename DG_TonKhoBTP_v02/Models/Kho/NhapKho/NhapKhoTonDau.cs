using System.Collections.Generic;
using System.Globalization;

namespace DG_TonKhoBTP_v02.Models
{
    public sealed class NhapKhoTonDau
    {
        public long TTThanhPhamId { get; internal set; }
        public long? NhapKhoId { get; internal set; }
        public string MaBin { get; internal set; } = string.Empty;
        public string TenSP { get; internal set; } = string.Empty;
        public string MaSP { get; internal set; } = string.Empty;
        public string NgayNhapKho { get; internal set; } = string.Empty;
        public string NguoiLam { get; internal set; } = string.Empty;
        public bool LaTonDau { get; internal set; }
        public string ThongBao { get; internal set; } = string.Empty;
        public ThongTinCuonDay? ChiTietNhap { get; internal set; }
        public IReadOnlyList<NhapKhoTonDauTem> Tem { get; internal set; } = new List<NhapKhoTonDauTem>();
    }

    public sealed class NhapKhoTonDauTem
    {
        public string RawQr { get; internal set; } = string.Empty;
        public int SoThuTu { get; internal set; }
        public bool LaCuonLe { get; internal set; }
        public int ChieuDai { get; internal set; }
        public int? SoDau { get; internal set; }
        public int? SoCuoi { get; internal set; }
        public int? TTLoId { get; internal set; }
        public string KichThuocLo { get; internal set; } = string.Empty;
        public bool CoTheIn { get; internal set; }
        public string TrangThai { get; internal set; } = string.Empty;

        public string TenHienThi => "Cuộn " + SoThuTu.ToString("D2", CultureInfo.InvariantCulture) + " · " + TrangThai;
    }
}
