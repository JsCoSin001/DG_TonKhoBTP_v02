# B1–B5 RC01 – Handoff kiểm thử vòng 1

**Không phải bản đã nghiệm thu.** Gói mã nguồn riêng: `DG_TonKhoBTP_v02_B1_B5_RC01.zip`. Gói này không chứa database thực tế. Xác minh SHA-256 trước khi giải nén. Đọc `AGENT_PROMPT.md` trước khi chạy. Chỉ sử dụng môi trường Windows thử nghiệm tách biệt, không DB hoặc máy in production.

1. Giải nén source ZIP và handoff ZIP vào hai thư mục mới. Xác định thư mục chứa `.sln`.
2. Đọc đặc tả, kế hoạch, `TC_matrix.tsv`, `progress.md`, `TODO_ANDROID_LARAVEL.md`.
3. Trong Windows PowerShell 5.1 x64, chạy từ thư mục handoff:

```powershell
.\Run-B1B5-QA.ps1 -SourceRoot 'C:\QA\RC01\DG_TonKhoBTP_v02-codex-tao-ton-dau' -ReportDir 'C:\QA\QA_REPORT_RC01' -ConfirmIsolated
```

Đổi đường dẫn theo máy. Runner chưa được chạy ở Windows; nếu lỗi harness, lưu bản gốc và diff, không sửa sản phẩm. Runner không tự chạy GUI thật, không chạy real DB, không in và không reset. `EXIT_0` chỉ là mã kết thúc; đọc log để phát hiện SKIP và xác nhận từng assertion. Chạy thêm `python tests/test_migration.py` từ thư mục handoff. Nếu build lỗi thì gửi log ngay cùng kết quả SQL, không dùng assembly cũ.
4. Điền báo cáo và ma trận 40 ca; gửi `QA_REPORT_RC01.zip` có log, môi trường, source/assembly hash, issue, tái hiện. Không gửi DB production. Có thể gửi báo cáo ngay nếu build lỗi, không cần hoàn tất mọi ca.

Phạm vi C#: triển khai ứng viên. C# chưa build hoặc chạy test. Android/Laravel là TODO ngoài đợt này. 23 kiểm thử SQL đã chạy lại ở môi trường tác giả (9+6+8), log trong `logs/`. `fixture-before.db`, `fixture-b4-test.db` là fixture tối giản, không dùng làm database đầy đủ cho GUI đăng nhập. Bản sao thực tế nếu cần phải do chủ dự án cung cấp riêng và cho phép sử dụng.
