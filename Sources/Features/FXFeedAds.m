// Ẩn bài "Được tài trợ" trên bảng tin (Facebook 589).
//
// Model bảng tin của 589 không còn điểm hook dễ dùng, nên dùng tín hiệu ở tầng view. Mỗi bài trên
// bảng tin có một view theo dõi lượt hiển thị trả lời -alv2_isSponsored / -isAd (protocol
// ALv2Impressionable): FBStoryImpressionableView, FBMerlinALv2ImpressionableBackingView,
// FBUnifiedImpressionComponentBackingView. Hai cách nhận diện:
//   A. Hook layoutSubviews/didMoveToWindow của các view đó: YES -> ẩn ô chứa nó.
//   B. Quét các ô đang hiển thị của FBNewsFeedCollectionView (khi nó layout, có giới hạn tần suất):
//      tìm trong ô bất kỳ view nào trả lời alv2_isSponsored/isAd = YES -> ẩn; không có -> hiện lại.
// Ô bị ẩn được thu về cao 1pt qua collectionView:layout:sizeForItemAtIndexPath: của delegate
// (FBNewsFeedCollectionViewFlowLayout là UICollectionViewFlowLayout). Danh sách ô thu được xoá khi reloadData.

#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXHookEngine.h"
#import "FXPrefs.h"
#import <QuartzCore/QuartzCore.h>

static const void *kFXAdHiddenKey = &kFXAdHiddenKey;
static const void *kFXAdScanKey = &kFXAdScanKey;
static NSMapTable<UICollectionView *, NSMutableSet<NSIndexPath *> *> *gCollapsed;
static NSMutableSet<NSString *> *gSizeHookedClasses;
static NSUInteger gDiagLogs;

static NSArray<NSString *> *FXImpressionClasses(void) {
    return @[ @"FBStoryImpressionableView", @"FBMerlinALv2ImpressionableBackingView", @"FBUnifiedImpressionComponentBackingView" ];
}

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
    if (!delegate) return;
    Class cls = object_getClass(delegate);
    NSString *name = NSStringFromClass(cls);
    if (!gSizeHookedClasses) gSizeHookedClasses = [NSMutableSet set];
    if ([gSizeHookedClasses containsObject:name]) return;
    [gSizeHookedClasses addObject:name];
    if (![delegate respondsToSelector:sel]) {
        FXLog(@"ads: delegate %@ has no sizeForItemAtIndexPath (layout %@) — chỉ ẩn, không thu ô",
              name, NSStringFromClass([cv.collectionViewLayout class]));
        return;
    }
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
    for (UIView *p = v; p; p = p.superview) {
        if (!cell && [p isKindOfClass:[UICollectionViewCell class]]) cell = (UICollectionViewCell *)p;
        else if (cell && [p isKindOfClass:[UICollectionView class]]) {
            if (cvOut) *cvOut = (UICollectionView *)p;
            return cell;
        }
    }
    return cell;
}

static BOOL FXViewSaysSponsored(UIView *v) {
    BOOL yes = NO;
    if (FXSafeBool(v, @"alv2_isSponsored", &yes) && yes) return YES;
    if (FXSafeBool(v, @"isAd", &yes) && yes) return YES;
    return NO;
}

static void FXSetCellSponsored(UICollectionViewCell *cell, UICollectionView *cv, BOOL sponsored, NSString *why) {
    if (!cell) return;
    BOOL hide = sponsored && FXPrefBool(FXKeyNoAds);
    NSIndexPath *ip = cv ? [cv indexPathForCell:cell] : nil;
    if (hide) {
        cell.hidden = YES;
        objc_setAssociatedObject(cell, kFXAdHiddenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (cv && ip && ![FXCollapsedSet(cv, NO) containsObject:ip]) {
            FXHookSizeForItem(cv);
            [FXCollapsedSet(cv, YES) addObject:ip];
            FXLog(@"ads: hid sponsored item %@ (%@) in %@", ip, why, NSStringFromClass([cv class]));
            dispatch_async(dispatch_get_main_queue(), ^{ [cv.collectionViewLayout invalidateLayout]; });
        }
    } else if (objc_getAssociatedObject(cell, kFXAdHiddenKey)) {
        cell.hidden = NO;
        objc_setAssociatedObject(cell, kFXAdHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (cv && ip && [FXCollapsedSet(cv, NO) containsObject:ip]) {
            [FXCollapsedSet(cv, NO) removeObject:ip];
            dispatch_async(dispatch_get_main_queue(), ^{ [cv.collectionViewLayout invalidateLayout]; });
        }
    }
}

#pragma mark - A. View theo dõi lượt hiển thị

static NSMutableDictionary<NSString *, NSValue *> *gImpressionOrig; // "cls|sel" -> IMP

static void FXCheckImpressionView(UIView *view) {
    if (!view.window || !FXPrefBool(FXKeyNoAds) || !FXViewSaysSponsored(view)) return;
    UICollectionView *cv = nil;
    UICollectionViewCell *cell = FXEnclosingCell(view, &cv);
    FXSetCellSponsored(cell, cv, YES, NSStringFromClass([view class]));
}

static void FXHookImpressionSelector(Class cls, NSString *name, SEL sel) {
    NSString *key = [NSString stringWithFormat:@"%@|%@", name, NSStringFromSelector(sel)];
    if (gImpressionOrig[key]) return;
    __block IMP orig = NULL;
    orig = FXSwizzle(cls, sel, imp_implementationWithBlock(^(UIView *self) {
        ((void (*)(id, SEL))orig)(self, sel);
        FXCheckImpressionView(self);
    }));
    if (orig) gImpressionOrig[key] = [NSValue valueWithPointer:(const void *)orig];
}

static void FXTryImpressionHooks(void) {
    if (!gImpressionOrig) gImpressionOrig = [NSMutableDictionary dictionary];
    for (NSString *name in FXImpressionClasses()) {
        if (gImpressionOrig[[name stringByAppendingString:@"|layoutSubviews"]]) continue;
        Class cls = NSClassFromString(name);
        if (!cls || ![cls isSubclassOfClass:[UIView class]]) continue;
        FXHookImpressionSelector(cls, name, @selector(didMoveToWindow));
        FXHookImpressionSelector(cls, name, @selector(layoutSubviews));
        BOOL ok = gImpressionOrig[[name stringByAppendingString:@"|layoutSubviews"]] != nil;
        FXRecordHook(FXKeyNoAds, name, @"layoutSubviews", @"ad-view", ok ? FXHookStateInstalled : FXHookStateMissingMethod, nil);
        FXLog(@"ads: view hook %@ %@", name, ok ? @"OK" : @"failed");
    }
}

#pragma mark - B. Quét ô đang hiển thị của bảng tin

static BOOL FXScanCellForAd(UICollectionViewCell *cell, NSString **why) {
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:cell];
    NSUInteger budget = 400;
    while (queue.count && budget--) {
        UIView *v = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if (v != cell && FXViewSaysSponsored(v)) {
            if (why) *why = NSStringFromClass([v class]);
            return YES;
        }
        [queue addObjectsFromArray:v.subviews];
    }
    return NO;
}

static void FXScanFeed(UICollectionView *cv) {
    if (!FXPrefBool(FXKeyNoAds)) return;
    double now = CACurrentMediaTime();
    for (UICollectionViewCell *cell in cv.visibleCells) {
        NSIndexPath *ip = [cv indexPathForCell:cell];
        NSArray *last = objc_getAssociatedObject(cell, kFXAdScanKey); // [indexPath, time]
        if (last && [last[0] isEqual:ip ?: [NSNull null]] && now - [last[1] doubleValue] < 1.5) continue;
        objc_setAssociatedObject(cell, kFXAdScanKey, @[ip ?: [NSNull null], @(now)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        NSString *why = nil;
        BOOL ad = FXScanCellForAd(cell, &why);
        FXSetCellSponsored(cell, cv, ad, why ?: @"scan");
    }
    if (gDiagLogs < 3) {
        gDiagLogs++;
        FXLog(@"ads: scanned %lu visible cells of %@ (layout %@, delegate %@)", (unsigned long)cv.visibleCells.count,
              NSStringFromClass([cv class]), NSStringFromClass([cv.collectionViewLayout class]), NSStringFromClass([cv.delegate class]));
    }
}

static IMP oFeedLayout, oReload, oApplyAttrs;
static double gLastScan;

static void FXTryFeedScanHook(void) {
    if (oFeedLayout) return;
    Class cls = NSClassFromString(@"FBNewsFeedCollectionView");
    if (!cls) return;
    oFeedLayout = FXSwizzle(cls, @selector(layoutSubviews), imp_implementationWithBlock(^(UICollectionView *self) {
        ((void (*)(id, SEL))oFeedLayout)(self, @selector(layoutSubviews));
        double now = CACurrentMediaTime();
        if (now - gLastScan < 0.25) return;
        gLastScan = now;
        @try { FXScanFeed(self); } @catch (NSException *e) { FXLog(@"ads: scan failed: %@", e); }
    }));
    FXRecordHook(FXKeyNoAds, @"FBNewsFeedCollectionView", @"layoutSubviews", @"ad-scan",
                 oFeedLayout ? FXHookStateInstalled : FXHookStateMissingMethod, nil);
    FXLog(@"ads: feed scan hook %@", oFeedLayout ? @"OK" : @"failed");
}

#pragma mark - Install

void FXInstallFeedAds(void) {
    FXTryImpressionHooks();
    FXTryFeedScanHook();
    FXOnImagesAdded(^{
        FXTryImpressionHooks();
        FXTryFeedScanHook();
    });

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
