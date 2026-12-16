#import <Foundation/Foundation.h>

// Pref keys
#define FXKeyAnonStory        @"anonStory"        // chặn gửi "đã xem" story (mọi người, kể cả người lạ)
#define FXKeyStoryLocalSeen   @"storyLocalSeen"   // vẫn đánh dấu đã xem TRÊN MÁY (mất viền xanh) nhưng không gửi lên server
#define FXKeyMarkSeenButton   @"markSeenButton"   // nút con mắt "Đánh dấu đã xem" trong trình xem story
#define FXKeyDisableAutoNext  @"disableAutoNext"  // không tự chuyển sang story người khác
#define FXKeyNetGuard         @"netGuard"         // lớp 2: chặn request GraphQL seen qua NSURLSession
#define FXKeyNetLogger        @"netLogger"        // ghi log friendly-name GraphQL
#define FXKeySeenPatterns     @"seenPatterns"     // chuỗi, phân tách bằng dấu phẩy

#define FXKeyNoAds            @"noAds"
#define FXKeyNoPYMK           @"noPYMK"
#define FXKeyNoSuggested      @"noSuggested"
#define FXKeyNoReelsCarousel  @"noReelsCarousel"

#define FXKeyDownloadVideo    @"downloadVideo"
#define FXKeyDownloadStory    @"downloadStory"
#define FXKeyReelsButton      @"reelsDownloadButton" // nút ⬇︎ nổi khi xem Reels / video toàn màn hình

#define FXKeyHideComposer     @"hideComposer"
#define FXKeyHideStoriesTray  @"hideStoriesTray"
#define FXKeyLikeConfirm      @"likeConfirm"
#define FXKeyStickerSuggest  @"stickerSuggest"   // gợi ý emoji/sticker khi gõ bình luận
#define FXKeyStickerAnyBox   @"stickerAnyBox"    // gợi ý ở mọi ô nhập chữ (khi ô bình luận chưa được nhận ra)
#define FXKeyAutoClearCache   @"autoClearCache"
#define FXKeyLogTaps          @"logTaps"          // ghi log chuỗi view dưới ngón tay (dò nút Thích…)

#define FXKeySideloadFix      @"sideloadFix"      // sửa keychain/app group để không bị đăng xuất khi sideload

#define FXKeyWelcomeShown     @"welcomeShownV2"
#define FXKeyCustomHooks      @"customHooksJSON"  // JSON hook bổ sung, nhập từ clipboard

FOUNDATION_EXPORT NSString *const FXPrefsChangedNotification;

FOUNDATION_EXPORT BOOL FXPrefBool(NSString *key);
FOUNDATION_EXPORT void FXSetPrefBool(NSString *key, BOOL value);
FOUNDATION_EXPORT NSString *FXPrefString(NSString *key);
FOUNDATION_EXPORT void FXSetPrefString(NSString *key, NSString *value);
FOUNDATION_EXPORT void FXResetPrefs(void);

/// Thư mục Documents/fbxamer (log, export).
FOUNDATION_EXPORT NSString *FXSupportDirectory(void);
