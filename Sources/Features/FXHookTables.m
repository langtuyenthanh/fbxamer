// =====================================================================================
//  BẢNG HOOK CỦA FACEBOOK
//
//  Tên class/method dưới đây PHẢI được xác nhận bằng class-dump của đúng bản Facebook
//  đang dùng (chạy workflow "Dump Facebook headers", xem README). Hook nào không tồn tại
//  sẽ hiện màu đỏ trong Cài đặt fbxamer > Nâng cao > Trạng thái hook và bị bỏ qua an toàn.
//
//  Có thể thêm hook mà không cần build lại: Cài đặt > Nâng cao > Nhập hook từ clipboard, JSON:
//    [{"cls":"FBSomeSeenManager","sel":"sendSeenForBucket:","kind":"seen","pref":"anonStory"}]
//  kind: seen | noop | yes | ad | pymk | suggested | reels | feed | confirm
// =====================================================================================

#import "FXFeatures.h"
#import "FXHookEngine.h"
#import "FXPrefs.h"

// Gợi ý từ Facebook 589.0.0 (ipa-decrypt/fb.ipa, chỉ lấy từ chuỗi selector, CHƯA rõ thuộc class nào —
// cần xác nhận bằng dump.yml hoặc "Quét class" trên máy trước khi thêm vào bảng):
//   _attemptSendSeenStateAndHandleResponse:bucket:bucketToStoryCardIdFilters:idempotenceToken:
//   markUnifiedThreadsAsSeenForBucket:bucket:idempotenceToken:
//   setHasSeenBucketWithID:lastSeenThreadID:isLastIndex:
//   protocol FBSnacksSeenStateWriting, FBSnacksUnifiedSeenStateMutatorWithSession,
//   FBShortsStoriesUnitSeenStateReporter (story trong Reels), FBSnacksBucketsSeenStateManager (vẫn tồn tại)
//   autoForwardDisabled (tham số khởi tạo viewer → dùng cho "không tự chuyển story")
static const FXHookSpec kFacebookHooks[] = {
    // ---- Story: chặn gửi "đã xem" -------------------------------------------------
    // Từ facebook-no-ads (FB ~v307). Áp dụng cho mọi bucket (bạn bè/người lạ/Page)
    // vì server chỉ biết "đã xem" qua lời gọi này. Cần bổ sung các đường gửi seen khác
    // (trang cá nhân, tìm kiếm, link, Reels/Watch) sau khi dump bản FB hiện tại.
    { "FBSnacksBucketsSeenStateManager", "_sendSeenThreadIDsWithBucket:session:", FXKindSeen, "anonStory" },

    // ---- Quảng cáo / gợi ý trên bảng tin ----------------------------------------
    { "FBMemNewsFeedEdge", "initWithFBTree:", FXKindFilterFeed, NULL },
    { "FBMemFeedStory",    "initWithFBTree:", FXKindFilterFeed, NULL },

    // ---- Bảng tin ----------------------------------------------------------------
    { "FBNewsFeedViewControllerConfiguration", "shouldHideComposer", FXKindReturnYES, "hideComposer" },
};

void FXInstallTableHooks(void) {
    FXHookEngineRegister(kFacebookHooks, sizeof(kFacebookHooks) / sizeof(kFacebookHooks[0]));
    NSString *json = FXPrefString(FXKeyCustomHooks);
    if (json.length) FXHookEngineRegisterJSON(json, NULL);
}

NSArray<NSString *> *FXVideoViewClassNames(void) {
    // View chứa video trên bảng tin/Reels để gắn nhấn giữ → tải.
    return @[ @"VideoContainerView", @"FBVideoOverlayPluginComponentBackgroundView" ];
}

NSArray<NSString *> *FXStoryViewerPatterns(void) {
    // Chuỗi con trong tên class UIViewController của trình xem story.
    return @[ @"SnacksViewer", @"SnacksViewController", @"StoryViewer", @"StoriesViewer", @"SnacksContainerViewController" ];
}

NSArray<NSString *> *FXReelsViewerPatterns(void) {
    return @[ @"ReelsViewer", @"ShortsViewer", @"FBShortsViewController", @"ReelsTabViewController" ];
}
