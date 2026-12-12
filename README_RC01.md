# RC01 overlay — hướng dẫn chép vào dự án đang mở

1. Sao lưu/commit các thay đổi hiện tại (không commit DB), tạo nhánh riêng. Nếu có sửa mới, đối chiếu file trước ghi đè. ZIP không có thư mục bao ngoài: giải nén vào thư mục chứa `DG_TonKhoBTP_v02.sln` (không phải thư mục con chứa .csproj). Chỉ file mới/sửa được đưa vào; không xóa file nào.
2. Không chép DB vào đường dẫn đang dùng. `database/RC01_TEST/real-b4-test.db` là bản mẫu chỉ dùng test, tạo bản sao mới để chạy. Không đè database/QLSX_v02.db, App.config, .git, bin/obj. Không đưa DB vào Git.
3. Dán prompt trong `docs/verification/b1-b5/RC01/AGENT_PROMPT.md` vào Codex. Codex được phép sửa lỗi và phát triển tiếp trong phạm vi đặc tả đã duyệt. Các hướng dẫn QA-only trong `handoff/history/` đã hết hiệu lực.
4. `OVERLAY_FILES.tsv` ghi đường dẫn, loại thay đổi, hash trước/sau; `PACKAGE_SHA256.tsv` xác minh toàn bộ payload (trừ chính manifest). Hash baseline so với ZIP gốc; riêng 2 file Form có hash phiên bản người dùng gửi mới nhất trong `handoff/INPUT_SHA256.txt`. Nếu file local đã khác cả baseline và RC01, merge thay vì đè mù quáng.
5. RC01 chưa build Windows. Không phải bản production. SQL log cũ và các fixture được kèm theo để Codex tự chạy lại; dùng nguồn tài liệu hiện hành, không cần trở lại phiên chat cũ.
