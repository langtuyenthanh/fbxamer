#import "FXUI.h"
#import "FXL10n.h"

UIWindow *FXKeyWindow(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        if (scene.activationState != UISceneActivationStateForegroundActive) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.isKeyWindow) return w;
        }
    }
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindow *w = ((UIWindowScene *)scene).windows.firstObject;
        if (w) return w;
    }
    return nil;
}

UIViewController *FXTopViewController(void) {
    UIViewController *vc = FXKeyWindow().rootViewController;
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) {
        vc = vc.presentedViewController;
    }
    return vc;
}

void FXToast(NSString *message) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = FXKeyWindow();
        if (!win) return;
        UILabel *label = [UILabel new];
        label.text = message;
        label.numberOfLines = 0;
        label.textAlignment = NSTextAlignmentCenter;
        label.textColor = UIColor.whiteColor;
        label.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
        label.backgroundColor = [UIColor colorWithWhite:0 alpha:0.8];
        label.layer.cornerRadius = 12;
        label.clipsToBounds = YES;
        CGFloat maxW = win.bounds.size.width - 64;
        CGSize s = [label sizeThatFits:CGSizeMake(maxW - 24, CGFLOAT_MAX)];
        label.frame = CGRectMake(0, 0, MIN(maxW, s.width + 24), s.height + 20);
        label.center = CGPointMake(win.bounds.size.width / 2, win.bounds.size.height - win.safeAreaInsets.bottom - 120);
        label.alpha = 0;
        [win addSubview:label];
        [UIView animateWithDuration:0.2 animations:^{ label.alpha = 1; } completion:^(BOOL f) {
            [UIView animateWithDuration:0.3 delay:2.0 options:0 animations:^{ label.alpha = 0; } completion:^(BOOL f2) {
                [label removeFromSuperview];
            }];
        }];
    });
}

void FXAlert(NSString *title, NSString *message) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:FXL(@"OK") style:UIAlertActionStyleCancel handler:nil]];
        [FXTopViewController() presentViewController:ac animated:YES completion:nil];
    });
}

void FXConfirm(NSString *title, NSString *confirmTitle, dispatch_block_t onConfirm) {
    FXConfirmWithMessage(title, nil, confirmTitle, onConfirm);
}

void FXConfirmWithMessage(NSString *title, NSString *message, NSString *confirmTitle, dispatch_block_t onConfirm) {
    FXConfirmFull(title, message, confirmTitle, onConfirm, nil);
}

void FXConfirmFull(NSString *title, NSString *message, NSString *confirmTitle, dispatch_block_t onConfirm, dispatch_block_t onCancel) {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:FXL(@"Cancel") style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {
        if (onCancel) onCancel();
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:confirmTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        if (onConfirm) onConfirm();
    }]];
    [FXTopViewController() presentViewController:ac animated:YES completion:nil];
}

@implementation FXProgressHUD {
    UILabel *_label;
    UIActivityIndicatorView *_spinner;
}

+ (instancetype)show {
    UIWindow *win = FXKeyWindow();
    FXProgressHUD *hud = [[FXProgressHUD alloc] initWithFrame:CGRectMake(0, 0, 200, 110)];
    hud.center = CGPointMake(win.bounds.size.width / 2, win.bounds.size.height / 2);
    [win addSubview:hud];
    return hud;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor colorWithWhite:0 alpha:0.8];
        self.layer.cornerRadius = 14;
        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
        _spinner.color = UIColor.whiteColor;
        _spinner.center = CGPointMake(frame.size.width / 2, 40);
        [_spinner startAnimating];
        [self addSubview:_spinner];
        _label = [[UILabel alloc] initWithFrame:CGRectMake(8, 70, frame.size.width - 16, 30)];
        _label.textColor = UIColor.whiteColor;
        _label.textAlignment = NSTextAlignmentCenter;
        _label.font = [UIFont systemFontOfSize:14];
        _label.adjustsFontSizeToFitWidth = YES;
        [self addSubview:_label];
    }
    return self;
}

- (void)setText:(NSString *)text {
    dispatch_async(dispatch_get_main_queue(), ^{ self->_label.text = text; });
}

- (void)dismiss {
    dispatch_async(dispatch_get_main_queue(), ^{ [self removeFromSuperview]; });
}
@end
