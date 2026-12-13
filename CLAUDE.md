# Hướng dẫn cho AI sửa lỗi fbxamer

File này dành cho trợ lý AI (Claude Code hoặc tương tự) khi được giao một issue của repo. Người bảo trì
thường chỉ dán link issue và nói "sửa issue này". Trả lời người bảo trì bằng **tiếng Việt**.

## Dự án

- Tweak Objective-C cho app Facebook iOS, **không dùng Substrate**: tự swizzle bằng objc runtime
  (`FXSwizzle` trong `Sources/FXCompat.m`). Cài bằng sideload IPA.
- Kiến trúc, bảng hook, tiền tố log: [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md). Đọc file đó trước.
- Bản Facebook đang hỗ trợ: xem mục "Trạng thái với Facebook …" trong docs/DEVELOPMENT.md.

## Quy trình xử lý một issue

1. Đọc issue bằng `gh api repos/<owner>/<repo>/issues/<n>` và các comment
   (`.../issues/<n>/comments`). Tải file log đính kèm (link `user-attachments`) nếu có.
2. Xác định tính năng bị lỗi (mục "Tính năng bị lỗi" của mẫu issue) → file tương ứng (bảng "Đọc log"
   trong docs/DEVELOPMENT.md).
3. Đọc log theo tiền tố của tính năng đó. Chỉ xét **phiên mới nhất**: một log có thể chứa nhiều lần mở
   app; mỗi lần bắt đầu bằng dòng `fbxamer loaded into … <phiên bản Facebook>`. Nếu log không có các dòng
   mong đợi, có thể người dùng đang chạy bản cũ hoặc gửi nhầm file: hỏi lại thay vì đoán.
4. So phiên bản Facebook trong issue với bản đang hỗ trợ. Bản khác → nhiều khả năng tên class/method đã
   đổi (xem "Facebook bản mới" bên dưới).
5. Sửa ở phạm vi nhỏ nhất. Nếu chưa đủ dữ liệu để sửa chắc chắn, thêm **log chẩn đoán** (giới hạn số dòng,
   ghi mỗi trường hợp một lần) để lần sau người dùng gửi log là đủ.
6. Cập nhật bảng trạng thái trong docs/DEVELOPMENT.md và README.md nếu mức hỗ trợ của tính năng thay đổi.
7. Tạo nhánh, commit, mở pull request tham chiếu issue (`Fixes #<n>`). Trong PR và câu trả lời, nói rõ:
   nguyên nhân (trích dòng log làm bằng chứng), đã sửa gì, **chưa build/chưa thử trên máy** (môi trường
   này không có iOS SDK), và người dùng cần gửi lại dòng log nào để xác nhận.

## Ràng buộc bắt buộc

- **Ẩn danh story là ưu tiên số một.** Không bao giờ để lời gọi gửi "đã xem" đi qua khi người dùng chưa
  bấm 👁 (`FXSeenShouldBlock()`). Mọi thay đổi gần các hook kind `seen` hoặc `FXStoryRing.m` phải giữ
  nguyên điều này; nếu không chắc, không sửa và hỏi người bảo trì.
- Không thể biên dịch ở đây: kiểm tra kỹ kiểu trả về/tham số khi swizzle (`imp_implementationWithBlock`
  phải khớp chữ ký thật), luôn gọi IMP gốc, dùng `FXSafeObject`/`FXSafeBool` thay vì gửi message mù.
- Hook chạy rất thường xuyên (layout, cuộn): không làm việc nặng, cache kết quả, giới hạn số dòng log.
- Model GraphQL của Facebook (`FBMem…`, lớp con `FBMemModelObject`) không có method cố định: accessor
  được tạo lúc chạy qua `+resolveInstanceMethod:` (xem `FXInstallTrayRingOverride` trong `FXStoryRing.m`).
- Mỗi tính năng có công tắc trong `FXPrefs.h` (đọc bằng `FXPrefBool`); tính năng mới cần thêm khoá,
  giá trị mặc định (`FXPrefs.m`), chuỗi vi/en (`FXL10n.m`) và dòng trong `UI/FXSettingsViewController.m`.

## Bản quyền và riêng tư

- Không commit, không đính kèm vào issue/PR/Release: IPA Facebook, file chạy, header class-dump,
  `candidates.txt`, tài nguyên trích từ app.
- Không chép log của người dùng vào repo, commit message hay PR (chỉ trích vài dòng cần thiết, đã bỏ tên
  người, ID cá nhân, nội dung bài viết).

## Facebook bản mới

- Cần header của bản mới: người bảo trì chạy workflow *Dump Facebook headers* trong một bản sao
  **private** của repo và cung cấp `candidates.txt` (hoặc artifact) cho bạn. Không chạy/không yêu cầu
  chạy workflow đó trong repo public.
- Tìm tên mới tương ứng với các mục màu đỏ ở "Trạng thái hook" (người dùng gửi trong issue), cập nhật
  `Sources/Features/FXHookTables.m` và các file tính năng.
