// Lối vào cài đặt fbxamer:
//   - chạm và GIỮ 3 ngón khoảng 1 giây ở bất kỳ đâu (cách chính)
//   - chạm 2 lần bằng 3 ngón
//   - nhấn giữ thanh tab (chỉ khi Facebook dùng UITabBar chuẩn)
//
// Cử chỉ 3 ngón được nhận diện trong -[UIApplication sendEvent:], tức là trước mọi gesture
// recognizer của Facebook, nên không bị view của Facebook "nuốt" mất. Bản trước gắn
// UITapGestureRecognizer vào UIWindow và bị Facebook/hệ thống (3 ngón chạm 2 lần = Hoàn tác) chặn.

#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXPrefs.h"
#import "FXL10n.h"
#import "FXUI.h"
#import "FXSettingsViewController.h"
#import <QuartzCore/QuartzCore.h>

@interface FXEntryTarget : NSObject <UIGestureRecognizerDelegate>
@end
@implementation FXEntryTarget
- (void)longPress:(UILongPressGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan) FXPresentSettings();
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}
@end

static FXEntryTarget *gEntryTarget;
static const void *kFXEntryKey = &kFXEntryKey;

void FXPresentSettings(void) {
    UIViewController *top = FXTopViewController();
    if (!top) return;
    if ([top isKindOfClass:[UINavigationController class]] &&
        [((UINavigationController *)top).viewControllers.firstObject isKindOfClass:[FXSettingsViewController class]]) return;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[FXSettingsViewController new]];
    nav.modalPresentationStyle = UIModalPresentationFormSheet;
    [top presentViewController:nav animated:YES completion:nil];
}

#pragma mark - Nhận diện cử chỉ 3 ngón trong sendEvent:

static const double kHoldDuration = 0.9;     // giữ 3 ngón
static const double kTapMaxDuration = 0.35;  // một lần chạm 3 ngón
static const double kDoubleTapWindow = 0.6;  // khoảng cách tối đa giữa 2 lần chạm
static const CGFloat kMaxMovement = 40;      // pt, quá mức này coi như vuốt/zoom

static double gLastTouchTime;
static double gThreeStart;            // 0 = không có phiên 3 ngón
static NSUInteger gThreeToken;
static double gLastThreeTapEnd;
static BOOL gThreeMoved;
static CGPoint gThreeStartPoints[3];

double FXSecondsSinceLastTouch(void) {
    return gLastTouchTime > 0 ? CACurrentMediaTime() - gLastTouchTime : 1e9;
}

static void FXThreeFingerEnd(double now) {
    if (gThreeStart == 0) return;
    BOOL wasTap = !gThreeMoved && now - gThreeStart <= kTapMaxDuration;
    gThreeStart = 0;
    gThreeToken++;
    if (!wasTap) {
        gLastThreeTapEnd = 0;
        return;
    }
    if (gLastThreeTapEnd > 0 && now - gLastThreeTapEnd <= kDoubleTapWindow) {
        gLastThreeTapEnd = 0;
        FXPresentSettings();
    } else {
        gLastThreeTapEnd = now;
    }
}

static void FXHandleTouches(UIEvent *event) {
    double now = CACurrentMediaTime();
    gLastTouchTime = now;

    NSSet<UITouch *> *all = event.allTouches;
    if (all.count == 1) {
        UITouch *t = all.anyObject;
        if (t.phase == UITouchPhaseBegan) FXLogTapTarget(t.view);
    }

    NSMutableArray<UITouch *> *active = [NSMutableArray array];
    for (UITouch *t in all) {
        if (t.phase == UITouchPhaseBegan || t.phase == UITouchPhaseMoved || t.phase == UITouchPhaseStationary) {
            [active addObject:t];
        }
    }

    if (active.count == 3) {
        if (gThreeStart == 0) {
            gThreeStart = now;
            gThreeMoved = NO;
            for (NSUInteger i = 0; i < 3; i++) gThreeStartPoints[i] = [active[i] locationInView:nil];
            NSUInteger token = ++gThreeToken;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kHoldDuration * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (gThreeToken != token || gThreeStart == 0 || gThreeMoved) return;
                gThreeStart = 0;       // không tính là chạm khi thả tay
                gThreeToken++;
                gLastThreeTapEnd = 0;
                FXPresentSettings();
            });
        } else {
            // Vị trí từng ngón có thể đổi thứ tự trong set: so với điểm bắt đầu gần nhất.
            for (UITouch *t in active) {
                CGPoint p = [t locationInView:nil];
                CGFloat best = CGFLOAT_MAX;
                for (NSUInteger i = 0; i < 3; i++) best = MIN(best, hypot(p.x - gThreeStartPoints[i].x, p.y - gThreeStartPoints[i].y));
                if (best > kMaxMovement) gThreeMoved = YES;
            }
        }
    } else if (gThreeStart != 0) {
        // Số ngón khác 3: nhấc tay (kết thúc phiên) hoặc thêm ngón thứ 4 (huỷ).
        if (active.count > 3) gThreeMoved = YES;
        FXThreeFingerEnd(now);
    }
}

#pragma mark - Install

static void FXAttach(UIView *view, UIGestureRecognizer *(^make)(void)) {
    if (!view || objc_getAssociatedObject(view, kFXEntryKey)) return;
    UIGestureRecognizer *g = make();
    g.delegate = gEntryTarget;
    g.cancelsTouchesInView = NO;
    [view addGestureRecognizer:g];
    objc_setAssociatedObject(view, kFXEntryKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static IMP oTabBarMove, oSendEvent;

static void FXShowWelcomeOnce(void) {
    if (FXPrefBool(FXKeyWelcomeShown)) return;
    FXSetPrefBool(FXKeyWelcomeShown, YES);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        FXAlert(FXL(@"Welcome.Title"), FXL(@"Welcome.Msg"));
    });
}

void FXInstallSettingsEntry(void) {
    gEntryTarget = [FXEntryTarget new];

    oSendEvent = FXSwizzle([UIApplication class], @selector(sendEvent:), imp_implementationWithBlock(^(UIApplication *self, UIEvent *event) {
        if (event.type == UIEventTypeTouches) {
            @try { FXHandleTouches(event); } @catch (__unused NSException *e) {}
        }
        ((void (*)(id, SEL, UIEvent *))oSendEvent)(self, @selector(sendEvent:), event);
    }));

    oTabBarMove = FXSwizzle([UITabBar class], @selector(didMoveToWindow), imp_implementationWithBlock(^(UITabBar *self) {
        ((void (*)(id, SEL))oTabBarMove)(self, @selector(didMoveToWindow));
        if (!self.window) return;
        FXAttach(self, ^UIGestureRecognizer *{
            UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:gEntryTarget action:@selector(longPress:)];
            lp.minimumPressDuration = 0.8;
            return lp;
        });
    }));

    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
                                                       queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        FXShowWelcomeOnce();
    }];

    FXRecordHook(@"settings", @"UIApplication", @"sendEvent:", @"ui", oSendEvent ? FXHookStateInstalled : FXHookStateMissingMethod, nil);
    FXRecordHook(@"settings", @"UITabBar", @"didMoveToWindow", @"ui", oTabBarMove ? FXHookStateInstalled : FXHookStateMissingMethod, nil);
}
