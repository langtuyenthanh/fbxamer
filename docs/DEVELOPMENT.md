# Tài liệu cho người phát triển

Tài liệu này dành cho người sửa code hoặc cập nhật tweak cho bản Facebook mới. Người chỉ muốn cài đặt
thì đọc [README](../README.md).

## Quy tắc bản quyền (đọc trước khi đóng góp)

Repo này là open source (MIT), nên **không được** đưa vào repo, Release hay artifact công khai:

- IPA Facebook (gốc hay đã chèn tweak), file chạy, framework, ảnh hay tài nguyên trích từ app Facebook.
- Header class-dump hoặc danh sách method trích từ Facebook (`dump/`, `headers.tar.gz`, `candidates.txt`).
- Log chứa thông tin cá nhân (tên, ID người dùng, nội dung bài viết).

Tên class/method của Facebook xuất hiện trong mã nguồn chỉ để tương tác với app trên máy người dùng.
Workflow `dump.yml` chỉ chạy trong repo **private**; `build.yml` chỉ tạo IPA trong Release **nháp**.

## Phát hành bản mới

1. Tăng `Version` trong `control`.
2. Tạo và đẩy tag: `git tag v0.2.0 && git push origin v0.2.0`.
3. Workflow `release.yml` build và tạo Release công khai gồm `fbxamer_v0.2.0.deb` và `fbxamer_v0.2.0.dylib`.

## Trạng thái với Facebook 589.0.0

Hook đã xác nhận bằng class-dump. Cột "Trạng thái" ghi mức đã kiểm chứng trên máy thật:

| Tính năng | Hook | Trạng thái |
|---|---|---|
| Ẩn danh story (mọi người) | Chặn gửi: `FBSnacksBucketsSeenStateManager` ×3, `FBSnacksUnifiedSeenStateMutator` ×3 và `-_markThreadsAsSeen:…:completion:` (8 tham số, hook riêng) | Có hook (đã thử trên máy) |
| Bỏ viền story đã xem (người lạ) | Ghi lại bucket bị chặn ở `_sendSeenThreadIDsWithBucket:session:`; khi trình xem khuất đi, gọi `FBSnacksBucket -setIsSeen:` và `-setHasSeenBucketWithID:lastSeenThreadID:isLastIndex:`; khay story đọc fragment GraphQL nên thay thêm `localOverrideSeenState…`/`cappedUnseenThreadCountValue` qua `+[FBMemModelObject resolveInstanceMethod:]` — chỉ trên máy | **Đang thử nghiệm** (viền chưa mất trên máy thật ở các bản trước) |
| Không tự chuyển story | `FBSnacksViewerConfiguration -autoForwardDisabled`, `FBSnacksViewerBucketsNavigator -_advanceToNextBucketIfPossibleWithNavigationAction:` (chặn khi không có thao tác chạm trong ~1 giây) | Có hook |
| Quảng cáo trong story | `FBSnacksAdsPaginatingFetcher` (không tải quảng cáo) | Có hook |
| Ẩn ô đăng bài | `FBNewsFeedViewControllerConfiguration -shouldHideCreationBarAndPublisherBar` | Có hook |
| Tải video / story | `VideoContainerView`, `FBVideoPlaybackItem`/`FNFVideoPlaybackItem` HD/SD/DASH, ghi nhận bộ phát qua `-currentVideoPlaybackItem` (`FBVideoPlaybackController`, `FNFVideoPlaybackController`, `FBSnacksVideoManager`) | Có hook |
| Ẩn "Được tài trợ" | Chặn từ nguồn: section quảng cáo của pool bảng tin (`FBCSRDefaultDataSourceModelPoolSection` có ranker `FBNewsFeedSponsoredRanker`) không được cấp bài (`_isWrappedModelAvailableToVend:` → NO, `availableValidCount` → 0). Dự phòng: `-alv2_isSponsored`/`-isAd` của `FBStoryImpressionableView`, `FBMerlinALv2ImpressionableBackingView`, `FBUnifiedImpressionComponentBackingView`; view chỉ có ở quảng cáo (`FBFeedAdsProfileGlimpseTriggerView`, `FBFeedAdHeatmapPassthroughView`) và tiêu đề "Mở trang của nhà quảng cáo"; quét ô đang hiển thị của `FBNewsFeedCollectionView` → ẩn và thu ô | Đã thử trên máy |
| Nút tải Reels | Theo dõi view video toàn màn hình (cùng class với nhấn giữ), kể cả video ngang trong trang Reels | Đã thử trên máy |
| Giữ đăng nhập | fishhook `SecItem*`, `NSFileManager -containerURLForSecurityApplicationGroupIdentifier:` | Có hook |
| Hỏi trước khi thích | `CKComponentGestureActionForwarder -handleGesture:`, `UIControl -sendAction:to:forEvent:`; nhận diện nút Thích theo tên class/component/nhãn trợ năng | Có hook (chưa thử trên máy; dùng *Ghi log thao tác chạm* để dò nếu chưa bắt được) |
| Quảng cáo trong Reels | Section "Sponsored" của pool Reels/Video (`FBReelsAdsUnifiedRanker`, `FBCSROneSignalDataModelRanker`) — cùng cơ chế chặn từ nguồn | Đã thấy chặn trong log |
| PYMK, băng chuyền Reels, bài gợi ý | Lọc từng bài ở `_isWrappedModelAvailableToVend:` theo `category` + tên loại GraphQL của `node` (`PaginatedPeopleYouMayKnowFeedUnit`, `ShowcaseFeedUnit`/`FB_SHORTS`); section "Shorts" = Reels. Log `feed kind: …`, `feed filter: …` | PYMK, Reels: đã thử trên máy. Bài gợi ý: chưa xác nhận. `FBShortsMidCardFeedUnit` chưa lọc |
| Gợi ý emoji khi bình luận | Không swizzle: nghe `UITextView`/`UITextField` …DidBeginEditing/DidChange; ô bình luận là `FBGrowingTextView` có delegate `FBCommentComposerGrowingTextViewComponentController` (dự phòng: tên class chuỗi view cha `comment`/`reply`, `-placeholderText`/nhãn trợ năng `bình luận`/`trả lời`). Chèn bằng `-insertText:`. Gợi ý theo nội dung bài lấy từ `FXCommentContextSuggestions` (nếu có) qua `dlsym`. Chip "Sticker 🔎" mở bảng sticker thật: ghi nhận `FBCommentComposerStickerButtonComponentController` qua `-didMount`/`-willUnmount`, gọi `-didReceiveTap:`. Chưa tự chọn sticker cụ thể | **Đang thử nghiệm** (chưa build, chưa thử trên máy) |
| Khay story | — | **Chưa hỗ trợ** trên 589 |

## Ẩn danh story hoạt động thế nào

Server chỉ biết bạn đã xem story khi app gửi tín hiệu "seen". Tín hiệu này giống nhau dù người đăng là bạn bè hay người lạ. fbxamer chặn tín hiệu ở hai lớp:

1. **Lớp 1: hook ObjC** (`Sources/Features/FXHookTables.m`, kind `seen`). Lớp này thay các method gửi seen của Facebook bằng no-op. Mỗi lời gọi bị chặn được giữ lại, để nút 👁 có thể phát lại khi bạn muốn.
2. **Lớp 2: NetGuard** (`FXSeenNetGuard.m`). Lớp này chặn các request GraphQL có `X-FB-Friendly-Name` khớp mẫu mutation seen, nếu request đó đi qua `NSURLSession`.

Story mở từ trang cá nhân, tìm kiếm, link hay Page có thể dùng **đường gửi seen khác** với khay story trên bảng tin. Vì vậy sau mỗi bản Facebook mới cần kiểm tra lại đủ các đường này (xem mục Kiểm thử).

## Build

### GitHub Actions

- Mỗi lần push/PR: `build.yml` build `.deb` để kiểm tra lỗi biên dịch.
- Chạy tay *Build fbxamer* với link IPA Facebook đã giải mã của bạn: tạo IPA đã chèn tweak trong một
  **Release nháp** (chỉ chủ repo thấy). Không publish release đó.

### Dump header khi Facebook ra bản mới

Làm trong một **bản sao private** của repo (header là nội dung trích từ Facebook):

1. Actions → *Dump Facebook headers* → Run, dán link IPA đã giải mã.
2. Tải artifact `fb-<version>-dump` (gồm `candidates.txt` và `headers.tar.gz`).
3. Cập nhật tên class/method trong `Sources/Features/FXHookTables.m` và các file trong `Sources/Features/`.
4. Xoá artifact khi xong.

### Build trên máy (macOS + Theos)

```bash
make package FINALPACKAGE=1
```

## Cập nhật hook không cần build lại

Vào Cài đặt fbxamer → Nâng cao:

1. Chọn **Quét class liên quan story/seen**. Thao tác này tạo `scan.txt` kèm danh sách JSON ứng viên.
2. Chép JSON đã chọn lọc vào clipboard, rồi chọn **Nhập hook từ clipboard**. Ví dụ:
   ```json
   [{"cls":"FBSnacksBucketsSeenStateManager","sel":"_sendSeenThreadIDsWithBucket:session:","kind":"seen","pref":"anonStory"}]
   ```
   `kind` có thể là: `seen`, `seen-local`, `noop`, `yes`, `ad`, `pymk`, `suggested`, `reels`, `feed`, `confirm`, `auto` (bỏ qua lời gọi khi người dùng không chạm màn hình).
3. Bật **Ghi log GraphQL**, xem vài story, rồi chọn **Xuất log**. Các dòng `[net] … <friendly-name>` cho biết tên mutation seen. Thêm tên đó vào **Mẫu tên mutation seen**.

## Kiểm thử ẩn danh

1. Dùng một tài khoản phụ **B** đăng story công khai. B **không** là bạn bè và **không** theo dõi tài khoản chính **A**.
2. Trên A (có fbxamer), xem story của B qua từng đường:
   - khay story trên bảng tin
   - trang cá nhân của B
   - tìm kiếm
   - link chia sẻ
   - story của một Page lạ
3. Sau 5–10 phút, mở danh sách người xem trên B: **A không được có trong danh sách**.
4. Lặp lại với một người bạn và một người đang theo dõi.
5. Đối chứng:
   - Tắt "Xem story ẩn danh" rồi xem lại: A phải xuất hiện.
   - Bấm 👁: A phải xuất hiện.

## Đọc log

Log nằm ở `Documents/fbxamer/fbxamer.log` trong app (Cài đặt fbxamer → Xuất log). Mỗi dòng có tiền tố
theo tính năng:

| Tiền tố | Tính năng | File |
|---|---|---|
| `hooked …`, `blocked seen:`, `low-level seen hook`, `replayed` | Ẩn danh story, nút 👁 | `FXHookEngine.m`, `Features/FXHookTables.m`, `Features/FXViewerOverlay.m` |
| `ring:` | Bỏ viền story đã xem | `Features/FXStoryRing.m` |
| `blocked auto` / `allowed …` | Không tự chuyển story | `FXHookEngine.m` (kind `auto`) |
| `ads:` | Chặn quảng cáo (pool + view) | `Features/FXFeedAds.m` |
| `feed kind:`, `feed filter:` | PYMK, băng chuyền Reels, bài gợi ý | `Features/FXFeedAds.m` |
| `reels button:` | Nút tải Reels | `Features/FXReelsButton.m` |
| `download resolve:` | Tải video/story | `Features/FXDownload.m` |
| `[tap]`, `[tap-ctl]` | Ghi log thao tác chạm, hỏi trước khi thích | `Features/FXLikeConfirm.m` |
| `sticker:` | Gợi ý emoji khi bình luận (`text box … comment=…` cho biết ô có được nhận là ô bình luận; `controls near …` liệt kê nút quanh ô để tìm nút sticker/GIF) | `Features/FXStickerSuggest.m` |
| `keychain access group` | Giữ đăng nhập | `Features/FXSideloadFix.m` |
| `[net]` | Log GraphQL, NetGuard | `Features/FXSeenNetGuard.m` |

## Cấu trúc

```
Sources/
  Tweak.m                     khởi động
  FXHookEngine.{h,m}          engine hook theo bảng (seen/noop/filter/confirm), phát lại lời gọi seen
  FXCompat.{h,m}              swizzle, getter an toàn, nạp framework FB, log
  FXPrefs / FXL10n / FXUI     cài đặt, chuỗi vi/en, toast/alert/HUD
  FXFeedFilter.{h,m}          nhận diện quảng cáo/PYMK/gợi ý/Reels
  Vendor/fishhook.{c,h}       rebind hàm C (SecItem*) cho bản sửa đăng nhập
  Features/                   bảng hook, NetGuard, nút trong trình xem, nút tải Reels, tải media, cache, sửa lỗi sideload
  UI/                         màn hình cài đặt, lối vào
.github/workflows/            build.yml (deb; IPA nháp khi chạy tay), release.yml (tag v* → .deb/.dylib), dump.yml (class-dump, chỉ repo private)
.github/ISSUE_TEMPLATE/       mẫu báo lỗi / đề xuất / Facebook bản mới
CLAUDE.md                     hướng dẫn cho AI khi sửa lỗi từ issue
```
