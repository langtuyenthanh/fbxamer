# fbxamer

Tweak mã nguồn mở cho app **Facebook trên iPhone** (cài bằng sideload IPA, không cần jailbreak).
Xem story ẩn danh, chặn quảng cáo, tải video Reels, giữ đăng nhập… gói gọn trong một file tweak.

> *English:* fbxamer is an open-source, unofficial tweak for the Facebook iOS app (sideloaded IPA):
> anonymous story viewing, ad blocking, Reels/video download and more. See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for developers.

> [!WARNING]
> - fbxamer là dự án **không chính thức**, không liên quan tới Meta/Facebook.
> - Dùng app đã chỉnh sửa có thể vi phạm điều khoản của Facebook; tài khoản có thể bị giới hạn. Bạn tự chịu trách nhiệm khi sử dụng.
> - Repo **không cung cấp file IPA Facebook** (app Facebook thuộc bản quyền của Meta). Bạn tự chuẩn bị IPA, fbxamer chỉ cung cấp file tweak.

---

## Tính năng

✅ hoạt động trên Facebook 589.0.0 · 🧪 đang thử nghiệm · ❌ chưa hoạt động

### Story
| | Tính năng |
|---|---|
| ✅ | **Xem story ẩn danh với mọi người**: bạn bè, người lạ, người chưa kết bạn, Page. Người đăng không thấy tên bạn trong danh sách người xem. |
| ✅ | Nút 👁 **"Đánh dấu đã xem"** trong trình xem story: khi muốn người đăng biết bạn đã xem, bấm nút này (có hỏi xác nhận). |
| ✅ | **Không tự chuyển** sang story của người khác khi xem hết story của một người. |
| 🧪 | Nút ⬇︎ **tải ảnh/video story** về Ảnh. |
| 🧪 | Chặn quảng cáo xen giữa các story. |
| 🧪 | Bỏ viền xanh trên avatar sau khi xem ẩn danh (chỉ trên máy bạn). |

> Trả lời, thả cảm xúc hay nhắn tin từ story **vẫn** khiến người đăng biết bạn đã xem.

### Bảng tin & Reels
| | Tính năng |
|---|---|
| ✅ | **Chặn quảng cáo "Được tài trợ"** trên bảng tin, Reels, Video. Quảng cáo bị chặn từ nguồn nên không hiện lên rồi mới biến mất. |
| ✅ | Ẩn **"Những người bạn có thể biết"**. |
| ✅ | Ẩn **băng chuyền Reels** trên bảng tin. |
| 🧪 | Ẩn bài viết gợi ý (từ trang/người bạn chưa theo dõi). |
| 🧪 | Ẩn ô **"Bạn đang nghĩ gì?"**. |
| ✅ | **Hỏi trước khi thích** bài viết, video, Reels, tránh bấm nhầm. |
| 🧪 | **Gợi ý emoji khi bình luận**: gõ "kkk", "haha", "chúc mừng"… hiện thanh emoji và câu bình luận vui phía trên ô bình luận, bấm là chèn. Chip "Sticker 🔎" mở bảng sticker của Facebook. |
| ❌ | Ẩn khay story trên bảng tin. (lần đầu chưa ẩn được, kéo dần xuống thì ko gặp nữa |

### Tải xuống
| | Tính năng |
|---|---|
| ✅ | Nút ⬇︎ nổi ở cạnh phải khi xem **Reels** / video toàn màn hình: bấm là tải ngay chất lượng tốt nhất. |
| ✅ | **Nhấn giữ** video trên bảng tin hoặc Reels để chọn tải HD/SD. |

### Khác
| | Tính năng |
|---|---|
| ✅ | **Giữ đăng nhập**: bản sideload không còn bắt đăng nhập lại mỗi lần mở app. |
| ✅ | Xoá cache Facebook để giải phóng dung lượng (ảnh/video đã lưu tạm; không đăng xuất). |
| ✅ | Giao diện tiếng Việt / tiếng Anh theo ngôn ngữ máy. |

---

## Cần chuẩn bị

1. **iPhone/iPad iOS 15 trở lên.**
2. **File IPA Facebook đã giải mã (decrypted).** fbxamer không cung cấp file này. Bản đã thử: **Facebook 589.0.0**. Bản Facebook khác có thể làm một số tính năng ngừng hoạt động.
3. **Một công cụ cài app sideload có hỗ trợ chèn tweak**, ví dụ:
   - **Sideloadly** (chạy trên máy tính Windows/macOS, dùng Apple ID của bạn).
   - **Feather** hoặc **ESign** (chạy ngay trên iPhone, cần chứng chỉ ký).
   - **TrollStore** (nếu iPhone của bạn hỗ trợ).
4. **File tweak fbxamer**: tải ở trang [Releases](../../releases) (`fbxamer_vX.Y.Z.deb` hoặc `fbxamer_vX.Y.Z.dylib`).

---

## Cài đặt

### Cách 1 (khuyên dùng): chèn tweak bằng công cụ sideload

1. Tải file `.deb` (hoặc `.dylib`) mới nhất ở [Releases](../../releases).
2. Mở công cụ sideload, chọn file IPA Facebook của bạn.
3. Tìm mục **chèn tweak / dylib** (thường tên là *Inject dylibs*, *Tweaks* hoặc *Add tweak*), rồi thêm file fbxamer vừa tải.
   - Sideloadly: bấm **Advanced options**, thêm file vào phần chèn dylib/tweak.
   - Feather / ESign: khi ký IPA, thêm file vào mục tweak.
4. Ký và cài như bình thường.
5. Mở Facebook. Lần đầu sẽ có thông báo chào mừng của fbxamer.

> Nếu máy đã có Facebook bản App Store, hãy đổi **Bundle ID** khi ký (để cài song song) hoặc gỡ bản gốc trước.

### Lần đầu mở app: bật Chế độ nhà phát triển và tin cậy nhà phát triển

Nếu bấm vào app mà iPhone báo *"Nhà phát triển không được tin cậy"* hoặc *"Cần Chế độ nhà phát triển"*, hãy làm 2 bước sau. Mỗi Apple ID hoặc chứng chỉ chỉ cần làm **một lần**.

**Bước 1: bật Chế độ nhà phát triển** (iOS 16 trở lên; thường cần khi ký bằng Apple ID qua Sideloadly hoặc SideStore)
1. Vào **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển** (*Settings → Privacy & Security → Developer Mode*).
   Mục này chỉ hiện **sau khi** đã cài ít nhất một app sideload. Không thấy thì cài app trước rồi quay lại.
2. Bật công tắc → chọn **Khởi động lại**.
3. Sau khi máy mở lại, mở khoá máy, chọn **Bật** ở thông báo hiện ra rồi nhập mật mã.

**Bước 2: tin cậy nhà phát triển**
1. Vào **Cài đặt → Cài đặt chung → Quản lý VPN & thiết bị** (*Settings → General → VPN & Device Management*).
2. Ở mục **App nhà phát triển**, chọn Apple ID (hoặc tên chứng chỉ) bạn đã dùng để ký.
3. Bấm **Tin cậy "…"** → **Tin cậy**. Cần có mạng Internet ở bước này.

Giờ mở Facebook là chạy được.

> **Ký bằng Apple ID miễn phí, app chỉ chạy 7 ngày.** Trước khi hết hạn, hãy ký và cài lại **đúng file đó bằng đúng Apple ID đó**. Như vậy dữ liệu và đăng nhập được giữ nguyên.
> - Sideloadly: cắm máy vào máy tính rồi cài lại, hoặc bật **Automatic refresh**. Với tuỳ chọn này, máy tính phải đang bật và iPhone phải chung Wi-Fi với máy tính.
> - SideStore: tự gia hạn ngay trên iPhone.

### Cách 2: tự build IPA bằng GitHub Actions (không cần máy tính mạnh)

Dành cho người có tài khoản GitHub và một link tải trực tiếp tới IPA Facebook đã giải mã **của bạn**.

1. Bấm **Fork** để có bản sao repo trong tài khoản của bạn.
2. Trong repo vừa fork: **Actions** → bật Actions nếu được hỏi → chọn **Build fbxamer** → **Run workflow**.
3. Dán link IPA, đặt tên app (mặc định "Facebook"), Bundle ID (để trống nếu không đổi) → **Run workflow**.
4. Chờ khoảng 5–10 phút. Vào **Releases** của repo bạn: có một **bản nháp (Draft)** chứa `fbxamer_FB_<phiên bản>.ipa`.
5. Tải IPA về, ký và cài bằng công cụ sideload.

> ⚠️ **Không bấm "Publish"** bản nháp đó và đừng chia sẻ file IPA: nó chứa app Facebook, thuộc bản quyền của Meta.
> Link IPA bạn dán được ẩn khỏi log của Actions. Tải xong thì nên xoá bản nháp.

---

## Sử dụng

### Mở cài đặt fbxamer
- **Chạm và giữ 3 ngón tay** lên màn hình khoảng 1 giây, **hoặc** chạm nhanh 2 lần bằng 3 ngón.
- Hoặc **nhấn giữ** thanh tab dưới cùng của Facebook.

Trong cài đặt, bạn bật/tắt từng tính năng. Một số mục cần mở lại app mới có tác dụng (có ghi chú bên dưới mục đó).

### Xem story ẩn danh
Bật sẵn. Cứ xem story như bình thường. Muốn người đăng biết bạn đã xem: bấm nút 👁 ở góc trên của trình xem story.

### Tải Reels / video
- Khi xem Reels: bấm nút ⬇︎ ở cạnh phải. Video được lưu vào **Ảnh**.
- Trên bảng tin: **nhấn giữ** video → chọn HD hoặc SD.
- Lần đầu tải, iPhone sẽ hỏi quyền **thêm vào Ảnh**: chọn Cho phép.

### Bật/tắt ẩn PYMK, Reels, bài gợi ý
Các bài đã có sẵn trên bảng tin không tự mất. Sau khi đổi cài đặt, **kéo bảng tin xuống để tải lại**.
Facebook chỉ chèn "Những người bạn có thể biết" thỉnh thoảng, nên tắt tuỳ chọn rồi có thể phải chờ một lúc mới thấy lại.

---

## Câu hỏi thường gặp

**Bấm vào app không mở được, hoặc mở xong văng ra ngay?**
- Nếu là lần đầu cài: làm theo mục [bật Chế độ nhà phát triển và tin cậy nhà phát triển](#lần-đầu-mở-app-bật-chế-độ-nhà-phát-triển-và-tin-cậy-nhà-phát-triển).
- Nếu trước đó vẫn dùng bình thường: nhiều khả năng app đã hết hạn 7 ngày. Hãy ký và cài lại.

**Tôi vẫn bị bắt đăng nhập lại mỗi lần mở app?**
Kiểm tra mục *Nâng cao → Giữ đăng nhập (sideload)* đang bật, rồi đăng nhập lại một lần và mở lại app. Nếu vẫn lỗi, hãy [báo lỗi](#báo-lỗi).

**Sau khi cập nhật Facebook, tính năng ngừng hoạt động?**
Mỗi bản Facebook có thể đổi tên các thành phần bên trong. Vào *Cài đặt fbxamer → Nâng cao → Trạng thái hook*: mục màu đỏ là phần cần cập nhật. Hãy mở issue loại **"Facebook bản mới làm hỏng tweak"**.

**Xem ẩn danh có chắc chắn không?**
fbxamer chặn tín hiệu "đã xem" ở nhiều lớp và đã được thử với tài khoản phụ. Tuy vậy Facebook có thể thay đổi bất cứ lúc nào. Nếu cần chắc chắn, hãy tự thử: dùng một tài khoản phụ đăng story, xem bằng tài khoản chính, rồi kiểm tra danh sách người xem.

**"Xoá cache" có làm mất gì không?**
Chỉ xoá ảnh/video Facebook lưu tạm để giải phóng dung lượng. Không đăng xuất, không mất cài đặt. Đừng bấm khi đang tải video.

**Tweak có thu thập dữ liệu của tôi không?**
Không. fbxamer không gửi dữ liệu đi đâu cả. Log chỉ lưu trong máy bạn và chỉ được chia sẻ khi bạn tự bấm *Xuất log*.

---

## Báo lỗi

Vào tab [**Issues**](../../issues/new/choose) → chọn mẫu phù hợp và điền theo hướng dẫn:

- 🐞 **Báo lỗi**: một tính năng không chạy đúng, app bị thoát.
- 🔄 **Facebook bản mới làm hỏng tweak**: sau khi đổi bản Facebook.
- 💡 **Đề xuất tính năng**.

**Cách lấy log** (giúp sửa lỗi nhanh hơn rất nhiều):
1. Làm lại thao tác bị lỗi.
2. Mở cài đặt fbxamer → **Nâng cao → Xuất log** → lưu hoặc chia sẻ file `fbxamer.log`.
3. Kéo thả file vào ô log khi tạo issue.

> 🔒 Log có thể chứa ID story, tên người hoặc nội dung bạn đã chạm (nếu bật *Ghi log thao tác chạm*). Mở file ra xem và **xoá thông tin cá nhân** trước khi gửi. Không bao giờ gửi mật khẩu hay mã đăng nhập.

---

## Đóng góp & phát triển

Mọi đóng góp đều được hoan nghênh. Tài liệu kỹ thuật (cách hoạt động, build, cập nhật hook cho bản Facebook mới, đọc log): [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Giấy phép

- Mã nguồn fbxamer: [MIT](LICENSE).
- Mã của bên thứ ba (fishhook, BSD 3-Clause): xem [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- "Facebook", "Meta", "Reels" là nhãn hiệu của Meta Platforms, Inc. fbxamer không liên kết, không được Meta tài trợ hay xác nhận.

## Cảm ơn

Ý tưởng tham khảo từ [Glow](https://github.com/dayanch96/Glow) và [facebook-no-ads](https://github.com/haoict/facebook-no-ads).
