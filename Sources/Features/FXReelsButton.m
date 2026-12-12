// Nút ⬇︎ nổi khi đang xem Reels (hoặc video toàn màn hình).
//
// Không dựa vào tên view controller của Reels (đổi liên tục giữa các bản Facebook). Thay vào đó
// theo dõi các view video mà nhấn giữ để tải đã dùng được (FXVideoViewClassNames), và hiện nút
// khi một view như vậy chiếm gần trọn màn hình, nằm trong màn hình đang hiển thị trên cùng.
// Bấm nút = giống hệt nhấn giữ video: FXPresentDownloadMenu(view video đó).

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

/// View hiển thị thật (không bị ẩn ở bất kỳ tầng cha nào) và chiếm phần lớn cửa sổ.
static BOOL FXIsFullScreenVisible(UIView *v, UIWindow *win) {
    if (v.window != win) return NO;
    for (UIView *p = v; p; p = p.superview) {
        if (p.hidden || p.alpha < 0.05) return NO;
    }
    CGRect r = CGRectIntersection([v convertRect:v.bounds toView:nil], win.bounds);
    if (CGRectIsNull(r)) return NO;
    CGFloat winArea = win.bounds.size.width * win.bounds.size.height;
    CGPoint center = CGPointMake(CGRectGetMidX(win.bounds), CGRectGetMidY(win.bounds));
    return CGRectContainsPoint(r, center) && r.size.width * r.size.height >= 0.6 * winArea;
}

static UIView *FXFindFullScreenVideo(UIWindow *win) {
    UIViewController *top = FXTopViewController();
    UIView *topView = top.view;
    if (!topView || topView.window != win) return nil;
    // Trình xem story đã có nút tải riêng.
    if ([topView viewWithTag:FX_OVERLAY_TAG]) return nil;
    for (UIView *v in gVideoViews) {
        if ([v isDescendantOfView:topView] && FXIsFullScreenVisible(v, win)) return v;
    }
    return nil;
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
    FXPresentDownloadMenu(video, video);
}
- (void)tick:(NSTimer *)timer {
    UIWindow *win = FXKeyWindow();
    UIView *video = (win && FXPrefBool(FXKeyReelsButton) && gVideoViews.count) ? FXFindFullScreenVideo(win) : nil;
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
