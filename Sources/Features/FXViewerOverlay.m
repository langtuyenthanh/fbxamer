// Nút nổi trong trình xem story:
//   ⬇︎  tải ảnh/video đang hiển thị
//   👁  "Đánh dấu đã xem": hỏi xác nhận, rồi phát lại các lời gọi seen đã bị giữ và cho phép gửi seen
//       cho tới khi đóng trình xem.
// Reels dùng nút nổi riêng (FXReelsButton.m).

#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXPrefs.h"
#import "FXHookEngine.h"
#import "FXL10n.h"
#import "FXUI.h"

static const NSInteger kFXOverlayTag = FX_OVERLAY_TAG;

typedef NS_ENUM(NSInteger, FXViewerType) { FXViewerNone = 0, FXViewerStory };

static BOOL FXNameMatches(NSString *name, NSArray<NSString *> *patterns) {
    for (NSString *p in patterns) {
        if ([name rangeOfString:p options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    }
    return NO;
}

static FXViewerType FXViewerTypeFor(UIViewController *vc) {
    NSString *name = NSStringFromClass([vc class]);
    if (FXNameMatches(name, FXStoryViewerPatterns())) return FXViewerStory;
    return FXViewerNone;
}

/// Có VC cha cũng là trình xem? Khi đó chỉ gắn nút vào VC ngoài cùng.
static BOOL FXHasViewerAncestor(UIViewController *vc) {
    for (UIViewController *p = vc.parentViewController; p; p = p.parentViewController) {
        if (FXViewerTypeFor(p) != FXViewerNone) return YES;
    }
    return NO;
}

@interface FXOverlayTarget : NSObject
+ (instancetype)shared;
@end

@implementation FXOverlayTarget
+ (instancetype)shared {
    static FXOverlayTarget *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ t = [FXOverlayTarget new]; });
    return t;
}

- (void)download:(UIButton *)sender {
    UIView *root = sender.superview.superview; // stack -> vc.view
    FXPresentDownloadMenu(root, sender);
}

- (void)markSeen:(UIButton *)sender {
    if (FXSeenAllowThrough()) {
        FXToast(FXL(@"MarkSeenAlready"));
        return;
    }
    // Hỏi trước: bấm nhầm sẽ để lộ việc đã xem và không thể hoàn tác.
    __weak UIButton *weakSender = sender;
    FXConfirmWithMessage(FXL(@"MarkSeen.Confirm.Title"), FXL(@"MarkSeen.Confirm.Msg"), FXL(@"MarkSeen"), ^{
        FXSeenSetAllowThrough(YES);
        NSUInteger n = FXSeenReplayAll();
        FXToast(n ? [NSString stringWithFormat:FXL(@"MarkedSeen"), (unsigned long)n] : FXL(@"MarkSeenArmed"));
        weakSender.tintColor = UIColor.systemGreenColor;
    });
}
@end

static UIButton *FXOverlayButton(NSString *symbol, SEL action) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold];
    [b setImage:[UIImage systemImageNamed:symbol withConfiguration:cfg] forState:UIControlStateNormal];
    b.tintColor = UIColor.whiteColor;
    b.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
    b.layer.cornerRadius = 20;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    [b.widthAnchor constraintEqualToConstant:40].active = YES;
    [b.heightAnchor constraintEqualToConstant:40].active = YES;
    [b addTarget:[FXOverlayTarget shared] action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

static void FXAttachOverlay(UIViewController *vc, FXViewerType type) {
    UIView *view = vc.view;
    if (!view.window || [view viewWithTag:kFXOverlayTag]) return;

    NSMutableArray<UIView *> *buttons = [NSMutableArray array];
    if (FXPrefBool(FXKeyDownloadStory)) [buttons addObject:FXOverlayButton(@"arrow.down.circle", @selector(download:))];
    if (type == FXViewerStory && FXPrefBool(FXKeyAnonStory) && FXPrefBool(FXKeyMarkSeenButton)) {
        [buttons addObject:FXOverlayButton(@"eye", @selector(markSeen:))];
    }
    if (!buttons.count) return;

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:buttons];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 10;
    stack.tag = kFXOverlayTag;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [view addSubview:stack];
    // Cạnh phải, khoảng 1/3 màn hình: tránh nút đóng (X) và menu (…) của Facebook ở góc trên.
    [NSLayoutConstraint activateConstraints:@[
        [stack.trailingAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.trailingAnchor constant:-10],
        [NSLayoutConstraint constraintWithItem:stack attribute:NSLayoutAttributeCenterY relatedBy:NSLayoutRelationEqual
                                        toItem:view attribute:NSLayoutAttributeCenterY multiplier:0.66 constant:0],
    ]];
}

static IMP oViewDidAppear, oViewWillDisappear;

void FXInstallViewerOverlay(void) {
    oViewDidAppear = FXSwizzle([UIViewController class], @selector(viewDidAppear:), imp_implementationWithBlock(^(UIViewController *self, BOOL animated) {
        ((void (*)(id, SEL, BOOL))oViewDidAppear)(self, @selector(viewDidAppear:), animated);
        FXStoryRingNoteViewController(self);
        FXViewerType type = FXViewerTypeFor(self);
        if (type == FXViewerNone || FXHasViewerAncestor(self)) return;
        if (type == FXViewerStory) {
            // Mỗi lần mở trình xem story: quay lại chế độ ẩn danh, bỏ các lời gọi cũ.
            FXSeenSetAllowThrough(NO);
            FXSeenClearPending();
            FXLog(@"story viewer: %@", NSStringFromClass([self class]));
        }
        FXAttachOverlay(self, type);
    }));
    oViewWillDisappear = FXSwizzle([UIViewController class], @selector(viewWillDisappear:), imp_implementationWithBlock(^(UIViewController *self, BOOL animated) {
        if (FXViewerTypeFor(self) == FXViewerStory && !FXHasViewerAncestor(self)) {
            // Đánh dấu viền đã xem trên máy cho các story bị chặn gửi (mỗi lần trình xem khuất đi).
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                FXStoryRingFlush();
            });
            if (self.isBeingDismissed || self.isMovingFromParentViewController) {
                // Cho phép các lời gọi seen phát ra ngay khi đóng (nếu người dùng đã bấm 👁) rồi khoá lại.
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    FXSeenSetAllowThrough(NO);
                });
            }
        }
        ((void (*)(id, SEL, BOOL))oViewWillDisappear)(self, @selector(viewWillDisappear:), animated);
    }));
    FXRecordHook(@"overlay", @"UIViewController", @"viewDidAppear:", @"ui", oViewDidAppear ? FXHookStateInstalled : FXHookStateMissingMethod, nil);
}
