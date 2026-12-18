using DG_TonKhoBTP_v02.Database.KeToan.VatTuKhac;
using System;

namespace DG_TonKhoBTP_v02.UI
{
    /// <summary>
    /// Chặn chức năng giao diện khi đang kiểm kê kho (cờ ConfigApp 'KiemKeKho' = true).
    /// Cờ chỉ được kiểm tra ở lớp giao diện này (B1 tab Thành Phẩm, B2 lập KH cắt dây, B5 nhóm "Tồn kho TP"),
    /// không đưa vào logic nghiệp vụ *_DB. Cờ đọc lại mỗi lần bấm; phiên đã mở không bị khóa hồi tố.
    /// </summary>
    internal static class KiemKeKhoGuard
    {
        internal const string ThongBaoKiemKe = "Chức năng bị vô hiệu hoá do đang kiểm kê kho";

        /// <summary>
        /// Cách hiển thị thông báo. Mặc định là hộp thoại FrmWaiting.ShowGifAlert;
        /// kiểm thử thay bằng bản ghi nhận để không mở hộp thoại modal.
        /// </summary>
        internal static Action<string> HienThongBao = msg => FrmWaiting.ShowGifAlert(msg, "THÔNG BÁO", "warning");

        /// <summary>
        /// Trả true (và hiện thông báo) nếu đang kiểm kê kho; nơi gọi phải dừng thao tác.
        /// Lỗi đọc DB không bị nuốt ở đây.
        /// </summary>
        internal static bool ChanNeuKiemKe()
        {
            if (!ConfigApp_DB.KiemKeKhoDangBat())
                return false;

            HienThongBao(ThongBaoKiemKe);
            return true;
        }
    }
}
