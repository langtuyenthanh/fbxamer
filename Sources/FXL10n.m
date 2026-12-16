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
        @"StoryLocalSeen": @"Bỏ viền story đã xem trên máy",
        @"StoryLocalSeen.Sub": @"Viền xanh quanh avatar mất đi sau khi xem (cả người lạ) nhưng không gửi \"đã xem\" lên Facebook",
        @"MarkSeenButton": @"Nút \"Đánh dấu đã xem\"",
        @"MarkSeenButton.Sub": @"Hiện nút con mắt trong trình xem story để chủ động gửi đã xem",
        @"DisableAutoNext": @"Không tự chuyển story người khác",
        @"DisableAutoNext.Sub": @"Dừng lại khi hết story của một người. Vuốt hoặc chạm để sang người tiếp theo",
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
        @"ReelsDownloadButton": @"Nút tải trên Reels",
        @"ReelsDownloadButton.Sub": @"Nút ⬇︎ ở cạnh phải khi xem Reels hoặc video toàn màn hình. Bấm là tải ngay bản tốt nhất",
        @"DownloadStory": @"Tải story",
        @"DownloadStory.Sub": @"Nút tải trong trình xem story",

        @"Section.Feed": @"Bảng tin",
        @"HideComposer": @"Ẩn ô \"Bạn đang nghĩ gì?\"",
        @"HideStoriesTray": @"Ẩn khay story trên bảng tin",
        @"LikeConfirm": @"Hỏi trước khi thích",
        @"LikeConfirm.Sub": @"Hiện hộp xác nhận khi bấm Thích bài viết, video, Reels để tránh bấm nhầm. Nhấn giữ để chọn cảm xúc vẫn như cũ",
        @"StickerSuggest": @"Gợi ý emoji khi bình luận",
        @"StickerSuggest.Sub": @"Gõ \"kkk\", \"haha\", \"chúc mừng\"… sẽ hiện thanh emoji và câu bình luận phù hợp phía trên ô bình luận. Bấm để chèn",
        @"StickerAnyBox": @"Gợi ý ở mọi ô nhập chữ",
        @"StickerAnyBox.Sub": @"Bật khi thanh gợi ý không hiện trong ô bình luận (ô chưa được nhận ra), rồi Xuất log",
        @"AutoClearCache": @"Tự xoá cache khi mở app",
        @"ClearCache": @"Xoá cache ngay",
        @"CacheCleared": @"Đã xoá %@",

        @"Section.Advanced": @"Nâng cao",
        @"NetGuard": @"Chặn seen qua mạng (dự phòng)",
        @"NetGuard.Sub": @"Chặn request GraphQL đánh dấu đã xem story",
        @"SideloadFix": @"Giữ đăng nhập (sideload)",
        @"SideloadFix.Sub": @"Sửa keychain/app group để không phải đăng nhập lại mỗi lần mở app. Cần khởi động lại app",
        @"SeenPatterns": @"Mẫu tên mutation seen",
        @"SeenPatterns.Msg": @"Các chuỗi con (phân tách bằng dấu phẩy) của X-FB-Friendly-Name cần chặn",
        @"NetLogger": @"Ghi log GraphQL",
        @"NetLogger.Sub": @"Ghi friendly-name để tìm mutation seen mới",
        @"LogTaps": @"Ghi log thao tác chạm",
        @"LogTaps.Sub": @"Ghi class/nhãn của view dưới ngón tay. Bật khi một nút (ví dụ Thích) chưa được nhận ra, rồi Xuất log",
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
        @"Merging": @"Đang ghép hình và tiếng…",
        @"Saved": @"Đã lưu vào Ảnh",
        @"NoMedia": @"Không tìm thấy media để tải.",
        @"PhotosDenied": @"Hãy cho phép Facebook thêm ảnh trong Cài đặt > Quyền riêng tư > Ảnh.",

        @"MarkSeen": @"Đánh dấu đã xem",
        @"MarkedSeen": @"Đã gửi \"đã xem\" (%lu)",
        @"MarkSeenArmed": @"Story tiếp theo bạn xem trong lần này sẽ được tính là đã xem",
        @"MarkSeenAlready": @"Đã bật gửi \"đã xem\" cho lần xem này",
        @"MarkSeen.Confirm.Title": @"Đánh dấu đã xem?",
        @"MarkSeen.Confirm.Msg": @"Người đăng sẽ thấy bạn trong danh sách người xem. Các story bạn xem tiếp cho tới khi đóng trình xem cũng được tính là đã xem. Không thể hoàn tác.",

        @"LikeConfirm.Title": @"Thích nội dung này?",
        @"LikeConfirm.Yes": @"Thích",

        @"Welcome.Title": @"fbxamer đã sẵn sàng",
        @"Welcome.Msg": @"Mở cài đặt fbxamer: chạm và GIỮ 3 ngón lên màn hình khoảng 1 giây (hoặc chạm nhanh 2 lần bằng 3 ngón).",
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
        @"StoryLocalSeen": @"Clear seen story rings locally",
        @"StoryLocalSeen.Sub": @"The ring around the avatar goes away after watching (strangers too), without sending \"seen\" to Facebook",
        @"MarkSeenButton": @"\"Mark as seen\" button",
        @"MarkSeenButton.Sub": @"Show an eye button in the story viewer to send seen on demand",
        @"DisableAutoNext": @"Don't auto-advance to next person",
        @"DisableAutoNext.Sub": @"Stop when someone's stories end. Swipe or tap to go to the next person",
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
        @"ReelsDownloadButton": @"Download button on Reels",
        @"ReelsDownloadButton.Sub": @"A ⬇︎ button on the right edge while watching Reels or full-screen video. Tap to download the best quality right away",
        @"DownloadStory": @"Download stories",
        @"DownloadStory.Sub": @"Download button in the story viewer",

        @"Section.Feed": @"Feed",
        @"HideComposer": @"Hide \"What's on your mind?\"",
        @"HideStoriesTray": @"Hide stories tray in feed",
        @"LikeConfirm": @"Confirm before liking",
        @"LikeConfirm.Sub": @"Ask before a Like on posts, videos and Reels goes through. Long-press reactions are unchanged",
        @"StickerSuggest": @"Emoji suggestions in comments",
        @"StickerSuggest.Sub": @"Typing \"lol\", \"haha\", \"congrats\"… shows matching emoji and comment ideas above the comment box. Tap to insert",
        @"StickerAnyBox": @"Suggest in every text box",
        @"StickerAnyBox.Sub": @"Turn on if the bar doesn't appear in the comment box (box not recognized), then Export logs",
        @"AutoClearCache": @"Clear cache on launch",
        @"ClearCache": @"Clear cache now",
        @"CacheCleared": @"Cleared %@",

        @"Section.Advanced": @"Advanced",
        @"NetGuard": @"Network seen blocker (fallback)",
        @"NetGuard.Sub": @"Block GraphQL requests that mark stories as seen",
        @"SideloadFix": @"Stay logged in (sideload)",
        @"SideloadFix.Sub": @"Fix keychain/app group access so you don't have to log in on every launch. Restart the app to apply",
        @"SeenPatterns": @"Seen mutation patterns",
        @"SeenPatterns.Msg": @"Comma-separated substrings of X-FB-Friendly-Name to block",
        @"NetLogger": @"Log GraphQL requests",
        @"NetLogger.Sub": @"Record friendly names to find new seen mutations",
        @"LogTaps": @"Log taps",
        @"LogTaps.Sub": @"Record class/labels of the view under your finger. Turn on when a button (e.g. Like) isn't recognized, then Export logs",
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
        @"Merging": @"Merging video and audio…",
        @"Saved": @"Saved to Photos",
        @"NoMedia": @"No downloadable media found.",
        @"PhotosDenied": @"Allow Facebook to add photos in Settings > Privacy > Photos.",

        @"MarkSeen": @"Mark as seen",
        @"MarkedSeen": @"Sent \"seen\" (%lu)",
        @"MarkSeenArmed": @"Stories you watch next in this session will count as seen",
        @"MarkSeenAlready": @"Seen is already being sent for this session",
        @"MarkSeen.Confirm.Title": @"Mark as seen?",
        @"MarkSeen.Confirm.Msg": @"The owner will see you in their viewer list. Stories you watch until you close the viewer will also count as seen. This can't be undone.",

        @"LikeConfirm.Title": @"Like this?",
        @"LikeConfirm.Yes": @"Like",

        @"Welcome.Title": @"fbxamer is ready",
        @"Welcome.Msg": @"Open fbxamer settings: touch and HOLD with three fingers for about a second (or double-tap with three fingers).",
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
