# fbxamer

Tweak cho app **Facebook** trên iOS 15 – 26.x (đã thiết kế cho iOS 26.6.2), cài bằng **sideload IPA**.

Tham khảo: [Glow](https://github.com/dayanch96/Glow) (tính năng, cách inject) và
[facebook-no-ads](https://github.com/haoict/facebook-no-ads) (hook seen/quảng cáo cũ).

## Tính năng

| Nhóm | Tính năng |
|---|---|
| Story | **Xem story ẩn danh với mọi người**: bạn bè, người lạ, người chưa kết bạn hay chưa theo dõi, Page. Viền xanh trên avatar vẫn mất sau khi xem, kể cả người lạ (chỉ đánh dấu trên máy). Có nút 👁 "Đánh dấu đã xem" (hỏi xác nhận trước khi gửi), và không tự chuyển sang story người khác (bật sẵn) |
| Quảng cáo | Ẩn bài "Được tài trợ" trên bảng tin, chặn quảng cáo trong story. Ẩn "Những người bạn có thể biết", bài viết gợi ý và băng chuyền Reels |
| Tải xuống | Nút ⬇︎ nổi ở cạnh phải khi xem Reels/video toàn màn hình: bấm là tải ngay bản tốt nhất (HD > SD > DASH ghép hình + tiếng). Nhấn giữ video trên bảng tin hoặc Reels để tải bản HD/SD. Nút ⬇︎ trong trình xem story để lưu ảnh hoặc video vào Ảnh |
| Sideload | Giữ đăng nhập sau khi tắt app: chuyển keychain access group và app group container của Meta sang của bản đã ký |
| Bảng tin | Ẩn ô "Bạn đang nghĩ gì?", ẩn khay story, **hỏi trước khi thích** (bài viết, video, Reels; bật sẵn), xoá cache |
| Nâng cao | Trạng thái hook, quét class ngay trên máy, nhập hook mới từ clipboard mà không cần build lại, bộ chặn seen qua mạng, log GraphQL |

**Mở cài đặt:** **chạm và giữ 3 ngón** lên màn hình khoảng 1 giây, hoặc chạm nhanh 2 lần bằng 3 ngón. Cử chỉ được bắt trong `UIApplication sendEvent:` nên Facebook không chặn được. Giao diện tự chọn tiếng Việt hoặc tiếng Anh theo ngôn ngữ máy.

> Trả lời, thả cảm xúc hay nhắn tin từ story **vẫn** khiến người đăng biết bạn đã xem.

## Trạng thái với Facebook 589.0.0

Hook đã xác nhận bằng class-dump (chưa thử trên máy):

| Tính năng | Hook | Trạng thái |
|---|---|---|
| Ẩn danh story (mọi người) | Chặn gửi: `FBSnacksBucketsSeenStateManager` ×3, `FBSnacksUnifiedSeenStateMutator` ×3 và `-_markThreadsAsSeen:…:completion:` (8 tham số, hook riêng) | Có hook (đã thử trên máy) |
| Bỏ viền story đã xem (người lạ) | Ghi lại bucket bị chặn ở `_sendSeenThreadIDsWithBucket:session:`; khi trình xem khuất đi, gọi `FBSnacksBucket -setIsSeen:` và `-setHasSeenBucketWithID:lastSeenThreadID:isLastIndex:` (`FBSnacksSurfaceAwareSeenStateWriter`, `FBSnacksBucketSeenStateTracker`) — chỉ trên máy | Có hook (chưa thử trên máy) |
| Không tự chuyển story | `FBSnacksViewerConfiguration -autoForwardDisabled`, `FBSnacksViewerBucketsNavigator -_advanceToNextBucketIfPossibleWithNavigationAction:` (chặn khi không có thao tác chạm trong ~1 giây) | Có hook |
| Quảng cáo trong story | `FBSnacksAdsPaginatingFetcher` (không tải quảng cáo) | Có hook |
| Ẩn ô đăng bài | `FBNewsFeedViewControllerConfiguration -shouldHideCreationBarAndPublisherBar` | Có hook |
| Tải video / story | `VideoContainerView`, `FBVideoPlaybackItem`/`FNFVideoPlaybackItem` HD/SD/DASH, ghi nhận bộ phát qua `-currentVideoPlaybackItem` (`FBVideoPlaybackController`, `FNFVideoPlaybackController`, `FBSnacksVideoManager`) | Có hook |
| Ẩn "Được tài trợ" | Chặn từ nguồn: section quảng cáo của pool bảng tin (`FBCSRDefaultDataSourceModelPoolSection` có ranker `FBNewsFeedSponsoredRanker`) không được cấp bài (`_isWrappedModelAvailableToVend:` → NO, `availableValidCount` → 0). Dự phòng: `-alv2_isSponsored`/`-isAd` của `FBStoryImpressionableView`, `FBMerlinALv2ImpressionableBackingView`, `FBUnifiedImpressionComponentBackingView`; view chỉ có ở quảng cáo (`FBFeedAdsProfileGlimpseTriggerView`, `FBFeedAdHeatmapPassthroughView`) và tiêu đề "Mở trang của nhà quảng cáo"; quét ô đang hiển thị của `FBNewsFeedCollectionView` → ẩn và thu ô | Có hook (chưa thử trên máy) |
| Nút tải Reels | Theo dõi view video toàn màn hình (cùng class với nhấn giữ) | Có hook |
| Giữ đăng nhập | fishhook `SecItem*`, `NSFileManager -containerURLForSecurityApplicationGroupIdentifier:` | Có hook |
| Hỏi trước khi thích | `CKComponentGestureActionForwarder -handleGesture:`, `UIControl -sendAction:to:forEvent:`; nhận diện nút Thích theo tên class/component/nhãn trợ năng | Có hook (chưa thử trên máy; dùng *Ghi log thao tác chạm* để dò nếu chưa bắt được) |
| Quảng cáo trong Reels | Section "Sponsored" của pool Reels/Video (`FBReelsAdsUnifiedRanker`, `FBCSROneSignalDataModelRanker`) — cùng cơ chế chặn từ nguồn | Đã thấy chặn trong log |
| PYMK, băng chuyền Reels, bài gợi ý | Lọc từng bài ở `_isWrappedModelAvailableToVend:` theo `category` + tên loại GraphQL của `node`; section "Shorts" = Reels. Log `feed kind: …` để chỉnh bộ lọc | Có hook (đang hoàn thiện bộ lọc) |
| Khay story | — | **Chưa hỗ trợ** trên 589 |

## Ẩn danh story hoạt động thế nào

Server chỉ biết bạn đã xem story khi app gửi tín hiệu "seen". Tín hiệu này giống nhau dù người đăng là bạn bè hay người lạ. fbxamer chặn tín hiệu ở hai lớp:

1. **Lớp 1: hook ObjC** (`Sources/Features/FXHookTables.m`, kind `seen`). Lớp này thay các method gửi seen của Facebook bằng no-op. Mỗi lời gọi bị chặn được giữ lại, để nút 👁 có thể phát lại khi bạn muốn.
2. **Lớp 2: NetGuard** (`FXSeenNetGuard.m`). Lớp này chặn các request GraphQL có `X-FB-Friendly-Name` khớp mẫu mutation seen, nếu request đó đi qua `NSURLSession`.

Story mở từ trang cá nhân, tìm kiếm, link hay Page có thể dùng **đường gửi seen khác** với khay story trên bảng tin. Vì vậy sau mỗi bản Facebook mới cần kiểm tra lại đủ các đường này (xem mục Kiểm thử).

## Build và cài (GitHub Actions)

1. Đẩy repo này lên GitHub (có thể để private), rồi bật Actions.
2. Chuẩn bị một **IPA Facebook đã giải mã** có link tải trực tiếp.
3. **Dump header** (chạy mỗi khi đổi bản Facebook): vào Actions → *Dump Facebook headers* → Run, dán link IPA, rồi tải artifact `fb-<version>-dump` (gồm `candidates.txt` và `headers.tar.gz`).
4. Cập nhật tên class/method trong `Sources/Features/FXHookTables.m` theo `candidates.txt`.
5. **Build IPA:** Actions → *Build fbxamer* → Run, dán link IPA. Kết quả nằm trong một Release nháp: `fbxamer_FB_<version>.ipa` và file `.deb`.
6. Ký và cài bằng TrollStore, AltStore/SideStore, Sideloadly hoặc chứng chỉ của bạn.

Mỗi lần push, workflow cũng tự build `.deb` để kiểm tra lỗi biên dịch.

### Build local (macOS + Theos)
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
.github/workflows/            build.yml (deb + IPA), dump.yml (class-dump)
```

## Lưu ý

- Chỉ dùng cho tài khoản của bạn. Việc sửa đổi app có thể vi phạm điều khoản của Facebook, nên tài khoản có thể bị giới hạn.
- Tên class/method của Facebook thay đổi theo từng bản. Hook đỏ trong *Trạng thái hook* nghĩa là cần cập nhật bảng hook.
