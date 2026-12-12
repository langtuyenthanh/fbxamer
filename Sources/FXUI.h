#import <UIKit/UIKit.h>

FOUNDATION_EXPORT UIWindow *FXKeyWindow(void);
FOUNDATION_EXPORT UIViewController *FXTopViewController(void);
FOUNDATION_EXPORT void FXToast(NSString *message);
FOUNDATION_EXPORT void FXAlert(NSString *title, NSString *message);
FOUNDATION_EXPORT void FXConfirm(NSString *title, NSString *confirmTitle, dispatch_block_t onConfirm);
FOUNDATION_EXPORT void FXConfirmWithMessage(NSString *title, NSString *message, NSString *confirmTitle, dispatch_block_t onConfirm);
FOUNDATION_EXPORT void FXConfirmFull(NSString *title, NSString *message, NSString *confirmTitle, dispatch_block_t onConfirm, dispatch_block_t onCancel);

/// HUD tiến trình đơn giản.
@interface FXProgressHUD : UIView
+ (instancetype)show;
- (void)setText:(NSString *)text;
- (void)dismiss;
@end
