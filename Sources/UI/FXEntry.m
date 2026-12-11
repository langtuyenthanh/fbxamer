// Lối vào cài đặt fbxamer:
//   - nhấn giữ bất kỳ tab nào trên UITabBar (giống Glow)
//   - chạm 2 lần bằng 3 ngón ở bất kỳ đâu (dự phòng khi Facebook dùng tab bar tự vẽ)

#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXPrefs.h"
#import "FXL10n.h"
#import "FXUI.h"
#import "FXSettingsViewController.h"

@interface FXEntryTarget : NSObject <UIGestureRecognizerDelegate>
@end
@implementation FXEntryTarget
- (void)longPress:(UILongPressGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan) FXPresentSettings();
}
- (void)tap:(UITapGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateRecognized) FXPresentSettings();
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}
@end

static FXEntryTarget *gEntryTarget;
static const void *kFXEntryKey = &kFXEntryKey;

void FXPresentSettings(void) {
    UIViewController *top = FXTopViewController();
    if ([top isKindOfClass:[UINavigationController class]] &&
        [((UINavigationController *)top).viewControllers.firstObject isKindOfClass:[FXSettingsViewController class]]) return;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[FXSettingsViewController new]];
    nav.modalPresentationStyle = UIModalPresentationFormSheet;
    [top presentViewController:nav animated:YES completion:nil];
}

static void FXAttach(UIView *view, UIGestureRecognizer *(^make)(void)) {
    if (!view || objc_getAssociatedObject(view, kFXEntryKey)) return;
    UIGestureRecognizer *g = make();
    g.delegate = gEntryTarget;
    g.cancelsTouchesInView = NO;
    [view addGestureRecognizer:g];
    objc_setAssociatedObject(view, kFXEntryKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static IMP oTabBarMove, oWindowKey;

static void FXShowWelcomeOnce(void) {
    if (FXPrefBool(FXKeyWelcomeShown)) return;
    FXSetPrefBool(FXKeyWelcomeShown, YES);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        FXAlert(FXL(@"Welcome.Title"), FXL(@"Welcome.Msg"));
    });
}

void FXInstallSettingsEntry(void) {
    gEntryTarget = [FXEntryTarget new];

    oTabBarMove = FXSwizzle([UITabBar class], @selector(didMoveToWindow), imp_implementationWithBlock(^(UITabBar *self) {
        ((void (*)(id, SEL))oTabBarMove)(self, @selector(didMoveToWindow));
        if (!self.window) return;
        FXAttach(self, ^UIGestureRecognizer *{
            UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:gEntryTarget action:@selector(longPress:)];
            lp.minimumPressDuration = 0.8;
            return lp;
        });
    }));

    oWindowKey = FXSwizzle([UIWindow class], @selector(becomeKeyWindow), imp_implementationWithBlock(^(UIWindow *self) {
        ((void (*)(id, SEL))oWindowKey)(self, @selector(becomeKeyWindow));
        FXAttach(self, ^UIGestureRecognizer *{
            UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:gEntryTarget action:@selector(tap:)];
            tap.numberOfTouchesRequired = 3;
            tap.numberOfTapsRequired = 2;
            return tap;
        });
        FXShowWelcomeOnce();
    }));

    FXRecordHook(@"settings", @"UITabBar", @"didMoveToWindow", @"ui", oTabBarMove ? FXHookStateInstalled : FXHookStateMissingMethod, nil);
    FXRecordHook(@"settings", @"UIWindow", @"becomeKeyWindow", @"ui", oWindowKey ? FXHookStateInstalled : FXHookStateMissingMethod, nil);
}
