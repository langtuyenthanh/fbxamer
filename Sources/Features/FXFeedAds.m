// Ẩn bài "Được tài trợ" trên bảng tin (Facebook 589).
//
// Model bảng tin của 589 không còn điểm hook dễ dùng (FBMemNewsFeedEdge/FBMemFeedStory không còn
// initWithFBTree:). Thay vào đó dùng tín hiệu ở tầng view: mỗi đơn vị bảng tin có một
// FBUnifiedImpressionComponentBackingView (theo dõi lượt hiển thị), và view này trả lời
// -alv2_isSponsored = YES với quảng cáo. Khi thấy YES:
//   1. Ẩn ô (UICollectionViewCell) chứa nó.
//   2. Thu ô về cao 1pt nếu delegate của collection view dùng collectionView:layout:sizeForItemAtIndexPath:
//      (để không còn khoảng trống). Danh sách ô bị thu được xoá khi bảng tin nạp lại (reloadData);
//      ô bị thu mà sau đó hiển thị bài thường sẽ tự bung lại.

#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXHookEngine.h"
#import "FXPrefs.h"

static const void *kFXAdHiddenKey = &kFXAdHiddenKey;
static NSMapTable<UICollectionView *, NSMutableSet<NSIndexPath *> *> *gCollapsed;
static NSMutableSet<NSString *> *gSizeHookedClasses;
static FXHookRecord *gAdRecord;

static NSMutableSet<NSIndexPath *> *FXCollapsedSet(UICollectionView *cv, BOOL create) {
    if (!gCollapsed) gCollapsed = [NSMapTable weakToStrongObjectsMapTable];
    NSMutableSet *s = [gCollapsed objectForKey:cv];
    if (!s && create) {
        s = [NSMutableSet set];
        [gCollapsed setObject:s forKey:cv];
    }
    return s;
}

static void FXHookSizeForItem(UICollectionView *cv) {
    id delegate = cv.delegate;
    SEL sel = @selector(collectionView:layout:sizeForItemAtIndexPath:);
    if (!delegate || ![delegate respondsToSelector:sel]) return;
    Class cls = object_getClass(delegate);
    NSString *name = NSStringFromClass(cls);
    if (!gSizeHookedClasses) gSizeHookedClasses = [NSMutableSet set];
    if ([gSizeHookedClasses containsObject:name]) return;
    [gSizeHookedClasses addObject:name];
    __block IMP orig = NULL;
    orig = FXSwizzle(cls, sel, imp_implementationWithBlock(^CGSize(id self, UICollectionView *c, UICollectionViewLayout *layout, NSIndexPath *ip) {
        CGSize size = ((CGSize (*)(id, SEL, id, id, id))orig)(self, sel, c, layout, ip);
        if (FXPrefBool(FXKeyNoAds) && [FXCollapsedSet(c, NO) containsObject:ip]) size.height = 1;
        return size;
    }));
    FXLog(@"ads: size hook on %@ %@", name, orig ? @"OK" : @"failed");
    FXRecordHook(FXKeyNoAds, name, NSStringFromSelector(sel), @"ad-collapse", orig ? FXHookStateInstalled : FXHookStateMissingMethod, nil);
}

static UICollectionViewCell *FXEnclosingCell(UIView *v, UICollectionView **cvOut) {
    UICollectionViewCell *cell = nil;
    for (UIView *p = v.superview; p; p = p.superview) {
        if (!cell && [p isKindOfClass:[UICollectionViewCell class]]) cell = (UICollectionViewCell *)p;
        else if (cell && [p isKindOfClass:[UICollectionView class]]) {
            if (cvOut) *cvOut = (UICollectionView *)p;
            return cell;
        }
    }
    return cell;
}

static void FXCheckImpressionView(UIView *view) {
    if (!view.window) return;
    BOOL sponsored = NO;
    if (!FXSafeBool(view, @"alv2_isSponsored", &sponsored)) return;
    UICollectionView *cv = nil;
    UICollectionViewCell *cell = FXEnclosingCell(view, &cv);
    if (!cell) return;
    NSIndexPath *ip = cv ? [cv indexPathForCell:cell] : nil;
    BOOL hide = sponsored && FXPrefBool(FXKeyNoAds);

    if (hide) {
        cell.hidden = YES;
        objc_setAssociatedObject(cell, kFXAdHiddenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (cv && ip && ![FXCollapsedSet(cv, NO) containsObject:ip]) {
            FXHookSizeForItem(cv);
            [FXCollapsedSet(cv, YES) addObject:ip];
            FXLog(@"ads: hid sponsored item %@ in %@", ip, NSStringFromClass([cv class]));
            dispatch_async(dispatch_get_main_queue(), ^{ [cv.collectionViewLayout invalidateLayout]; });
        }
    } else if (objc_getAssociatedObject(cell, kFXAdHiddenKey)) {
        // Ô được dùng lại cho bài thường: hiện lại.
        cell.hidden = NO;
        objc_setAssociatedObject(cell, kFXAdHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (cv && ip && [FXCollapsedSet(cv, NO) containsObject:ip]) {
            [FXCollapsedSet(cv, NO) removeObject:ip];
            dispatch_async(dispatch_get_main_queue(), ^{ [cv.collectionViewLayout invalidateLayout]; });
        }
    }
}

static IMP oMove, oLayout, oReload, oApplyAttrs;

static void FXTryAdHooks(void) {
    if (oMove) return;
    Class cls = NSClassFromString(@"FBUnifiedImpressionComponentBackingView");
    if (!cls) {
        gAdRecord.state = FXHookStateMissingClass;
        return;
    }
    if (!class_getInstanceMethod(cls, NSSelectorFromString(@"alv2_isSponsored"))) {
        gAdRecord.state = FXHookStateMissingMethod;
        return;
    }
    oMove = FXSwizzle(cls, @selector(didMoveToWindow), imp_implementationWithBlock(^(UIView *self) {
        ((void (*)(id, SEL))oMove)(self, @selector(didMoveToWindow));
        FXCheckImpressionView(self);
    }));
    oLayout = FXSwizzle(cls, @selector(layoutSubviews), imp_implementationWithBlock(^(UIView *self) {
        ((void (*)(id, SEL))oLayout)(self, @selector(layoutSubviews));
        FXCheckImpressionView(self);
    }));
    gAdRecord.state = (oMove && oLayout) ? FXHookStateInstalled : FXHookStateMissingMethod;
}

void FXInstallFeedAds(void) {
    gAdRecord = FXRecordHook(FXKeyNoAds, @"FBUnifiedImpressionComponentBackingView", @"alv2_isSponsored", @"ad-view",
                             FXHookStatePending, nil);
    FXTryAdHooks();
    FXOnImagesAdded(^{ FXTryAdHooks(); });

    // Bảng tin nạp lại: vị trí các ô thay đổi, bỏ danh sách ô đã thu (sẽ được nhận diện lại khi hiển thị).
    // Không xoá khi performBatchUpdates (tải thêm bài ở cuối) để quảng cáo phía trên không bung ra lại.
    oReload = FXSwizzle([UICollectionView class], @selector(reloadData), imp_implementationWithBlock(^(UICollectionView *self) {
        [FXCollapsedSet(self, NO) removeAllObjects];
        ((void (*)(id, SEL))oReload)(self, @selector(reloadData));
    }));
    // UICollectionView đặt lại cell.hidden theo layout attributes: giữ ẩn với ô quảng cáo.
    oApplyAttrs = FXSwizzle([UICollectionViewCell class], @selector(applyLayoutAttributes:),
                            imp_implementationWithBlock(^(UICollectionViewCell *self, UICollectionViewLayoutAttributes *attrs) {
        ((void (*)(id, SEL, id))oApplyAttrs)(self, @selector(applyLayoutAttributes:), attrs);
        if (objc_getAssociatedObject(self, kFXAdHiddenKey) && FXPrefBool(FXKeyNoAds)) self.hidden = YES;
    }));
}
