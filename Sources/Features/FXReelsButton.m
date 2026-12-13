// Nút ⬇︎ nổi khi đang xem Reels (hoặc video toàn màn hình).
//
// Không dựa vào tên view controller của Reels (đổi liên tục giữa các bản Facebook). Thay vào đó
// theo dõi các view video mà nhấn giữ để tải đã dùng được (FXVideoViewClassNames), và hiện nút
// khi một view như vậy chiếm gần trọn màn hình (hoặc là video ngang trong một trang Reels toàn màn hình),
// nằm trong màn hình đang hiển thị trên cùng.
// Bấm nút = tải ngay bản tốt nhất (HD > SD > DASH), không hiện menu.

#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXPrefs.h"
#import "FXUI.h"

static NSHashTable<UIView *> *gVideoViews;
static UIButton *gButton;
static __weak UIView *gCurrentVideo;

void FXTrackVideoView(UIView *view) {
    if (!view) return;
    if (!gVideoViews) gVideoViews = [NSHashTable weakObjectsHashTable];
    [gVideoViews addObject:view];
}

static CGFloat FXCoverage(CGRect r, UIWindow *win) {
    if (CGRectIsNull(r) || CGRectIsEmpty(r)) return 0;
    CGFloat winArea = win.bounds.size.width * win.bounds.size.height;
    return winArea > 0 ? (r.size.width * r.size.height) / winArea : 0;
}

/// View hiển thị thật (không bị ẩn ở bất kỳ tầng cha nào), chứa tâm màn hình và:
///  - chiếm >= 60% cửa sổ (video dọc của Reels), hoặc
///  - rộng gần trọn màn hình và nằm trong một ô (cell) / trang chiếm >= 80% cửa sổ: video ngang hoặc
///    có viền đen trong Reels. Video trên bảng tin nằm trong ô nhỏ hơn nhiều nên không bị tính.
static BOOL FXIsFullScreenVisible(UIView *v, UIWindow *win, CGFloat *coverageOut) {
    if (v.window != win) return NO;
    for (UIView *p = v; p; p = p.superview) {
        if (p.hidden || p.alpha < 0.05) return NO;
    }
    CGRect r = CGRectIntersection([v convertRect:v.bounds toView:nil], win.bounds);
    CGFloat cov = FXCoverage(r, win);
    if (coverageOut) *coverageOut = cov;
    CGPoint center = CGPointMake(CGRectGetMidX(win.bounds), CGRectGetMidY(win.bounds));
    if (CGRectIsNull(r) || !CGRectContainsPoint(r, center)) return NO;
    if (cov >= 0.6) return YES;
    if (r.size.width < 0.9 * win.bounds.size.width || cov < 0.15) return NO;
    for (UIView *p = v.superview; p; p = p.superview) {
        BOOL page = [p isKindOfClass:[UICollectionViewCell class]] || [p isKindOfClass:[UITableViewCell class]] ||
                    ([p.superview isKindOfClass:[UIScrollView class]] && ((UIScrollView *)p.superview).pagingEnabled);
        if (!page) continue;
        CGRect pr = CGRectIntersection([p convertRect:p.bounds toView:nil], win.bounds);
        return FXCoverage(pr, win) >= 0.8;
    }
    return NO;
}

static double gLastRejectLog, gLastUntrackedScan;

static UIView *FXFindFullScreenVideo(UIWindow *win) {
    UIViewController *top = FXTopViewController();
    UIView *topView = top.view;
    if (!topView || topView.window != win) return nil;
    // Trình xem story đã có nút tải riêng.
    if ([topView viewWithTag:FX_OVERLAY_TAG]) return nil;
    UIView *best = nil;
    CGFloat bestCov = 0;
    UIView *rejected = nil;
    CGFloat rejectedCov = 0;
    for (UIView *v in gVideoViews) {
        if (![v isDescendantOfView:topView]) continue;
        CGFloat cov = 0;
        if (FXIsFullScreenVisible(v, win, &cov)) {
            if (cov > bestCov) { best = v; bestCov = cov; }
        } else if (cov > rejectedCov) {
            rejected = v;
            rejectedCov = cov;
        }
    }
    // Chẩn đoán: có video lớn trên màn hình nhưng không đủ điều kiện hiện nút.
    if (!best && rejected && rejectedCov >= 0.25) {
        double now = CFAbsoluteTimeGetCurrent();
        if (now - gLastRejectLog > 5) {
            gLastRejectLog = now;
            FXLog(@"reels button: %@ covers %.0f%% but not shown (frame %@, top %@)", NSStringFromClass([rejected class]),
                  rejectedCov * 100, NSStringFromCGRect([rejected convertRect:rejected.bounds toView:nil]),
                  NSStringFromClass([top class]));
        }
    }
    // Chẩn đoán: không có video được theo dõi nào, tìm view "Video" lớn chưa có trong danh sách lớp.
    if (!best && !rejected) {
        double now = CFAbsoluteTimeGetCurrent();
        if (now - gLastUntrackedScan > 5) {
            gLastUntrackedScan = now;
            NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:topView];
            NSUInteger budget = 3000;
            while (queue.count && budget--) {
                UIView *v = queue.firstObject;
                [queue removeObjectAtIndex:0];
                if (v.hidden || v.alpha < 0.05) continue;
                NSString *n = NSStringFromClass([v class]);
                if ([n rangeOfString:@"Video" options:NSCaseInsensitiveSearch].location != NSNotFound) {
                    CGRect r = CGRectIntersection([v convertRect:v.bounds toView:nil], win.bounds);
                    static NSMutableSet *loggedUntracked;
                    if (!loggedUntracked) loggedUntracked = [NSMutableSet set];
                    if (FXCoverage(r, win) >= 0.5 && ![loggedUntracked containsObject:n]) {
                        [loggedUntracked addObject:n];
                        FXLog(@"reels button: untracked video view %@ covers %.0f%% (top %@)", n, FXCoverage(r, win) * 100,
                              NSStringFromClass([top class]));
                        break;
                    }
                }
                [queue addObjectsFromArray:v.subviews];
            }
        }
    }
    return best;
}

@interface FXReelsButtonTarget : NSObject
@end
@implementation FXReelsButtonTarget
+ (instancetype)shared {
    static FXReelsButtonTarget *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [FXReelsButtonTarget new]; });
    return t;
}
- (void)tap:(UIButton *)sender {
    UIView *video = gCurrentVideo;
    if (!video) return;
    FXDownloadBestMedia(video, video);
}
- (void)tick:(NSTimer *)timer {
    UIWindow *win = FXKeyWindow();
    UIView *video = (win && FXPrefBool(FXKeyReelsButton) && gVideoViews.count) ? FXFindFullScreenVideo(win) : nil;
    if (video != gCurrentVideo && video) {
        FXLog(@"reels button: show for %@ in %@", NSStringFromClass([video class]), NSStringFromClass([FXTopViewController() class]));
    }
    gCurrentVideo = video;
    if (!video) {
        gButton.hidden = YES;
        return;
    }
    if (!gButton) {
        gButton = [UIButton buttonWithType:UIButtonTypeSystem];
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold];
        [gButton setImage:[UIImage systemImageNamed:@"arrow.down.circle" withConfiguration:cfg] forState:UIControlStateNormal];
        gButton.tintColor = UIColor.whiteColor;
        gButton.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
        gButton.layer.cornerRadius = 20;
        gButton.accessibilityLabel = @"Download";
        [gButton addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
    }
    if (gButton.superview != win) [win addSubview:gButton];
    // Cạnh phải, khoảng 1/4 chiều cao: dưới các nút camera/tìm kiếm ở góc trên,
    // trên cột thích/bình luận/chia sẻ của Reels ở nửa dưới.
    UIEdgeInsets safe = win.safeAreaInsets;
    CGFloat size = 40;
    gButton.frame = CGRectMake(win.bounds.size.width - safe.right - 10 - size,
                               safe.top + (win.bounds.size.height - safe.top - safe.bottom) * 0.22,
                               size, size);
    gButton.hidden = NO;
    [win bringSubviewToFront:gButton];
}
@end

void FXInstallReelsButton(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSTimer *t = [NSTimer timerWithTimeInterval:0.4 target:[FXReelsButtonTarget shared] selector:@selector(tick:) userInfo:nil repeats:YES];
        t.tolerance = 0.1;
        [[NSRunLoop mainRunLoop] addTimer:t forMode:NSRunLoopCommonModes];
    });
}
