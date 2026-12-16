// fbxamer — Facebook tweak (sideload). Điểm khởi động.

#import <UIKit/UIKit.h>
#import "FXCompat.h"
#import "FXPrefs.h"
#import "FXFeatures.h"

__attribute__((constructor)) static void FXInit(void) {
    @autoreleasepool {
        FXLog(@"fbxamer loaded into %@ %@",
              [NSBundle mainBundle].bundleIdentifier,
              [NSBundle mainBundle].infoDictionary[@"CFBundleShortVersionString"]);

        if (FXPrefBool(FXKeyAutoClearCache)) FXClearCache();

        // Giữ đăng nhập khi sideload (keychain/app group) — phải gắn trước khi Facebook đọc phiên.
        FXInstallSideloadFix();

        FXLoadFacebookFrameworks();

        // Lớp 1: hook model/manager của Facebook theo bảng (seen, quảng cáo, bảng tin).
        FXInstallTableHooks();
        // Viền story trên máy: gắn chồng lên hook seen của bảng, nên phải sau FXInstallTableHooks.
        FXInstallStoryRing();
        // Lớp 2: chặn mutation seen qua NSURLSession + logger.
        FXInstallNetGuard();
        // UI: nút trong trình xem story, nút tải Reels, nhấn giữ video, lối vào cài đặt.
        FXInstallViewerOverlay();
        FXInstallVideoLongPress();
        FXInstallReelsButton();
        FXInstallLikeConfirm();
        FXInstallStickerSuggest();
        FXInstallFeedAds();
        FXInstallSettingsEntry();
    }
}
