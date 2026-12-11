#import "FXL10n.h"

static NSDictionary<NSString *, NSString *> *FXStringsVI(void) {
    return @{
        @"Title": @"fbxamer",
        @"Done": @"Xong",
        @"Cancel": @"Huỷ",
        @"OK": @"OK",
        @"Error": @"Lỗi",

        @"Section.Stories": @"Story",
        @"AnonStory": @"Xem story ẩn danh",
        @"AnonStory.Sub": @"Không gửi \"đã xem\" cho bất kỳ ai: bạn bè, người lạ, người chưa theo dõi, Page",
        @"MarkSeenButton": @"Nút \"Đánh dấu đã xem\"",
        @"MarkSeenButton.Sub": @"Hiện nút con mắt trong trình xem story để chủ động gửi đã xem",
        @"DisableAutoNext": @"Không tự chuyển story người khác",
        @"DisableAutoNext.Sub": @"Dừng lại khi hết story của một người",
        @"Stories.Footer": @"Lưu ý: trả lời, thả cảm xúc hoặc nhắn tin từ story vẫn khiến người đăng biết bạn đã xem.",

        @"Section.Ads": @"Quảng cáo & gợi ý",
        @"NoAds": @"Chặn quảng cáo",
        @"NoAds.Sub": @"Bảng tin, Reels, story, video",
        @"NoPYMK": @"Ẩn \"Những người bạn có thể biết\"",
        @"NoSuggested": @"Ẩn bài viết gợi ý",
        @"NoSuggested.Sub": @"Cần theo dõi đủ nhiều để bảng tin không trống",
        @"NoReelsCarousel": @"Ẩn băng chuyền Reels trên bảng tin",

        @"Section.Download": @"Tải xuống",
        @"DownloadVideo": @"Tải video",
        @"DownloadVideo.Sub": @"Nhấn giữ video trên bảng tin / Reels",
        @"DownloadStory": @"Tải story",
        @"DownloadStory.Sub": @"Nút tải trong trình xem story",

        @"Section.Feed": @"Bảng tin",
        @"HideComposer": @"Ẩn ô \"Bạn đang nghĩ gì?\"",
        @"HideStoriesTray": @"Ẩn khay story trên bảng tin",
        @"LikeConfirm": @"Hỏi trước khi thích",
        @"AutoClearCache": @"Tự xoá cache khi mở app",
        @"ClearCache": @"Xoá cache ngay",
        @"CacheCleared": @"Đã xoá %@",

        @"Section.Advanced": @"Nâng cao",
        @"NetGuard": @"Chặn seen qua mạng (dự phòng)",
        @"NetGuard.Sub": @"Chặn request GraphQL đánh dấu đã xem story",
        @"SeenPatterns": @"Mẫu tên mutation seen",
        @"SeenPatterns.Msg": @"Các chuỗi con (phân tách bằng dấu phẩy) của X-FB-Friendly-Name cần chặn",
        @"NetLogger": @"Ghi log GraphQL",
        @"NetLogger.Sub": @"Ghi friendly-name để tìm mutation seen mới",
        @"HookStatus": @"Trạng thái hook",
        @"ScanClasses": @"Quét class liên quan story/seen",
        @"Scanning": @"Đang quét…",
        @"ImportHooks": @"Nhập hook từ clipboard (JSON)",
        @"ImportHooks.OK": @"Đã nhập %lu hook. Khởi động lại Facebook để áp dụng.",
        @"ImportHooks.Bad": @"Clipboard không chứa JSON hook hợp lệ.",
        @"ExportLogs": @"Xuất log",
        @"ResetPrefs": @"Khôi phục mặc định",
        @"Advanced.Footer": @"Hook xanh = đã gắn thành công. Hook đỏ = class/method không có trong bản Facebook này.",

        @"Download": @"Tải xuống",
        @"DownloadHD": @"Tải video HD",
        @"DownloadSD": @"Tải video SD",
        @"DownloadVideoGeneric": @"Tải video",
        @"SaveImage": @"Lưu ảnh",
        @"Downloading": @"Đang tải… %d%%",
        @"Saved": @"Đã lưu vào Ảnh",
        @"NoMedia": @"Không tìm thấy media để tải.",
        @"PhotosDenied": @"Hãy cho phép Facebook thêm ảnh trong Cài đặt > Quyền riêng tư > Ảnh.",

        @"MarkSeen": @"Đánh dấu đã xem",
        @"MarkedSeen": @"Đã gửi \"đã xem\" (%lu)",
        @"MarkSeenArmed": @"Story tiếp theo bạn xem trong lần này sẽ được tính là đã xem",

        @"LikeConfirm.Title": @"Thích bài viết này?",
        @"LikeConfirm.Yes": @"Thích",

        @"Welcome.Title": @"fbxamer đã sẵn sàng",
        @"Welcome.Msg": @"Mở cài đặt fbxamer bằng cách nhấn giữ một tab bất kỳ ở thanh dưới, hoặc chạm 2 lần bằng 3 ngón.",
        @"Restart": @"Khởi động lại app để áp dụng đầy đủ.",
    };
}

static NSDictionary<NSString *, NSString *> *FXStringsEN(void) {
    return @{
        @"Title": @"fbxamer",
        @"Done": @"Done",
        @"Cancel": @"Cancel",
        @"OK": @"OK",
        @"Error": @"Error",

        @"Section.Stories": @"Stories",
        @"AnonStory": @"Watch stories anonymously",
        @"AnonStory.Sub": @"Never send \"seen\" to anyone: friends, strangers, non-followed people, Pages",
        @"MarkSeenButton": @"\"Mark as seen\" button",
        @"MarkSeenButton.Sub": @"Show an eye button in the story viewer to send seen on demand",
        @"DisableAutoNext": @"Don't auto-advance to next person",
        @"DisableAutoNext.Sub": @"Stop when someone's stories end",
        @"Stories.Footer": @"Note: replying, reacting or messaging from a story still lets the owner know you saw it.",

        @"Section.Ads": @"Ads & suggestions",
        @"NoAds": @"Remove ads",
        @"NoAds.Sub": @"Feed, Reels, stories, videos",
        @"NoPYMK": @"Hide \"People you may know\"",
        @"NoSuggested": @"Hide suggested posts",
        @"NoSuggested.Sub": @"Needs enough follows to keep the feed populated",
        @"NoReelsCarousel": @"Hide Reels carousel in feed",

        @"Section.Download": @"Download",
        @"DownloadVideo": @"Download videos",
        @"DownloadVideo.Sub": @"Long press a video in feed / Reels",
        @"DownloadStory": @"Download stories",
        @"DownloadStory.Sub": @"Download button in the story viewer",

        @"Section.Feed": @"Feed",
        @"HideComposer": @"Hide \"What's on your mind?\"",
        @"HideStoriesTray": @"Hide stories tray in feed",
        @"LikeConfirm": @"Confirm before liking",
        @"AutoClearCache": @"Clear cache on launch",
        @"ClearCache": @"Clear cache now",
        @"CacheCleared": @"Cleared %@",

        @"Section.Advanced": @"Advanced",
        @"NetGuard": @"Network seen blocker (fallback)",
        @"NetGuard.Sub": @"Block GraphQL requests that mark stories as seen",
        @"SeenPatterns": @"Seen mutation patterns",
        @"SeenPatterns.Msg": @"Comma-separated substrings of X-FB-Friendly-Name to block",
        @"NetLogger": @"Log GraphQL requests",
        @"NetLogger.Sub": @"Record friendly names to find new seen mutations",
        @"HookStatus": @"Hook status",
        @"ScanClasses": @"Scan story/seen related classes",
        @"Scanning": @"Scanning…",
        @"ImportHooks": @"Import hooks from clipboard (JSON)",
        @"ImportHooks.OK": @"Imported %lu hooks. Restart Facebook to apply.",
        @"ImportHooks.Bad": @"Clipboard does not contain valid hook JSON.",
        @"ExportLogs": @"Export logs",
        @"ResetPrefs": @"Reset to defaults",
        @"Advanced.Footer": @"Green = hook installed. Red = class/method not present in this Facebook build.",

        @"Download": @"Download",
        @"DownloadHD": @"Download HD video",
        @"DownloadSD": @"Download SD video",
        @"DownloadVideoGeneric": @"Download video",
        @"SaveImage": @"Save image",
        @"Downloading": @"Downloading… %d%%",
        @"Saved": @"Saved to Photos",
        @"NoMedia": @"No downloadable media found.",
        @"PhotosDenied": @"Allow Facebook to add photos in Settings > Privacy > Photos.",

        @"MarkSeen": @"Mark as seen",
        @"MarkedSeen": @"Sent \"seen\" (%lu)",
        @"MarkSeenArmed": @"Stories you watch next in this session will count as seen",

        @"LikeConfirm.Title": @"Like this post?",
        @"LikeConfirm.Yes": @"Like",

        @"Welcome.Title": @"fbxamer is ready",
        @"Welcome.Msg": @"Open fbxamer settings by long-pressing any tab in the bottom bar, or double-tap with three fingers.",
        @"Restart": @"Restart the app to fully apply.",
    };
}

NSString *FXL(NSString *key) {
    static NSDictionary *table;
    static NSDictionary *fallback;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *lang = [NSLocale preferredLanguages].firstObject ?: @"en";
        fallback = FXStringsEN();
        table = [lang hasPrefix:@"vi"] ? FXStringsVI() : fallback;
    });
    return table[key] ?: fallback[key] ?: key;
}
