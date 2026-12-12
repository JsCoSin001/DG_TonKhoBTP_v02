# Môi trường kiểm thử

- Windows Microsoft Windows NT 10.0.26300.0
- Windows PowerShell 5.1.26100.10248 x64=True
- Python 3.15.1
- PHP 8.4.25 (cli) (built: Aug 25 2026 18:38:47) (ZTS Visual C++ 2022 x64)
- Visual Studio Community MSBuild 18, .NET Framework 4.8 reference assemblies và System.Data.SQLite từ packages.config.
- Bản RC01 mẫu chỉ đọc. Bài kiểm thử ghi chạy trên fixture SQLite hoặc bản sao; bộ ERP đầy đủ và máy in thật chưa được mở.
- App.config trỏ D:/Database/QLSX_v02.db. Các harness đặt DB_Base, và DatabaseHelper khi cần, theo fixture hoặc bản sao kiểm thử.
- Báo cáo JSON oracle kiểm tra SHA-256 ở đầu và cuối lần đọc. SQL integrity_check trả ok và foreign_key_check trả 0 dòng.
