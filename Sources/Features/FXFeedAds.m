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
// Ô bị ẩn được thu về cao 1pt qua collectionView:layout:sizeForItemAtIndexPath: của data source
// (FBComponentCollectionViewDataSource, nằm sau FBNavigationScrollViewDelegateProxy).
//
// Hai điều cần tránh (đã gây "loạn" feed ở bản trước):
//   - ComponentKit tái sử dụng view: view quảng cáo cũ bị ẩn (hidden) nhưng vẫn nằm trong ô bài thường.
//     -> chỉ tính view đang thật sự hiển thị (nó và mọi cha tới ô đều không hidden, alpha > 0).
//   - indexPath dịch chuyển khi feed chèn/xoá bài. -> nhớ quảng cáo theo object model của data source
//     (modelForItemAtIndexPath: ...) nếu có; nếu không có, nhớ theo indexPath nhưng xoá danh sách mỗi khi
//     feed cập nhật. Trạng thái ẩn của ô đi theo item (applyLayoutAttributes:), không dính theo ô tái sử dụng.

#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXHookEngine.h"
#import "FXPrefs.h"
#import <QuartzCore/QuartzCore.h>

static const void *kFXAdHiddenKey = &kFXAdHiddenKey;
static const void *kFXAdScanKey = &kFXAdScanKey;
static NSMapTable<UICollectionView *, NSMutableSet<NSIndexPath *> *> *gCollapsed; // chế độ dự phòng theo indexPath
static NSHashTable *gAdModels;                                                       // chế độ theo model
static NSMutableDictionary<NSString *, NSString *> *gModelSelByClass;                 // lớp data source -> selector ("" = không có)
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

/// Object model của item tại indexPath, lấy từ data source (bền khi indexPath dịch chuyển).
static id FXModelAt(id ds, NSIndexPath *ip) {
    if (!ds || !ip) return nil;
    if (!gModelSelByClass) gModelSelByClass = [NSMutableDictionary dictionary];
    NSString *cls = NSStringFromClass(object_getClass(ds));
    NSString *selName = gModelSelByClass[cls];
    if (!selName) {
        selName = @"";
        for (NSString *cand in @[ @"modelForItemAtIndexPath:", @"modelAtIndexPath:", @"itemModelAtIndexPath:",
                                  @"itemAtIndexPath:", @"objectAtIndexPath:" ]) {
            if ([ds respondsToSelector:NSSelectorFromString(cand)]) { selName = cand; break; }
        }
        gModelSelByClass[cls] = selName;
        FXLog(@"ads: model accessor on %@: %@", cls, selName.length ? selName : @"(none — dùng indexPath)");
    }
    if (!selName.length) return nil;
    id m = nil;
    @try { m = ((id (*)(id, SEL, id))objc_msgSend)(ds, NSSelectorFromString(selName), ip); }
    @catch (__unused NSException *e) { m = nil; }
    if (!m || m == (id)[NSNull null] || [m isKindOfClass:[NSString class]] || [m isKindOfClass:[NSNumber class]]) return nil;
    return m;
}

static NSMapTable *gDataSourceCache; // collection view -> data source thật (weak -> weak)

static id FXSizeDataSource(UICollectionView *cv) {
    if (!cv) return nil;
    if (!gDataSourceCache) gDataSourceCache = [NSMapTable weakToWeakObjectsMapTable];
    id ds = [gDataSourceCache objectForKey:cv];
    if (!ds) {
        ds = FXRealSizeDelegate(cv.delegate, @selector(collectionView:layout:sizeForItemAtIndexPath:));
        if (ds) [gDataSourceCache setObject:ds forKey:cv];
    }
    return ds;
}

/// Item có phải quảng cáo đã nhận diện không. ds có thể nil (tự tìm).
static BOOL FXItemIsAd(UICollectionView *cv, id ds, NSIndexPath *ip) {
    if (!cv || !ip) return NO;
    if (!ds) ds = FXSizeDataSource(cv);
    id m = FXModelAt(ds, ip);
    if (m) return gAdModels && [gAdModels containsObject:m];
    return [FXCollapsedSet(cv, NO) containsObject:ip];
}

static void FXHookSizeForItem(UICollectionView *cv) {
    SEL sel = @selector(collectionView:layout:sizeForItemAtIndexPath:);
    id delegate = FXSizeDataSource(cv);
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
    __block IMP orig = NULL;
    orig = FXSwizzle(cls, sel, imp_implementationWithBlock(^CGSize(id self, UICollectionView *c, UICollectionViewLayout *layout, NSIndexPath *ip) {
        CGSize size = ((CGSize (*)(id, SEL, id, id, id))orig)(self, sel, c, layout, ip);
        if (FXPrefBool(FXKeyNoAds) && FXItemIsAd(c, self, ip)) size.height = 1;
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

/// View đang thật sự hiển thị trong ô: nó và mọi cha tới ô đều không bị ẩn (ComponentKit giữ view tái sử
/// dụng ở trạng thái hidden thay vì gỡ ra).
static BOOL FXVisibleInCell(UIView *v, UIView *cell) {
    if (v.bounds.size.width < 1 || v.bounds.size.height < 1) return NO;
    for (UIView *p = v; p && p != cell; p = p.superview) {
        if (p.hidden || p.alpha < 0.01) return NO;
    }
    return YES;
}

static BOOL FXViewSaysSponsored(UIView *v) {
    BOOL yes = NO;
    if (FXSafeBool(v, @"alv2_isSponsored", &yes) && yes) return YES;
    if (FXSafeBool(v, @"isAd", &yes) && yes) return YES;
    return NO;
}

static void FXMarkCellAd(UICollectionViewCell *cell, UICollectionView *cv, NSString *why) {
    if (!cell || !cv || !FXPrefBool(FXKeyNoAds)) return;
    NSIndexPath *ip = [cv indexPathForCell:cell];
    if (!ip) return;
    FXHookSizeForItem(cv);
    id ds = FXSizeDataSource(cv);
    id m = FXModelAt(ds, ip);
    BOOL added = NO;
    if (m) {
        if (!gAdModels) gAdModels = [NSHashTable weakObjectsHashTable];
        if (![gAdModels containsObject:m]) { [gAdModels addObject:m]; added = YES; }
    } else if (![FXCollapsedSet(cv, NO) containsObject:ip]) {
        [FXCollapsedSet(cv, YES) addObject:ip];
        added = YES;
    }
    cell.hidden = YES;
    objc_setAssociatedObject(cell, kFXAdHiddenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (added) {
        FXLog(@"ads: hid sponsored item %@ (%@)%@", ip, why, m ? [@" model " stringByAppendingString:NSStringFromClass([m class])] : @"");
        dispatch_async(dispatch_get_main_queue(), ^{ [cv.collectionViewLayout invalidateLayout]; });
    }
}

/// Chế độ dự phòng (theo indexPath): ô quét thấy không phải quảng cáo thì bỏ khỏi danh sách thu.
static void FXUnmarkCellIfStale(UICollectionViewCell *cell, UICollectionView *cv) {
    NSIndexPath *ip = [cv indexPathForCell:cell];
    if (!ip) return;
    id ds = FXSizeDataSource(cv);
    if (FXModelAt(ds, ip)) return; // chế độ model: không gỡ (quét có thể chưa thấy nội dung)
    if ([FXCollapsedSet(cv, NO) containsObject:ip]) {
        [FXCollapsedSet(cv, NO) removeObject:ip];
        if (objc_getAssociatedObject(cell, kFXAdHiddenKey)) {
            cell.hidden = NO;
            objc_setAssociatedObject(cell, kFXAdHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        dispatch_async(dispatch_get_main_queue(), ^{ [cv.collectionViewLayout invalidateLayout]; });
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
    UICollectionView *cv = nil;
    UICollectionViewCell *cell = FXEnclosingCell(view, &cv);
    if (cell && !FXVisibleInCell(view, cell)) return; // view tái sử dụng đang bị ẩn trong bài thường
    FXLogAncestorChain(view);
    if (cell) { FXMarkCellAd(cell, cv, why); return; }
    static BOOL logged;
    if (!logged) { logged = YES; FXLog(@"ads: %@ not inside a UICollectionViewCell", why); }
}

static void FXCheckImpressionView(UIView *view) {
    if (!view.window || !FXPrefBool(FXKeyNoAds)) return;
    // Đợi ComponentKit mount xong (đặt hidden cho view tái sử dụng) rồi mới kiểm tra.
    __weak UIView *weakView = view;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIView *v = weakView;
        if (!v.window) return;
        if (FXClassNameIsAdOnly(NSStringFromClass([v class])) || FXViewSaysSponsored(v))
            FXMarkAdView(v, NSStringFromClass([v class]));
    });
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
        if (v != cell && (v.hidden || v.alpha < 0.01)) continue; // view tái sử dụng bị ẩn: bỏ cả nhánh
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
        if (ad) FXMarkCellAd(cell, cv, why ?: @"scan");
        else FXUnmarkCellIfStale(cell, cv);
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

#pragma mark - C. Chặn từ nguồn: phần "quảng cáo" của pool bảng tin không cấp bài nào

// Bảng tin 589 dùng client-side ranking (CSR): bài được lấy dần từ các "section" của pool
// (FBCSRDefaultDataSourceModelPoolSection). Section quảng cáo dùng ranker FBNewsFeedSponsoredRanker.
// Cho section đó trả lời "không còn bài hợp lệ để cấp" -> quảng cáo không bao giờ được chèn vào feed,
// chỗ trống được lấp bằng bài thường. Lớp ẩn theo view (A, B) vẫn giữ làm dự phòng.

static const void *kFXAdSectionKey = &kFXAdSectionKey;

static BOOL FXIsAdPoolSection(id section) {
    NSNumber *cached = objc_getAssociatedObject(section, kFXAdSectionKey);
    if (cached) return cached.boolValue;
    NSString *rankerName = nil, *ident = nil;
    Ivar iv = class_getInstanceVariable(object_getClass(section), "_ranker");
    if (iv) {
        id ranker = object_getIvar(section, iv);
        if (ranker) rankerName = NSStringFromClass([ranker class]);
    }
    id idv = FXSafeObject(section, @"identifier");
    if ([idv isKindOfClass:[NSString class]]) ident = idv;
    BOOL ad = (rankerName && [rankerName rangeOfString:@"Sponsored" options:NSCaseInsensitiveSearch].location != NSNotFound) ||
              (ident && [ident rangeOfString:@"sponsor" options:NSCaseInsensitiveSearch].location != NSNotFound);
    objc_setAssociatedObject(section, kFXAdSectionKey, @(ad), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    FXLog(@"ads: pool section %@ ranker=%@ -> %@", ident ?: @"?", rankerName ?: @"?", ad ? @"QUẢNG CÁO (chặn cấp bài)" : @"bài thường");
    return ad;
}

// ---- Lọc từng bài theo loại (PYMK, băng chuyền Reels, bài gợi ý) ----------------------------------------
// wrappedModel.model là edge bảng tin (FBNewsFeedEdgeExtraFieldsFragment): có `category` và `node` (GraphQL,
// tên loại qua graphQLTypeName / _Typename). Section "Shorts" của bảng tin là Reels.

static const void *kFXModelVerdictKey = &kFXModelVerdictKey;
static NSMutableSet<NSString *> *gLoggedKinds;

static NSString *FXStr(id obj, NSString *keyPath) {
    id v = FXSafeObject(obj, keyPath);
    return [v isKindOfClass:[NSString class]] && [v length] ? v : nil;
}

static BOOL FXContainsAny(NSString *s, NSArray<NSString *> *needles) {
    if (!s) return NO;
    for (NSString *n in needles)
        if ([s rangeOfString:n options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    return NO;
}

/// 0 = để nguyên, 1 = PYMK, 2 = Reels, 3 = bài gợi ý. Kết quả gắn vào wrapped model (không tính lại).
static NSInteger FXModelVerdict(id section, id wrapped) {
    NSNumber *cached = objc_getAssociatedObject(wrapped, kFXModelVerdictKey);
    if (cached) return cached.integerValue;
    id model = FXSafeObject(wrapped, @"model");
    NSString *sectionID = FXStr(section, @"identifier") ?: FXStr(wrapped, @"sectionIdentifier");
    NSString *category = FXStr(model, @"category");
    NSString *type = FXStr(model, @"node.graphQLTypeName") ?: FXStr(model, @"node._Typename");
    id node = FXSafeObject(model, @"node");
    NSString *nodeClass = node ? NSStringFromClass([node class]) : nil;
    NSString *gap = FXStr(model, @"minGapTypeIndexString");
    NSArray *fields = [NSArray arrayWithObjects:category ?: @"", type ?: @"", nodeClass ?: @"", gap ?: @"", nil];
    NSString *all = [fields componentsJoinedByString:@" "];

    NSInteger v = 0;
    if (FXContainsAny(all, @[ @"PeopleYouMayKnow", @"PYMK", @"PEOPLE_YOU_MAY_KNOW", @"FriendSuggestion" ])) v = 1;
    else if ([sectionID isEqualToString:@"Shorts"] ||
             FXContainsAny(all, @[ @"ReelsUnit", @"ShortsUnit", @"ReelsTray", @"ShortsTray", @"ReelsCarousel",
                                   @"ShortsCarousel", @"FB_SHORTS", @"REELS_" ])) v = 2;
    else if (FXContainsAny(category, @[ @"SUGGEST", @"RECOMMEND", @"UNCONNECTED" ])) v = 3;
    objc_setAssociatedObject(wrapped, kFXModelVerdictKey, @(v), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    static NSObject *kindLock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ kindLock = [NSObject new]; });
    // Chẩn đoán: ghi mỗi tổ hợp (section, category, loại) một lần để hoàn thiện bộ lọc.
    NSString *kind = [NSString stringWithFormat:@"%@|%@|%@|%@", sectionID, category, type ?: nodeClass, gap];
    @synchronized (kindLock) {
        if (!gLoggedKinds) gLoggedKinds = [NSMutableSet set];
        if (gLoggedKinds.count < 80 && ![gLoggedKinds containsObject:kind]) {
            [gLoggedKinds addObject:kind];
            FXLog(@"feed kind: section=%@ category=%@ type=%@ node=%@ gap=%@ -> %@", sectionID, category, type, nodeClass, gap,
                  @[ @"giữ", @"PYMK", @"Reels", @"gợi ý" ][v]);
        }
    }
    return v;
}

static BOOL FXShouldDropModel(id section, id wrapped) {
    BOOL pymk = FXPrefBool(FXKeyNoPYMK), reels = FXPrefBool(FXKeyNoReelsCarousel), sugg = FXPrefBool(FXKeyNoSuggested);
    if (!pymk && !reels && !sugg) return NO;
    NSInteger v = FXModelVerdict(section, wrapped);
    BOOL drop = (v == 1 && pymk) || (v == 2 && reels) || (v == 3 && sugg);
    if (v) {
        static NSUInteger logged;
        if (logged < 40) {
            logged++;
            FXLog(@"feed filter: %@ -> %@ (noPYMK=%d noReelsCarousel=%d noSuggested=%d)",
                  @[ @"", @"PYMK", @"Reels", @"gợi ý" ][v], drop ? @"ẩn" : @"giữ", pymk, reels, sugg);
        }
    }
    return drop;
}

static void FXInstallAdPoolBlock(void) {
    static BOOL done;
    if (done) return;
    Class cls = NSClassFromString(@"FBCSRDefaultDataSourceModelPoolSection");
    if (!cls) return;
    done = YES;

    SEL selAvail = NSSelectorFromString(@"_isWrappedModelAvailableToVend:");
    __block IMP oAvail = NULL;
    oAvail = FXSwizzle(cls, selAvail, imp_implementationWithBlock(^BOOL(id self, id wrapped) {
        if (FXPrefBool(FXKeyNoAds) && FXIsAdPoolSection(self)) return NO;
        BOOL ok = ((BOOL (*)(id, SEL, id))oAvail)(self, selAvail, wrapped);
        if (ok && wrapped && FXShouldDropModel(self, wrapped)) return NO;
        return ok;
    }));

    SEL selCount = NSSelectorFromString(@"availableValidCount");
    __block IMP oCount = NULL;
    oCount = FXSwizzle(cls, selCount, imp_implementationWithBlock(^unsigned long long(id self) {
        if (FXPrefBool(FXKeyNoAds) && FXIsAdPoolSection(self)) return 0;
        if (FXPrefBool(FXKeyNoReelsCarousel) && [FXStr(self, @"identifier") isEqualToString:@"Shorts"]) return 0;
        return ((unsigned long long (*)(id, SEL))oCount)(self, selCount);
    }));

    SEL selAll = NSSelectorFromString(@"allAvailableValidWrappedModels");
    __block IMP oAll = NULL;
    oAll = FXSwizzle(cls, selAll, imp_implementationWithBlock(^id(id self) {
        id r = ((id (*)(id, SEL))oAll)(self, selAll);
        if (FXPrefBool(FXKeyNoAds) && FXIsAdPoolSection(self)) {
            if ([r isKindOfClass:[NSArray class]]) return @[];
            if ([r isKindOfClass:[NSOrderedSet class]]) return [NSOrderedSet orderedSet];
            if ([r isKindOfClass:[NSSet class]]) return [NSSet set];
        }
        return r;
    }));

    for (NSArray *h in @[ @[@"_isWrappedModelAvailableToVend:", [NSValue valueWithPointer:(const void *)oAvail]],
                          @[@"availableValidCount", [NSValue valueWithPointer:(const void *)oCount]],
                          @[@"allAvailableValidWrappedModels", [NSValue valueWithPointer:(const void *)oAll]] ]) {
        BOOL ok = [h[1] pointerValue] != NULL;
        FXRecordHook(FXKeyNoAds, @"FBCSRDefaultDataSourceModelPoolSection", h[0], @"ad-pool",
                     ok ? FXHookStateInstalled : FXHookStateMissingMethod, nil);
        FXLog(@"ads: pool hook %@ %@", h[0], ok ? @"OK" : @"missing");
    }
}

#pragma mark - Install

void FXInstallFeedAds(void) {
    FXInstallAdPoolBlock();
    FXTryImpressionHooks();
    FXTryFeedScanHook();
    FXOnImagesAdded(^{
        FXInstallAdPoolBlock();
        FXTryImpressionHooks();
        FXTryFeedScanHook();
    });

    // Chế độ dự phòng theo indexPath: feed nạp lại / chèn / xoá bài thì indexPath cũ không còn đúng,
    // bỏ danh sách (quảng cáo được nhận diện lại khi hiện ra). Chế độ model không bị ảnh hưởng.
    oReload = FXSwizzle([UICollectionView class], @selector(reloadData), imp_implementationWithBlock(^(UICollectionView *self) {
        [FXCollapsedSet(self, NO) removeAllObjects];
        ((void (*)(id, SEL))oReload)(self, @selector(reloadData));
    }));
    static IMP oBatch;
    oBatch = FXSwizzle([UICollectionView class], @selector(performBatchUpdates:completion:),
                       imp_implementationWithBlock(^(UICollectionView *self, id updates, id completion) {
        [FXCollapsedSet(self, NO) removeAllObjects];
        ((void (*)(id, SEL, id, id))oBatch)(self, @selector(performBatchUpdates:completion:), updates, completion);
    }));
    for (NSString *selName in @[ @"insertItemsAtIndexPaths:", @"deleteItemsAtIndexPaths:", @"insertSections:",
                                 @"deleteSections:", @"reloadSections:" ]) {
        SEL sel = NSSelectorFromString(selName);
        __block IMP o = NULL;
        o = FXSwizzle([UICollectionView class], sel, imp_implementationWithBlock(^(UICollectionView *self, id arg) {
            [FXCollapsedSet(self, NO) removeAllObjects];
            ((void (*)(id, SEL, id))o)(self, sel, arg);
        }));
    }
    // Trạng thái ẩn đi theo item chứ không theo ô (ô được tái sử dụng cho bài khác).
    oApplyAttrs = FXSwizzle([UICollectionViewCell class], @selector(applyLayoutAttributes:),
                            imp_implementationWithBlock(^(UICollectionViewCell *self, UICollectionViewLayoutAttributes *attrs) {
        ((void (*)(id, SEL, id))oApplyAttrs)(self, @selector(applyLayoutAttributes:), attrs);
        UICollectionView *cv = [self.superview isKindOfClass:[UICollectionView class]] ? (UICollectionView *)self.superview : nil;
        static Class feedClass;
        if (!feedClass) feedClass = NSClassFromString(@"FBNewsFeedCollectionView");
        if (!cv || !feedClass || ![cv isKindOfClass:feedClass] ||
            attrs.representedElementCategory != UICollectionElementCategoryCell) return;
        BOOL ad = FXPrefBool(FXKeyNoAds) && (gAdModels.count || FXCollapsedSet(cv, NO).count) && FXItemIsAd(cv, nil, attrs.indexPath);
        if (ad) {
            self.hidden = YES;
            objc_setAssociatedObject(self, kFXAdHiddenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else if (objc_getAssociatedObject(self, kFXAdHiddenKey)) {
            self.hidden = attrs.hidden;
            objc_setAssociatedObject(self, kFXAdHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }));
}
