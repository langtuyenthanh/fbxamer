#import <UIKit/UIKit.h>

// Bảng hook theo tên class/method của Facebook (FXHookTables.m) — cập nhật sau mỗi lần class-dump.
FOUNDATION_EXPORT void FXInstallTableHooks(void);
FOUNDATION_EXPORT NSArray<NSString *> *FXVideoViewClassNames(void);
FOUNDATION_EXPORT NSArray<NSString *> *FXStoryViewerPatterns(void);
FOUNDATION_EXPORT NSArray<NSString *> *FXReelsViewerPatterns(void);

// Lớp 2: chặn mutation "seen" qua NSURLSession + logger.
FOUNDATION_EXPORT void FXInstallNetGuard(void);
FOUNDATION_EXPORT BOOL FXFriendlyNameIsSeenMutation(NSString *name);

// Nút nổi trong trình xem story/Reels (tải xuống, đánh dấu đã xem).
FOUNDATION_EXPORT void FXInstallViewerOverlay(void);

// Nhấn giữ video để tải.
FOUNDATION_EXPORT void FXInstallVideoLongPress(void);
/// Tìm media hiển thị trong `root` và hiện menu tải xuống.
FOUNDATION_EXPORT void FXPresentDownloadMenu(UIView *root, UIView *sourceView);

// Bảng tin / cache.
FOUNDATION_EXPORT unsigned long long FXClearCache(void);

// Lối vào màn hình cài đặt.
FOUNDATION_EXPORT void FXInstallSettingsEntry(void);
FOUNDATION_EXPORT void FXPresentSettings(void);
