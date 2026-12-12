// Hỏi xác nhận trước khi Thích (bài viết, video, Reels).
//
// Facebook 589 không có class riêng cho nút Thích trên bảng tin: nút được dựng bằng ComponentKit,
// thao tác chạm đi qua CKComponentGestureActionForwarder -handleGesture:. Một số nơi (Reels/video:
// FDSVerticalUFILikeButton…) dùng UIControl. Hai điểm chặn:
//   A. CKComponentGestureActionForwarder -handleGesture: (chỉ tap đã nhận diện xong)
//   B. UIControl -sendAction:to:forEvent: (chỉ khi do chạm tay, có event)
// Nút được nhận diện là "Thích" theo tên class của view/component hoặc nhãn trợ năng. Nếu bài đã
// được thích (bấm lần này là bỏ thích) thì không hỏi. Nhấn giữ để chọn cảm xúc không bị ảnh hưởng.
//
// Bật "Ghi log thao tác chạm" (Nâng cao) để log chuỗi view dưới ngón tay nếu nút Thích chưa được nhận ra.

#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXHookEngine.h"
#import "FXPrefs.h"
#import "FXL10n.h"
#import "FXUI.h"

#pragma mark - Nhận diện nút Thích

typedef NS_ENUM(NSInteger, FXLikeMatch) { FXLikeNone = 0, FXLikeToLike, FXLikeAlreadyLiked };

static NSString *FXTrimLower(NSString *s) {
    if (![s isKindOfClass:[NSString class]]) return nil;
    return [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].lowercaseString;
}

static BOOL FXNameIsLike(NSString *name) {
    NSString *l = name.lowercaseString;
    if (!l.length || [l containsString:@"comment"] || [l containsString:@"unlike"] ||
        [l containsString:@"likely"] || [l containsString:@"likeness"]) return NO;
    return [l containsString:@"likebutton"] || [l containsString:@"ufilike"] ||
           [l containsString:@"likeaction"] || [l containsString:@"reactionbutton"] ||
           [l containsString:@"reactbutton"];
}

static BOOL FXLabelIsLike(NSString *label) {
    NSString *l = FXTrimLower(label);
    if (!l.length) return NO;
    for (NSString *p in @[@"like", @"thích", @"like button", @"nút thích", @"react", @"bày tỏ cảm xúc"]) {
        if ([l isEqualToString:p] || [l hasPrefix:[p stringByAppendingString:@","]]) return YES;
    }
    return NO;
}

static BOOL FXLabelIsLiked(NSString *label) {
    NSString *l = FXTrimLower(label);
    if (!l.length) return NO;
    for (NSString *p in @[@"unlike", @"liked", @"remove like", @"bỏ thích", @"đã thích", @"gỡ lượt thích"]) {
        if ([l hasPrefix:p]) return YES;
    }
    return NO;
}

static NSString *FXComponentName(UIView *v) {
    id comp = FXSafeObject(v, @"ck_component");
    return comp ? NSStringFromClass([comp class]) : nil;
}

static FXLikeMatch FXMatchLike(UIView *view) {
    NSUInteger depth = 0;
    for (UIView *v = view; v && depth < 6; v = v.superview, depth++) {
        NSString *label = v.accessibilityLabel;
        BOOL selected = (v.accessibilityTraits & UIAccessibilityTraitSelected) != 0;
        if (FXLabelIsLiked(label)) return FXLikeAlreadyLiked;
        BOOL like = FXNameIsLike(NSStringFromClass([v class])) || FXNameIsLike(FXComponentName(v)) ||
                    FXNameIsLike(v.accessibilityIdentifier) || FXLabelIsLike(label);
        if (like) {
            if (selected || ([v isKindOfClass:[UIControl class]] && ((UIControl *)v).selected)) return FXLikeAlreadyLiked;
            return FXLikeToLike;
        }
    }
    return FXLikeNone;
}

static NSString *FXDescribeChain(UIView *view) {
    NSMutableArray *parts = [NSMutableArray array];
    NSUInteger depth = 0;
    for (UIView *v = view; v && depth < 8; v = v.superview, depth++) {
        NSMutableString *s = [NSMutableString stringWithString:NSStringFromClass([v class])];
        NSString *comp = FXComponentName(v);
        if (comp) [s appendFormat:@" {%@}", comp];
        if (v.accessibilityLabel.length) [s appendFormat:@" label=\"%@\"", v.accessibilityLabel];
        if (v.accessibilityIdentifier.length) [s appendFormat:@" id=%@", v.accessibilityIdentifier];
        if (v.accessibilityTraits & UIAccessibilityTraitSelected) [s appendString:@" [selected]"];
        [parts addObject:s];
    }
    return [parts componentsJoinedByString:@" < "];
}

void FXLogTapTarget(UIView *view) {
    if (!view || !FXPrefBool(FXKeyLogTaps)) return;
    FXLog(@"[tap] %@", FXDescribeChain(view));
}

#pragma mark - Hỏi xác nhận (gộp nhiều lời gọi của cùng một lần chạm)

static NSMutableArray<dispatch_block_t> *gLikeReplays;
static BOOL gLikeReplaying;

static void FXGateLike(dispatch_block_t replay) {
    if (gLikeReplays) {
        [gLikeReplays addObject:[replay copy]];
        return;
    }
    gLikeReplays = [NSMutableArray arrayWithObject:[replay copy]];
    dispatch_async(dispatch_get_main_queue(), ^{
        FXConfirmFull(FXL(@"LikeConfirm.Title"), nil, FXL(@"LikeConfirm.Yes"), ^{
            NSArray<dispatch_block_t> *calls = gLikeReplays;
            gLikeReplays = nil;
            gLikeReplaying = YES;
            for (dispatch_block_t b in calls) {
                @try { b(); } @catch (NSException *e) { FXLog(@"like replay failed: %@", e); }
            }
            gLikeReplaying = NO;
        }, ^{
            gLikeReplays = nil;
        });
    });
}

#pragma mark - Hooks

static IMP oHandleGesture, oSendAction;
static FXHookRecord *gForwarderRecord;

static void FXTryHookForwarder(void) {
    if (oHandleGesture) return;
    Class cls = NSClassFromString(@"CKComponentGestureActionForwarder");
    if (!cls) {
        gForwarderRecord.state = FXHookStateMissingClass;
        return;
    }
    SEL sel = NSSelectorFromString(@"handleGesture:");
    oHandleGesture = FXSwizzle(cls, sel, imp_implementationWithBlock(^(id self, UIGestureRecognizer *g) {
        if (!gLikeReplaying && [g isKindOfClass:[UITapGestureRecognizer class]] &&
            g.state == UIGestureRecognizerStateRecognized && FXPrefBool(FXKeyLikeConfirm)) {
            FXLikeMatch m = FXMatchLike(g.view);
            if (FXPrefBool(FXKeyLogTaps)) FXLog(@"[tap-ck] match=%ld %@", (long)m, FXDescribeChain(g.view));
            if (m == FXLikeToLike) {
                id forwarder = self;
                UIGestureRecognizer *rec = g;
                FXGateLike(^{
                    ((void (*)(id, SEL, id))oHandleGesture)(forwarder, sel, rec);
                });
                return;
            }
        }
        ((void (*)(id, SEL, id))oHandleGesture)(self, sel, g);
    }));
    gForwarderRecord.state = oHandleGesture ? FXHookStateInstalled : FXHookStateMissingMethod;
}

void FXInstallLikeConfirm(void) {
    SEL sendSel = @selector(sendAction:to:forEvent:);
    oSendAction = FXSwizzle([UIControl class], sendSel, imp_implementationWithBlock(^(UIControl *self, SEL action, id target, UIEvent *event) {
        if (event && !gLikeReplaying && FXPrefBool(FXKeyLikeConfirm) && event.type == UIEventTypeTouches) {
            FXLikeMatch m = FXMatchLike(self);
            if (FXPrefBool(FXKeyLogTaps)) FXLog(@"[tap-ctl] %@ match=%ld %@", NSStringFromSelector(action), (long)m, FXDescribeChain(self));
            if (m == FXLikeToLike) {
                UIControl *c = self;
                id t = target; // giữ tạm tới khi đóng hộp thoại
                FXGateLike(^{
                    ((void (*)(id, SEL, SEL, id, id))oSendAction)(c, sendSel, action, t, nil);
                });
                return;
            }
        }
        ((void (*)(id, SEL, SEL, id, id))oSendAction)(self, sendSel, action, target, event);
    }));
    FXRecordHook(FXKeyLikeConfirm, @"UIControl", @"sendAction:to:forEvent:", @"confirm",
                 oSendAction ? FXHookStateInstalled : FXHookStateMissingMethod, nil);

    gForwarderRecord = FXRecordHook(FXKeyLikeConfirm, @"CKComponentGestureActionForwarder", @"handleGesture:", @"confirm",
                                    FXHookStatePending, nil);
    FXTryHookForwarder();
    FXOnImagesAdded(^{ FXTryHookForwarder(); });
}
