// =====================================================================================
//  BẢNG HOOK CỦA FACEBOOK
//
//  Tên class/method dưới đây PHẢI được xác nhận bằng class-dump của đúng bản Facebook
//  đang dùng (chạy workflow "Dump Facebook headers", xem README). Hook nào không tồn tại
//  sẽ hiện màu đỏ trong Cài đặt fbxamer > Nâng cao > Trạng thái hook và bị bỏ qua an toàn.
//
//  Có thể thêm hook mà không cần build lại: Cài đặt > Nâng cao > Nhập hook từ clipboard, JSON:
//    [{"cls":"FBSomeSeenManager","sel":"sendSeenForBucket:","kind":"seen","pref":"anonStory"}]
//  kind: seen | noop | yes | ad | pymk | suggested | reels | feed | confirm | auto
// =====================================================================================

#import "FXFeatures.h"
#import "FXHookEngine.h"
#import "FXPrefs.h"

// Xác nhận bằng class-dump Facebook 589.0.0 (dump.yml).
//
// Luồng gửi "đã xem" story (cả khay feed, trang cá nhân, tìm kiếm, link, Page, story trong Reels
// — FBShortsStoriesUnitSeenStateReporter cũng dùng FBSnacksBucketsSeenStateManager):
//   FBSnacksViewerViewController / FBSnacksBucketViewController
//     -> FBSnacksBucketsSeenStateManager  (_markThreadIDsAsSeenEarly / _sendSeenThreadIDs… / _sendThreadIDsAsSeen…)
//       -> FBSnacksUnifiedSeenStateMutator (markUnifiedThreads… / _attemptSendSeenState…)
//         -> _markThreadsAsSeen:fromBucket:…:completion:  (8 tham số, không hook được; đã chặn ở các tầng trên)
//           -> GraphQL FBStoriesUnifiedThreadSeenStateMutation
// Chỉ chặn tầng gửi lên server; trạng thái đã xem cục bộ (FBSnacksSurfaceAwareSeenStateWriter) giữ nguyên.
// Không chặn markThreadsViewReceiptsAndLightweightReactionsAsSeen (đánh dấu đã đọc danh sách người xem story CỦA BẠN).
static const FXHookSpec kFacebookHooks[] = {
    // ---- Story: chặn gửi "đã xem" -------------------------------------------------
    { "FBSnacksBucketsSeenStateManager", "_sendSeenThreadIDsWithBucket:session:", FXKindSeen, "anonStory" },
    { "FBSnacksBucketsSeenStateManager", "_sendThreadIDsAsSeenInViewerSession:", FXKindSeen, "anonStory" },
    { "FBSnacksBucketsSeenStateManager", "_markThreadIDsAsSeenEarly:bucket:seenStateMutator:cardIdsFilters:", FXKindSeen, "anonStory" },
    { "FBSnacksUnifiedSeenStateMutator", "markUnifiedThreadsAsSeenForBucket:bucket:idempotenceToken:", FXKindSeen, "anonStory" },
    { "FBSnacksUnifiedSeenStateMutator", "markUnifiedThreadsAsSeenForViewerSession:idempotenceToken:bucketToStoryCardIdFilters:", FXKindSeen, "anonStory" },
    { "FBSnacksUnifiedSeenStateMutator", "_attemptSendSeenStateAndHandleResponse:bucket:bucketToStoryCardIdFilters:idempotenceToken:", FXKindSeen, "anonStory" },

    // ---- Story: không tự chuyển sang người khác ----------------------------------
    // autoForwardDisabled chỉ được đọc khi tạo cấu hình viewer, nhiều đường mở story không dùng nó.
    // Vì vậy chặn thêm ở bộ điều hướng bucket: lời gọi "sang người tiếp theo" mà không có thao tác
    // chạm nào trong ~1 giây trước đó là tự chuyển → bỏ qua. Vuốt/chạm để sang người khác vẫn được.
    { "FBSnacksViewerConfiguration", "autoForwardDisabled", FXKindReturnYES, "disableAutoNext" },
    { "FBSnacksViewerBucketsNavigator", "_advanceToNextBucketIfPossibleWithNavigationAction:", FXKindBlockAuto, "disableAutoNext" },
    { "FBSnacksViewerViewController", "advanceToNextBucketWithNavigationAction:", FXKindBlockAuto, "disableAutoNext" },
    { "FBSnacksBucketViewController", "advanceToNextBucketWithNavigationAction:", FXKindBlockAuto, "disableAutoNext" },

    // ---- Quảng cáo trong story: không tải quảng cáo ------------------------------
    { "FBSnacksAdsPaginatingFetcher", "fetchAdsForStoryWithRequestPayload:", FXKindNoop, "noAds" },
    { "FBSnacksAdsPaginatingFetcher", "fetchAdsForStoryWithRequestPayloadAsync:", FXKindNoop, "noAds" },
    { "FBSnacksAdsPaginatingFetcher", "preFetchAdsForStoryWithRequestPayloadAsync:", FXKindNoop, "noAds" },
    { "FBSnacksAdsPaginatingFetcher", "loadNextPageWithPageSize:lastAdPos:lastGapZeroAdPos:relativeBucketIndex:", FXKindNoop, "noAds" },

    // ---- Bảng tin ----------------------------------------------------------------
    // shouldHideComposer không còn trong 589; thay bằng thuộc tính mới.
    { "FBNewsFeedViewControllerConfiguration", "shouldHideCreationBarAndPublisherBar", FXKindReturnYES, "hideComposer" },

    // Chưa có điểm hook an toàn trong 589 (FBMemNewsFeedEdge/FBMemFeedStory không còn initWithFBTree:):
    // quảng cáo bảng tin/Reels, PYMK, bài gợi ý, khay story. (Hỏi trước khi thích: FXLikeConfirm.m.)
};

void FXInstallTableHooks(void) {
    FXHookEngineRegister(kFacebookHooks, sizeof(kFacebookHooks) / sizeof(kFacebookHooks[0]));
    NSString *json = FXPrefString(FXKeyCustomHooks);
    if (json.length) FXHookEngineRegisterJSON(json, NULL);
}

NSArray<NSString *> *FXVideoViewClassNames(void) {
    // View chứa video trên bảng tin/Reels để gắn nhấn giữ → tải.
    return @[ @"VideoContainerView", @"FBVideoOverlayPluginComponentBackgroundView",
              @"FBHorizonVideoContainerView", @"FBShortsViewerImmersivePostCarouselVideoContainerView" ];
}

NSArray<NSString *> *FXStoryViewerPatterns(void) {
    // Chuỗi con trong tên class UIViewController của trình xem story.
    return @[ @"FBSnacksViewerViewController" ];
}
