// Ẩn bài "Được tài trợ" trên bảng tin (Facebook 589).
//
// Model bảng tin của 589 không còn điểm hook dễ dùng, nên dùng tín hiệu ở tầng view. Mỗi bài trên
// bảng tin có một view theo dõi lượt hiển thị trả lời -alv2_isSponsored / -isAd (protocol
// ALv2Impressionable): FBStoryImpressionableView, FBMerlinALv2ImpressionableBackingView,
// FBUnifiedImpressionComponentBackingView. Hai cách nhận diện:
//   A. Hook layoutSubviews/didMoveToWindow của các view đó: YES -> ẩn ô chứa nó. Cũng hook các view
//      chỉ có trong quảng cáo (FBFeedAdsProfileGlimpseTriggerView, FBFeedAdHeatmapPassthroughView).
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

/// View chỉ có trong bài quảng cáo (thấy trong log chạm trên 589): header của nhà quảng cáo và vùng
/// đính kèm của quảng cáo. Khớp tên lớp "FBFeedAd<Hoa>..." / "FBFeedAds<Hoa>..." (không khớp "FBFeedAdd...").
static NSArray<NSString *> *FXAdOnlyClasses(void) {
    return @[ @"FBFeedAdsProfileGlimpseTriggerView", @"FBFeedAdHeatmapPassthroughView" ];
}

static BOOL FXClassNameIsAdOnly(NSString *n) {
    if (![n hasPrefix:@"FBFeedAd"] || n.length < 10) return NO;
    unichar c = [n characterAtIndex:8];
    if (c == 's') c = [n characterAtIndex:9];
    return c >= 'A' && c <= 'Z';
}

static BOOL FXHeaderSaysAdvertiser(UIView *v) {
    if (![v.accessibilityIdentifier isEqualToString:@"cell-header-title"]) return NO;
    NSString *l = v.accessibilityLabel;
    if (![l isKindOfClass:[NSString class]]) return NO;
    return [l rangeOfString:@"nhà quảng cáo" options:NSCaseInsensitiveSearch].location != NSNotFound ||
           [l rangeOfString:@"advertiser" options:NSCaseInsensitiveSearch].location != NSNotFound;
}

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

/// Delegate của bảng tin là FBNavigationScrollViewDelegateProxy (chuyển tiếp message). Tìm object thật
/// cài đặt sizeForItemAtIndexPath: qua forwardingTargetForSelector: hoặc các ivar của proxy.
static id FXRealSizeDelegate(id delegate, SEL sel) {
    if (!delegate) return nil;
    if (class_getInstanceMethod(object_getClass(delegate), sel)) return delegate;
    @try {
        id fwd = [delegate respondsToSelector:@selector(forwardingTargetForSelector:)] ? [delegate forwardingTargetForSelector:sel] : nil;
        if (fwd && fwd != delegate && class_getInstanceMethod(object_getClass(fwd), sel)) return fwd;
    } @catch (__unused NSException *e) {}
    for (Class c = object_getClass(delegate); c && c != [NSObject class] && c != [NSProxy class]; c = class_getSuperclass(c)) {
        unsigned int n = 0;
        Ivar *ivars = class_copyIvarList(c, &n);
        id found = nil;
        for (unsigned int i = 0; i < n && !found; i++) {
            const char *t = ivar_getTypeEncoding(ivars[i]);
            if (!t || t[0] != '@' || t[1] == '?') continue;
            id v = object_getIvar(delegate, ivars[i]);
            NSMutableArray *candidates = [NSMutableArray array];
            if ([v isKindOfClass:[NSArray class]] || [v isKindOfClass:[NSSet class]] || [v isKindOfClass:[NSOrderedSet class]]) {
                for (id o in v) [candidates addObject:o];
            } else if ([v isKindOfClass:[NSHashTable class]]) {
                [candidates addObjectsFromArray:((NSHashTable *)v).allObjects];
            } else if ([v isKindOfClass:[NSPointerArray class]]) {
                [candidates addObjectsFromArray:((NSPointerArray *)v).allObjects];
            } else if (v) {
                [candidates addObject:v];
            }
            for (id o in candidates) {
                if (o != delegate && class_getInstanceMethod(object_getClass(o), sel)) { found = o; break; }
            }
        }
        free(ivars);
        if (found) return found;
    }
    return nil;
}

static void FXHookSizeForItem(UICollectionView *cv) {
    SEL sel = @selector(collectionView:layout:sizeForItemAtIndexPath:);
    id delegate = FXRealSizeDelegate(cv.delegate, sel);
    if (!delegate) {
        static BOOL logged;
        if (!logged) {
            logged = YES;
            FXLog(@"ads: no sizeForItemAtIndexPath target behind %@ — chỉ ẩn, không thu ô", NSStringFromClass([cv.delegate class]));
        }
        return;
    }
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

static NSMutableSet<NSString *> *gChainLogged;

static void FXLogAncestorChain(UIView *view) {
    if (!gChainLogged) gChainLogged = [NSMutableSet set];
    NSString *name = NSStringFromClass([view class]);
    if ([gChainLogged containsObject:name] || gChainLogged.count > 6) return;
    [gChainLogged addObject:name];
    NSMutableArray *chain = [NSMutableArray array];
    for (UIView *p = view.superview; p && chain.count < 40; p = p.superview) [chain addObject:NSStringFromClass([p class])];
    FXLog(@"ads: chain of %@: %@", name, [chain componentsJoinedByString:@" < "]);
}

static void FXMarkAdView(UIView *view, NSString *why) {
    FXLogAncestorChain(view);
    UICollectionView *cv = nil;
    UICollectionViewCell *cell = FXEnclosingCell(view, &cv);
    if (cell) { FXSetCellSponsored(cell, cv, YES, why); return; }
    static BOOL logged;
    if (!logged) { logged = YES; FXLog(@"ads: %@ not inside a UICollectionViewCell", why); }
}

static void FXCheckImpressionView(UIView *view) {
    if (!view.window || !FXPrefBool(FXKeyNoAds)) return;
    if (FXClassNameIsAdOnly(NSStringFromClass([view class]))) { FXMarkAdView(view, NSStringFromClass([view class])); return; }
    if (!FXViewSaysSponsored(view)) return;
    FXMarkAdView(view, NSStringFromClass([view class]));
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
    for (NSString *name in [FXImpressionClasses() arrayByAddingObjectsFromArray:FXAdOnlyClasses()]) {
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

static NSUInteger gDiagCells;

static BOOL FXTextIsSponsored(NSString *s) {
    // Chỉ khớp nhãn ngắn đúng chữ (dòng phụ dưới tên trang), không khớp nội dung bài viết có chữ này.
    if (![s isKindOfClass:[NSString class]] || s.length > 40) return NO;
    NSString *t = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    for (NSString *p in @[@"Được tài trợ", @"Sponsored"]) {
        if ([t caseInsensitiveCompare:p] == NSOrderedSame) return YES;
        if ([t hasPrefix:[p stringByAppendingString:@" ·"]] || [t hasPrefix:[p stringByAppendingString:@"\u00a0·"]]) return YES;
    }
    return NO;
}

/// Tìm dấu hiệu quảng cáo trong một ô: view trả lời alv2_isSponsored/isAd = YES, component ComponentKit
/// có tên chứa "Sponsored", hoặc nhãn "Được tài trợ"/"Sponsored". Ghi log chẩn đoán cho vài chục ô đầu.
static BOOL FXScanCellForAd(UICollectionViewCell *cell, NSString **why) {
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:cell];
    NSUInteger budget = 1500;
    BOOL diag = gDiagCells < 40;
    NSMutableArray *responders = diag ? [NSMutableArray array] : nil;
    NSMutableArray *hints = diag ? [NSMutableArray array] : nil;
    BOOL found = NO;
    while (queue.count && budget-- && !found) {
        UIView *v = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if (v != cell) {
            NSString *vn = NSStringFromClass([v class]);
            if (FXClassNameIsAdOnly(vn)) { found = YES; if (why) *why = vn; break; }
            if (FXHeaderSaysAdvertiser(v)) { found = YES; if (why) *why = @"header advertiser label"; break; }
            BOOL yes = NO;
            if (FXSafeBool(v, @"alv2_isSponsored", &yes)) {
                if (diag && responders.count < 6) [responders addObject:[NSString stringWithFormat:@"%@=%d", NSStringFromClass([v class]), yes]];
                if (yes) { found = YES; if (why) *why = [NSStringFromClass([v class]) stringByAppendingString:@".alv2_isSponsored"]; }
            }
            if (!found && FXSafeBool(v, @"isAd", &yes) && yes) {
                found = YES;
                if (why) *why = [NSStringFromClass([v class]) stringByAppendingString:@".isAd"];
            }
            if (!found) {
                id comp = FXSafeObject(v, @"ck_component");
                NSString *cn = comp ? NSStringFromClass([comp class]) : nil;
                if (cn && [cn rangeOfString:@"Sponsor" options:NSCaseInsensitiveSearch].location != NSNotFound) {
                    found = YES;
                    if (why) *why = [@"component " stringByAppendingString:cn];
                } else if (diag && cn && hints.count < 4 && ([cn containsString:@"Ad"] || [cn containsString:@"Header"])) {
                    [hints addObject:cn];
                }
            }
            if (!found && FXTextIsSponsored(v.accessibilityLabel)) {
                found = YES;
                if (why) *why = [NSString stringWithFormat:@"label of %@", NSStringFromClass([v class])];
            }
        }
        [queue addObjectsFromArray:v.subviews];
    }
    if (diag && (responders.count || hints.count || found)) {
        gDiagCells++;
        FXLog(@"ads: cell %@ ad=%d impression=[%@] components=[%@]", NSStringFromClass([cell class]), found,
              [responders componentsJoinedByString:@", "], [hints componentsJoinedByString:@", "]);
    }
    return found;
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
    gDiagLogs++;
    if (gDiagLogs <= 3 || gDiagLogs % 200 == 0) {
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
