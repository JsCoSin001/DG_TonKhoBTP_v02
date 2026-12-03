using DG_TonKhoBTP_v02.Database;
using DG_TonKhoBTP_v02.Database.ChatLuong;
using DG_TonKhoBTP_v02.Models;
using DG_TonKhoBTP_v02.Printer;
using DG_TonKhoBTP_v02.UI.Helper.AutoSearchWithCombobox;
using System;
using System.Data;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace DG_TonKhoBTP_v02.UI.NghiepVuKhac.Kho.NhapKho
{
    public partial class Frm_TaoTonDau : Form
    {
        private const int ChonCuonLe = 0;
        private const int ChonCuonChan = 1;
        private readonly ComboBoxSearchHelper _timLot;
        private readonly ComboBoxSearchHelper _timSanPham;
        private DataTable? _kichThuocLo;
        private long _sanPhamId;
        private string? _maDaTra;
        private string? _maSoNhap;
        private NhapKhoTonDau? _lot;
        private bool _dangGan;
        private bool _dangXuLy;

        public bool DaLuu { get; private set; }

        public Frm_TaoTonDau()
        {
            InitializeComponent();
            cbxLoaiCuon.DropDownStyle = ComboBoxStyle.DropDownList;
            cbxKichThuocLo.DisplayMember = "KichThuoc";
            cbxKichThuocLo.ValueMember = "id";
            cbxCuonTrongLot.DisplayMember = nameof(NhapKhoTonDauTem.TenHienThi);

            _timLot = new ComboBoxSearchHelper(cbxLOT, NhapKho_DB.TimGoiYMaBinTonDauAsync)
            {
                DisplayColumn = "MaBin",
                SelectedTextBehavior = ComboBoxSelectedTextBehavior.FillDisplayText
            };
            _timLot.ItemSelected += row => XacNhanLot(Convert.ToString(row["MaBin"]) ?? string.Empty, true);
            cbxLOT.TextUpdate += (s, e) => DoiMaLot();
            cbxLOT.KeyDown += (s, e) =>
            {
                if (e.KeyCode != Keys.Enter || e.Handled) return;
                e.Handled = true;
                e.SuppressKeyPress = true;
                XacNhanLot(cbxLOT.Text, false);
            };
            cbxLOT.Leave += (s, e) =>
            {
                if (_maDaTra == null && !cbxLOT.DroppedDown && !string.IsNullOrWhiteSpace(cbxLOT.Text))
                    XacNhanLot(cbxLOT.Text, false);
            };

            _timSanPham = new ComboBoxSearchHelper(cbxTimTenSP, NhapKho_DB.TimGoiYTenSanPhamNhapKhoAsync)
            {
                DisplayColumn = "Ten",
                SelectedTextBehavior = ComboBoxSelectedTextBehavior.FillDisplayText
            };
            _timSanPham.ItemSelected += row =>
            {
                _sanPhamId = Convert.ToInt64(row["id"]);
                tbxTenSP.Text = Convert.ToString(row["Ten"]);
                tbxMaSP.Text = Convert.ToString(row["Ma"]);
            };
            _timSanPham.Cleared += XoaSanPham;
            cbxTimTenSP.TextUpdate += (s, e) => XoaSanPham();
            cbxLoaiCuon.SelectedIndexChanged += (s, e) =>
            {
                if (_dangGan) return;
                if (cbxLoaiCuon.SelectedIndex != ChonCuonLe)
                {
                    cbxKichThuocLo.SelectedIndex = -1;
                    nbrSoDau.Value = nbrSoCuoi.Value = 0;
                }
                CapNhatDieuKienNhap();
                TinhChieuDaiCuonLe();
            };
            nbrSoDau.ValueChanged += (s, e) => TinhChieuDaiCuonLe();
            nbrSoCuoi.ValueChanged += (s, e) => TinhChieuDaiCuonLe();
            cbxCuonTrongLot.SelectedIndexChanged += (s, e) => HienThiCuonDaChon();
            btnLuu.Click += async (s, e) => await XuLyAsync(false);
            btnIn.Click += async (s, e) => await XuLyAsync(true);
            Disposed += (s, e) =>
            {
                _timLot.Dispose();
                _timSanPham.Dispose();
            };
            CapNhatDieuKienNhap();
        }

        protected override void OnLoad(EventArgs e)
        {
            base.OnLoad(e);
            try
            {
                _kichThuocLo = DatabaseHelper.LayDanhSachTTLoActive();
                GanKichThuocLo(null, string.Empty);
            }
            catch (Exception ex)
            {
                lblTrangThai.Text = "Không nạp được danh mục kích thước lô. " + ex.Message;
            }
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            base.OnFormClosing(e);
            if (_dangXuLy) e.Cancel = true;
        }

        private void XoaSanPham()
        {
            _sanPhamId = 0;
            tbxTenSP.Clear();
            tbxMaSP.Clear();
        }

        private void DoiMaLot()
        {
            if (_dangGan) return;
            bool dangXemPhieu = _lot != null;
            _maDaTra = null;
            _maSoNhap = null;
            _lot = null;
            cbxCuonTrongLot.DataSource = null;
            if (dangXemPhieu) XoaThongTinPhieuCu();
            lblTrangThai.Text = "Xác nhận mã LOT để tra cứu.";
            CapNhatDieuKienNhap();
        }

        private void XoaThongTinPhieuCu()
        {
            _dangGan = true;
            try
            {
                _timSanPham.Reset();
                cbxLoaiCuon.SelectedIndex = -1;
                nbrSLCuon.Value = 1;
                nbrChieuDai1C.Value = nbrSoDau.Value = nbrSoCuoi.Value = 0;
                GanKichThuocLo(null, string.Empty);
            }
            finally { _dangGan = false; }
        }

        private void XacNhanLot(string dauVao, bool daChon)
        {
            if (_dangXuLy || _dangGan) return;
            bool maSo = false;
            string ma = daChon ? dauVao.Trim() : NhapKho_DB.ChuanHoaMaBinTonDau(dauVao, out maSo);
            if (_lot != null && ma != _lot.MaBin) DoiMaLot();
            _maSoNhap = maSo ? dauVao.Trim() : (!daChon && ma == _maDaTra ? _maSoNhap : null);
            _maDaTra = null;
            _timLot.Reset(false);
            cbxLOT.Text = ma;
            try
            {
                _lot = string.IsNullOrWhiteSpace(ma) ? null : NhapKho_DB.DocLotTonDau(ma);
                if (ma.Length > 0) _maDaTra = ma;
                if (_lot != null)
                    HienThiLot(_lot);
                else
                {
                    if (_maSoNhap != null) cbxLoaiCuon.SelectedIndex = ChonCuonChan;
                    lblTrangThai.Text = ma.Length > 0 ? "Tạo tồn đầu mới" : "Nhập mã LOT.";
                }
            }
            catch (Exception ex)
            {
                _lot = null;
                _maDaTra = null;
                cbxCuonTrongLot.DataSource = null;
                lblTrangThai.Text = "Không tra được LOT. " + ex.Message;
            }
            CapNhatDieuKienNhap();
        }

        private void HienThiLot(NhapKhoTonDau lot, string? maCuonDaChon = null)
        {
            _lot = lot;
            _dangGan = true;
            try
            {
                _timSanPham.Reset(false);
                cbxTimTenSP.Text = tbxTenSP.Text = lot.TenSP;
                tbxMaSP.Text = lot.MaSP;
                cbxCuonTrongLot.DataSource = lot.Tem.ToList();
                int index = maCuonDaChon != null ? lot.Tem.ToList().FindIndex(x => x.RawQr == maCuonDaChon) : -1;
                cbxCuonTrongLot.SelectedIndex = index >= 0 ? index : lot.Tem.Count == 1 ? 0 : -1;
            }
            finally { _dangGan = false; }
            HienThiCuonDaChon();
        }

        private void HienThiCuonDaChon()
        {
            if (_dangGan || _lot == null) return;
            _dangGan = true;
            try
            {
                var tem = cbxCuonTrongLot.SelectedItem as NhapKhoTonDauTem;
                var nhap = _lot.ChiTietNhap;
                int? soDau = tem != null ? tem.SoDau : nhap?.SoDau;
                int? soCuoi = tem != null ? tem.SoCuoi : nhap?.soCuoi;
                cbxLoaiCuon.SelectedIndex = tem != null ? (tem.LaCuonLe ? ChonCuonLe : ChonCuonChan)
                    : nhap != null ? (soDau.HasValue && soCuoi.HasValue ? ChonCuonLe : ChonCuonChan) : -1;
                HienGiaTri(nbrSoDau, soDau ?? 0);
                HienGiaTri(nbrSoCuoi, soCuoi ?? 0);
                HienGiaTri(nbrChieuDai1C, tem?.ChieuDai ?? nhap?.TongChieuDai ?? 0);
                HienGiaTri(nbrSLCuon, tem != null ? 1 : nhap?.SoCuon ?? 0);
                GanKichThuocLo(tem != null ? tem.TTLoId : nhap?.TTLo_ID,
                    tem != null ? tem.KichThuocLo : nhap?.KichThuocLo ?? string.Empty);
                lblTrangThai.Text = tem != null ? tem.TenHienThi
                    : _lot.Tem.Count > 1 ? "Chọn cuộn trong LOT để xem và in lại tem." : _lot.ThongBao;
            }
            finally { _dangGan = false; }
            CapNhatDieuKienNhap();
        }

        private void GanKichThuocLo(int? id, string kichThuoc)
        {
            DataTable? bang = _kichThuocLo;
            if (id.HasValue && !string.IsNullOrWhiteSpace(kichThuoc)
                && (bang == null || !bang.AsEnumerable().Any(r => Convert.ToInt32(r["id"]) == id.Value)))
            {
                bang = bang?.Copy() ?? new DataTable();
                if (bang.Columns.Count == 0)
                {
                    bang.Columns.Add("id", typeof(int));
                    bang.Columns.Add("KichThuoc", typeof(string));
                }
                bang.Rows.Add(id.Value, kichThuoc);
            }
            cbxKichThuocLo.DataSource = bang;
            if (id.HasValue) cbxKichThuocLo.SelectedValue = id.Value;
            else cbxKichThuocLo.SelectedIndex = -1;
        }

        private static void HienGiaTri(NumericUpDown control, int value)
        {
            // Cuộn đã lưu có thể có mốc lớn hơn giới hạn mặc định của form tạo mới.
            if (value > control.Maximum) control.Maximum = value;
            control.Value = Math.Max(control.Minimum, value);
        }

        private void CapNhatDieuKienNhap()
        {
            bool coLot = _maDaTra != null;
            bool taoMoi = coLot && _lot == null && !_dangXuLy;
            bool le = cbxLoaiCuon.SelectedIndex == ChonCuonLe;
            bool chan = cbxLoaiCuon.SelectedIndex == ChonCuonChan;
            cbxLOT.Enabled = !_dangXuLy;
            cbxTimTenSP.Enabled = taoMoi;
            cbxLoaiCuon.Enabled = taoMoi && _maSoNhap == null;
            cbxKichThuocLo.Enabled = taoMoi && le;
            nbrSoDau.Enabled = nbrSoCuoi.Enabled = taoMoi && le;
            nbrSLCuon.Enabled = nbrChieuDai1C.Enabled = taoMoi && chan;
            cbxCuonTrongLot.Enabled = !_dangXuLy && _lot?.Tem.Count > 1;
            btnLuu.Enabled = taoMoi;
            btnIn.Text = _lot == null ? "Lưu và in tem" : "In lại tem";
            btnIn.Enabled = taoMoi || (!_dangXuLy && coLot && cbxCuonTrongLot.SelectedItem is NhapKhoTonDauTem tem && tem.CoTheIn);
        }

        private void TinhChieuDaiCuonLe()
        {
            if (_dangGan || _lot != null || cbxLoaiCuon.SelectedIndex != ChonCuonLe) return;
            nbrSLCuon.Value = 1;
            HienGiaTri(nbrChieuDai1C, (int)Math.Abs(nbrSoDau.Value - nbrSoCuoi.Value));
        }

        private async Task XuLyAsync(bool inTem)
        {
            if (_dangXuLy || _maDaTra == null) return;
            if (!UserContext.IsAuthenticated || (!UserContext.HasRole(RoleNames.Wh) && !UserContext.HasRole(RoleNames.Admin)))
            {
                lblTrangThai.Text = "Bạn cần quyền nhập kho để thực hiện thao tác này.";
                return;
            }
            string ma = _maDaTra;
            bool daLuuLanNay = false;
            _dangXuLy = true;
            CapNhatDieuKienNhap();
            try
            {
                if (_lot == null)
                {
                    if (_sanPhamId <= 0) throw new InvalidOperationException("Chọn sản phẩm từ danh sách gợi ý.");
                    if (cbxLoaiCuon.SelectedIndex < 0) throw new InvalidOperationException("Chọn loại cuộn.");
                    bool le = cbxLoaiCuon.SelectedIndex == ChonCuonLe;
                    var cuon = new ThongTinCuonDay
                    {
                        SoCuon = (int)nbrSLCuon.Value,
                        TongChieuDai = (int)nbrChieuDai1C.Value,
                        SoDau = le ? (int?)nbrSoDau.Value : null,
                        soCuoi = le ? (int?)nbrSoCuoi.Value : null,
                        TTLo_ID = le && cbxKichThuocLo.SelectedValue != null ? (int?)Convert.ToInt32(cbxKichThuocLo.SelectedValue) : null
                    };
                    string maNhap = _maSoNhap ?? ma;
                    string nguoiLam = UserContext.UserName;
                    long sanPhamId = _sanPhamId;
                    long nguonDaLuu = await Task.Run(() =>
                    {
                        NhapKho_DB.TaoTonDau(maNhap, sanPhamId, cuon, nguoiLam, out long tpId);
                        return tpId;
                    });
                    DaLuu = daLuuLanNay = true;
                    // Lưu thành công. Giữ nút Lưu tắt kể cả khi việc đọc lại hoặc in báo lỗi.
                    _maDaTra = null;
                    var daLuu = await Task.Run(() => NhapKho_DB.DocLotTonDau(ma))
                        ?? throw new InvalidOperationException("Không đọc lại được LOT vừa lưu.");
                    _maDaTra = ma;
                    HienThiLot(daLuu);
                    if (daLuu.TTThanhPhamId != nguonDaLuu)
                        throw new InvalidOperationException("LOT đang thuộc phiếu nhập khác. Kiểm tra thông tin trước khi in.");
                    if (inTem)
                    {
                        if (daLuu.Tem.Count == 0 || daLuu.Tem.Any(t => !t.CoTheIn))
                            throw new InvalidOperationException("Một hoặc nhiều cuộn chưa đủ điều kiện in. Tra lại LOT để kiểm tra.");
                        await Task.Run(() =>
                        {
                            foreach (var tem in daLuu.Tem) PrintHelper.PrintLabel(TaoMauTem(daLuu, tem));
                        });
                    }
                    lblTrangThai.Text = inTem ? "Đã nhập kho và gửi tem đến máy in." : "Đã nhập kho. Chọn cuộn để in tem.";
                }
                else if (inTem && cbxCuonTrongLot.SelectedItem is NhapKhoTonDauTem daChon && daChon.CoTheIn)
                {
                    long nguonDaChon = _lot.TTThanhPhamId;
                    _maDaTra = null;
                    var hienTai = await Task.Run(() => NhapKho_DB.DocLotTonDau(ma))
                        ?? throw new InvalidOperationException("LOT đã thay đổi. Tra cứu lại trước khi in.");
                    _maDaTra = ma;
                    bool cungPhieu = hienTai.TTThanhPhamId == nguonDaChon;
                    HienThiLot(hienTai, cungPhieu ? daChon.RawQr : null);
                    if (!cungPhieu)
                        throw new InvalidOperationException("LOT đang thuộc phiếu nhập khác. Kiểm tra thông tin trước khi in.");
                    var tem = hienTai.Tem.FirstOrDefault(t => t.RawQr == daChon.RawQr && t.CoTheIn);
                    if (tem == null)
                        throw new InvalidOperationException("Cuộn đã thay đổi. Chọn lại cuộn đủ điều kiện in.");
                    await Task.Run(() => PrintHelper.PrintLabel(TaoMauTem(hienTai, tem)));
                    lblTrangThai.Text = "Đã gửi tem đến máy in.";
                }
            }
            catch (Exception ex)
            {
                lblTrangThai.Text = (daLuuLanNay ? "Đã nhập kho. " : string.Empty) + ex.Message;
            }
            finally
            {
                _dangXuLy = false;
                CapNhatDieuKienNhap();
            }
        }

        private static PrinterModel TaoMauTem(NhapKhoTonDau lot, NhapKhoTonDauTem tem)
        {
            string ghiChu = $"Cuộn {tem.SoThuTu:D2} · Mã SP {lot.MaSP}";
            if (tem.LaCuonLe)
                ghiChu += $"\nSố đầu {tem.SoDau} · Số cuối {tem.SoCuoi}";
            if (!string.IsNullOrWhiteSpace(tem.KichThuocLo)) ghiChu += " · Lô " + tem.KichThuocLo;
            return new PrinterModel
            {
                TenSP = lot.TenSP,
                MaSP = lot.MaSP,
                Lot = lot.MaBin,
                MaBin = tem.RawQr,
                ChieuDai = tem.ChieuDai.ToString(CultureInfo.InvariantCulture),
                NgaySX = DateTime.TryParse(lot.NgayNhapKho, out DateTime ngay) ? ngay.ToString("dd/MM/yyyy") : lot.NgayNhapKho,
                TenCN = lot.NguoiLam,
                GhiChu = ghiChu,
                AnDonViKhiGiaTriRong = true
            };
        }
    }
}
