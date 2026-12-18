using System;
using System.Data.SQLite;
using System.Globalization;

namespace DG_TonKhoBTP_v02.Database.KeToan.VatTuKhac
{
    internal static class ConfigApp_DB
    {
        private const string TEN_NGAY_KHOA_VAT_TU = "NgayKhoa_VatTu";
        private const string TEN_APP_VERSION = "AppVersion";
        private const string DATE_FORMAT = "yyyyMMdd";
        private const string TEN_KIEM_KE_KHO = "KiemKeKho";

        /// <summary>
        /// Đọc cờ kiểm kê kho (ConfigApp, Ten='KiemKeKho') — đọc DB mỗi lần gọi, không lưu đệm.
        /// Chỉ trả true khi GiaTri sau Trim() bằng "true" (không phân biệt hoa thường);
        /// thiếu dòng, NULL hoặc giá trị khác đều là false. Lỗi DB (vd mất bảng) được ném ra, không nuốt.
        /// Chỉ lớp giao diện (KiemKeKhoGuard) được gọi hàm này; logic nghiệp vụ *_DB không kiểm tra cờ.
        /// </summary>
        internal static bool KiemKeKhoDangBat()
        {
            const string sql = @"
            SELECT GiaTri
            FROM ConfigApp
            WHERE Ten = @ten
            LIMIT 1;";

            using (var conn = DB_Base.OpenConnection())
            using (var cmd = new SQLiteCommand(sql, conn))
            {
                cmd.Parameters.AddWithValue("@ten", TEN_KIEM_KE_KHO);
                object? giaTri = cmd.ExecuteScalar();
                if (giaTri == null || giaTri is DBNull)
                    return false;

                return string.Equals(Convert.ToString(giaTri, CultureInfo.InvariantCulture)?.Trim(), "true",
                    StringComparison.OrdinalIgnoreCase);
            }
        }

        public static string? GetAppVersion()
        {
            const string sql = @"
            SELECT GiaTri
            FROM ConfigApp
            WHERE Ten = @ten
            LIMIT 1;";

            using (var conn = new SQLiteConnection(DatabaseHelper.GetStringConnector))
            using (var cmd = new SQLiteCommand(sql, conn))
            {
                conn.Open();
                cmd.Parameters.AddWithValue("@ten", TEN_APP_VERSION);

                using (SQLiteDataReader reader = cmd.ExecuteReader())
                {
                    if (!reader.Read())
                    {
                        throw new InvalidOperationException(
                            $"Không tìm thấy cấu hình '{TEN_APP_VERSION}' trong bảng ConfigApp.");
                    }

                    if (reader.IsDBNull(0))
                        return null;

                    string rawValue = Convert.ToString(reader.GetValue(0));
                    if (string.IsNullOrWhiteSpace(rawValue))
                        return null;

                    return rawValue.Trim();
                }
            }
        }

        public static DateTime? GetNgayKhoaVatTu()
        {
            const string sql = @"
            SELECT GiaTri
            FROM ConfigApp
            WHERE Ten = @ten
            LIMIT 1;";

            using (var conn = new SQLiteConnection(DatabaseHelper.GetStringConnector))
            using (var cmd = new SQLiteCommand(sql, conn))
            {
                conn.Open();
                cmd.Parameters.AddWithValue("@ten", TEN_NGAY_KHOA_VAT_TU);

                using (SQLiteDataReader reader = cmd.ExecuteReader())
                {
                    if (!reader.Read())
                    {
                        throw new InvalidOperationException(
                            $"Không tìm thấy cấu hình '{TEN_NGAY_KHOA_VAT_TU}' trong bảng ConfigApp.");
                    }

                    if (reader.IsDBNull(0))
                        return null;

                    string rawValue = Convert.ToString(reader.GetValue(0));
                    if (string.IsNullOrWhiteSpace(rawValue))
                    {
                        throw new FormatException(
                            $"Giá trị cấu hình '{TEN_NGAY_KHOA_VAT_TU}' không hợp lệ. " +
                            $"Giá trị phải là NULL hoặc ngày theo định dạng {DATE_FORMAT}.");
                    }

                    if (!DateTime.TryParseExact(
                            rawValue.Trim(),
                            DATE_FORMAT,
                            CultureInfo.InvariantCulture,
                            DateTimeStyles.None,
                            out DateTime ngayKhoa))
                    {
                        throw new FormatException(
                            $"Giá trị cấu hình '{TEN_NGAY_KHOA_VAT_TU}' không hợp lệ: '{rawValue}'. " +
                            $"Định dạng yêu cầu: {DATE_FORMAT}.");
                    }

                    return ngayKhoa.Date;
                }
            }
        }

        public static void SetNgayKhoaVatTu(DateTime? ngayKhoa)
        {
            const string sql = @"
                UPDATE ConfigApp
                SET GiaTri = @giaTri
                WHERE Ten = @ten;";

            using (var conn = new SQLiteConnection(DatabaseHelper.GetStringConnector))
            using (var cmd = new SQLiteCommand(sql, conn))
            {
                conn.Open();
                cmd.Parameters.AddWithValue("@ten", TEN_NGAY_KHOA_VAT_TU);
                cmd.Parameters.AddWithValue(
                    "@giaTri",
                    ngayKhoa.HasValue
                        ? (object)ngayKhoa.Value.Date.ToString(DATE_FORMAT, CultureInfo.InvariantCulture)
                        : DBNull.Value);

                int affected = cmd.ExecuteNonQuery();
                if (affected != 1)
                {
                    throw new InvalidOperationException(
                        $"Không thể cập nhật cấu hình '{TEN_NGAY_KHOA_VAT_TU}'. " +
                        "Vui lòng kiểm tra dữ liệu ConfigApp.");
                }
            }
        }
    }
}
