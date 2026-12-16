#import <UIKit/UIKit.h>

// Bảng hook theo tên class/method của Facebook (FXHookTables.m) — cập nhật sau mỗi lần class-dump.
FOUNDATION_EXPORT void FXInstallTableHooks(void);
FOUNDATION_EXPORT NSArray<NSString *> *FXVideoViewClassNames(void);
FOUNDATION_EXPORT NSArray<NSString *> *FXStoryViewerPatterns(void);

// Lớp 2: chặn mutation "seen" qua NSURLSession + logger.
FOUNDATION_EXPORT void FXInstallNetGuard(void);
FOUNDATION_EXPORT BOOL FXFriendlyNameIsSeenMutation(NSString *name);

/// Tag của cụm nút fbxamer trong trình xem story.
#define FX_OVERLAY_TAG 0xF8A3E5

// Nút nổi trong trình xem story (tải xuống, đánh dấu đã xem).
FOUNDATION_EXPORT void FXInstallViewerOverlay(void);

// Nhấn giữ video để tải.
FOUNDATION_EXPORT void FXInstallVideoLongPress(void);
/// Tìm media hiển thị trong `root` và hiện menu tải xuống.
FOUNDATION_EXPORT void FXPresentDownloadMenu(UIView *root, UIView *sourceView);
/// Tải ngay bản tốt nhất (HD > SD > DASH > ảnh), không hiện menu.
FOUNDATION_EXPORT void FXDownloadBestMedia(UIView *root, UIView *sourceView);

// Nút ⬇︎ nổi khi đang xem Reels / video toàn màn hình.
FOUNDATION_EXPORT void FXInstallReelsButton(void);
/// Gọi từ hook didMoveToWindow của view video để nút Reels biết view nào đang có.
FOUNDATION_EXPORT void FXTrackVideoView(UIView *view);

// Bỏ viền story đã xem trên máy (không gửi seen).
FOUNDATION_EXPORT void FXInstallStoryRing(void);
FOUNDATION_EXPORT void FXStoryRingNoteViewController(UIViewController *vc);
FOUNDATION_EXPORT void FXStoryRingFlush(void);

// Ẩn bài "Được tài trợ" trên bảng tin.
FOUNDATION_EXPORT void FXInstallFeedAds(void);

// Hỏi xác nhận trước khi Thích.
FOUNDATION_EXPORT void FXInstallLikeConfirm(void);
/// Ghi log chuỗi view dưới ngón tay khi bật "Ghi log thao tác chạm".
FOUNDATION_EXPORT void FXLogTapTarget(UIView *view);

// Gợi ý emoji/sticker khi gõ bình luận (FXStickerSuggest.m).
FOUNDATION_EXPORT void FXInstallStickerSuggest(void);
/// Ý định từ cuối đoạn đang gõ: "laugh", "love", "sad", "wow", "angry", "congrats", "thanks", "agree" hoặc nil.
FOUNDATION_EXPORT NSString *FXStickerIntentForText(NSString *text);
FOUNDATION_EXPORT NSArray<NSString *> *FXStickerSuggestionsForIntent(NSString *intent);

// Sideload: keychain access group + app group container (giữ đăng nhập sau khi tắt app).
FOUNDATION_EXPORT void FXInstallSideloadFix(void);

// Bảng tin / cache.
FOUNDATION_EXPORT unsigned long long FXClearCache(void);

// Lối vào màn hình cài đặt.
FOUNDATION_EXPORT void FXInstallSettingsEntry(void);
FOUNDATION_EXPORT void FXPresentSettings(void);
/// Số giây kể từ lần cuối người dùng chạm màn hình (dùng để phân biệt tự chuyển story với thao tác tay).
FOUNDATION_EXPORT double FXSecondsSinceLastTouch(void);
