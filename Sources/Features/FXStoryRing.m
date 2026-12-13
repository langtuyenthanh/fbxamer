// Bỏ viền xanh (story chưa xem) trên avatar sau khi xem ẩn danh — CHỈ trên máy.
//
// Log trên Facebook 589 cho thấy story của bạn bè và người lạ đều gửi "đã xem" qua
// FBSnacksBucketsSeenStateManager -_sendSeenThreadIDsWithBucket:session: (đang bị chặn). Với bạn bè,
// Facebook tự ghi trạng thái đã xem trên máy qua FBSnacksSeenStateWriting -setHasSeenBucketWithID:…
// nên viền mất; với người lạ thì không, viền chỉ mất khi server trả về đã xem.
//
// Cập nhật: viền trên khay story đọc từ fragment GraphQL, xem phần "Khay story" bên dưới.
//
// Ở đây KHÔNG đụng tới đường gửi: chỉ ghi lại bucket bị chặn, và khi đóng trình xem story thì với
// những bucket Facebook chưa tự ghi, gọi các hàm ghi trạng thái cục bộ:
//   - FBSnacksBucket -setIsSeen:YES
//   - <FBSnacksSeenStateWriting> / FBSnacksBucketSeenStateTracker -setHasSeenBucketWithID:lastSeenThreadID:isLastIndex:
// Các hàm này đúng là thứ Facebook dùng cho story bạn bè khi đang bị chặn gửi, nên không gửi gì lên server.

#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXHookEngine.h"
#import "FXPrefs.h"

// Writer/tracker mới nhất của mỗi lớp, giữ strong: writer của trình xem story bị giải phóng khi đóng trình
// xem, trước lúc flush (log: "0 writers"), nên phải giữ lại để đánh dấu sau khi đóng.
static NSMutableDictionary<NSString *, id> *gWriters;
static NSMutableSet<NSString *> *gWrittenBuckets;              // bucket Facebook đã tự ghi trong lần xem này
static NSMutableDictionary<NSString *, NSDictionary *> *gPending; // bucketID -> {bucket, threadID}
static SEL gSetHasSeenSel;

static NSObject *FXRingLock(void) {
    static NSObject *o;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ o = [NSObject new]; });
    return o;
}

static void FXAddWriter(id w) {
    if (!w || ![w respondsToSelector:gSetHasSeenSel]) return;
    @synchronized (FXRingLock()) {
        if (!gWriters) gWriters = [NSMutableDictionary dictionary];
        NSString *cls = NSStringFromClass([w class]);
        if (gWriters[cls] != w) {
            gWriters[cls] = w;
            FXLog(@"ring: writer %@", cls);
        }
    }
}

static NSString *FXBucketID(id bucket) {
    for (NSString *k in @[@"bucketID", @"bucketId", @"identifier", @"id", @"ID", @"strongID"]) {
        id v = FXSafeObject(bucket, k);
        if ([v isKindOfClass:[NSString class]] && [v length]) return v;
        if ([v isKindOfClass:[NSNumber class]]) return [v stringValue];
    }
    return nil;
}

static id FXLastOf(id collection) {
    if ([collection isKindOfClass:[NSArray class]]) return [collection lastObject];
    if ([collection isKindOfClass:[NSOrderedSet class]]) return [collection lastObject];
    if ([collection isKindOfClass:[NSSet class]]) return [collection anyObject];
    if ([collection isKindOfClass:[NSString class]]) return collection;
    return nil;
}

/// ID chuỗi của một thread (story card), ví dụ "UzpfSVNDOj…".
static NSString *FXThreadIDOf(id thread) {
    if ([thread isKindOfClass:[NSString class]]) return thread;
    // FBSnacksThread (589) không có thuộc tính ID trực tiếp: ID GraphQL của story ("UzpfSVND...") nằm ở
    // threadFragment.id; diffIdentifier (IGListDiffable) / cacheId là dự phòng. Ưu tiên giá trị đúng dạng ID story.
    NSString *fallback = nil;
    for (NSString *k in @[@"threadFragment.id", @"threadFragment.strongId", @"threadFragment.strong_id__",
                          @"diffIdentifier", @"threadID", @"threadId", @"storyThreadID", @"id", @"identifier",
                          @"storyID", @"cardID", @"strongID", @"cacheId", @"threadFragment.cacheId"]) {
        id v = FXSafeObject(thread, k);
        if (![v isKindOfClass:[NSString class]] || ![v length]) continue;
        if ([v hasPrefix:@"Uzpf"]) return v;
        if (!fallback) fallback = v;
    }
    return fallback;
}

/// Thread cuối cùng của bucket (để đánh dấu cả bucket đã xem). Thử các tên thuộc tính thường gặp.
static NSString *FXLastThreadIDOfBucket(id bucket) {
    for (NSString *k in @[@"threads", @"seedThreads", @"threadIDs", @"threadIds", @"storyThreads", @"cards", @"storyCards",
                          @"orderedThreads", @"unseenThreads", @"allThreads"]) {
        id coll = FXSafeObject(bucket, k);
        id last = FXLastOf(coll);
        if (!last && [coll respondsToSelector:@selector(lastObject)]) last = [coll lastObject];
        NSString *tid = FXThreadIDOf(last);
        if (tid) return tid;
    }
    for (NSString *k in @[@"lastThreadID", @"latestThreadID", @"lastThreadId", @"latestThreadId"]) {
        id v = FXSafeObject(bucket, k);
        if ([v isKindOfClass:[NSString class]] && [v length]) return v;
    }
    return nil;
}

/// Ghi một lần vào log các thuộc tính của class bucket có tên liên quan tới thread (để tìm đúng accessor).
static void FXLogBucketShape(id bucket) {
    static NSMutableSet *logged;
    NSString *name = NSStringFromClass([bucket class]);
    if (!logged) logged = [NSMutableSet set];
    if ([logged containsObject:name]) return;
    [logged addObject:name];
    NSMutableArray *props = [NSMutableArray array];
    for (Class c = [bucket class]; c && c != [NSObject class]; c = class_getSuperclass(c)) {
        unsigned int n = 0;
        objc_property_t *list = class_copyPropertyList(c, &n);
        for (unsigned int i = 0; i < n; i++) {
            NSString *pn = @(property_getName(list[i]));
            NSString *l = pn.lowercaseString;
            if ([l containsString:@"thread"] || [l containsString:@"card"] || [l containsString:@"stor"] || [l containsString:@"seen"]) {
                [props addObject:[NSString stringWithFormat:@"%@ %s", pn, property_getAttributes(list[i])]];
            }
        }
        free(list);
    }
    FXLog(@"ring: bucket class %@ props: %@", name, [props componentsJoinedByString:@" | "]);
}

#pragma mark - Hooks

static IMP oSendSeen;
static NSMutableSet<NSString *> *gHookedWriterClasses;

static void FXTryRingHooks(void) {
    if (!gHookedWriterClasses) gHookedWriterClasses = [NSMutableSet set];
    // 1. Writer/tracker: ghi nhận instance + bucket Facebook đã tự đánh dấu (chỉ quan sát, luôn gọi gốc).
    for (NSString *name in @[@"FBSnacksSurfaceAwareSeenStateWriter", @"FBSnacksBucketSeenStateTracker"]) {
        if ([gHookedWriterClasses containsObject:name]) continue;
        Class cls = NSClassFromString(name);
        if (!cls || !class_getInstanceMethod(cls, gSetHasSeenSel)) continue;
        __block IMP orig = NULL;
        SEL sel = gSetHasSeenSel;
        orig = FXSwizzle(cls, sel, imp_implementationWithBlock(^(id self, id bucketID, id threadID, BOOL isLast) {
            FXAddWriter(self);
            if ([bucketID isKindOfClass:[NSString class]]) {
                @synchronized (FXRingLock()) {
                    if (!gWrittenBuckets) gWrittenBuckets = [NSMutableSet set];
                    [gWrittenBuckets addObject:bucketID];
                }
            }
            FXLog(@"ring: %@ setHasSeenBucket %@ (%@) thread %@ (%@) last=%d", NSStringFromClass([self class]),
                  bucketID, [bucketID class], threadID, [threadID class], isLast);
            ((void (*)(id, SEL, id, id, BOOL))orig)(self, sel, bucketID, threadID, isLast);
        }));
        if (orig) {
            [gHookedWriterClasses addObject:name];
            FXRecordHook(FXKeyStoryLocalSeen, name, NSStringFromSelector(sel), @"ring", FXHookStateInstalled, nil);
        }
    }

    // 2. Đường gửi đang bị chặn: chỉ ghi lại bucket + thread để đánh dấu cục bộ sau. Gắn chồng lên hook
    //    của bảng (FXHookTables) nên phải chạy sau FXInstallTableHooks; luôn gọi tiếp IMP trước đó.
    if (!oSendSeen) {
        Class cls = NSClassFromString(@"FBSnacksBucketsSeenStateManager");
        SEL sel = NSSelectorFromString(@"_sendSeenThreadIDsWithBucket:session:");
        SEL unsentSel = NSSelectorFromString(@"unsentPerBucketSeenThreadIDsForBucket:");
        if (cls && class_getInstanceMethod(cls, sel)) {
            oSendSeen = FXSwizzle(cls, sel, imp_implementationWithBlock(^(id self, id bucket, id session) {
                if (FXSeenShouldBlock() && FXPrefBool(FXKeyStoryLocalSeen) && bucket) {
                    NSString *bid = FXBucketID(bucket);
                    id thread = nil;
                    if ([self respondsToSelector:unsentSel]) {
                        @try { thread = FXThreadIDOf(FXLastOf(((id (*)(id, SEL, id))objc_msgSend)(self, unsentSel, bucket))); } @catch (__unused NSException *e) {}
                    }
                    if (!thread) thread = FXLastThreadIDOfBucket(bucket);
                    if (!thread) FXLogBucketShape(bucket);
                    if (bid) {
                        @synchronized (FXRingLock()) {
                            if (!gPending) gPending = [NSMutableDictionary dictionary];
                            NSMutableDictionary *d = [NSMutableDictionary dictionaryWithObject:bucket forKey:@"bucket"];
                            if (thread) d[@"thread"] = thread;
                            else if (gPending[bid][@"thread"]) d[@"thread"] = gPending[bid][@"thread"];
                            gPending[bid] = d;
                        }
                    }
                }
                ((void (*)(id, SEL, id, id))oSendSeen)(self, sel, bucket, session);
            }));
            FXRecordHook(FXKeyStoryLocalSeen, @"FBSnacksBucketsSeenStateManager", @"_sendSeenThreadIDsWithBucket:session:", @"ring",
                         oSendSeen ? FXHookStateInstalled : FXHookStateMissingMethod, nil);
        }
    }
}

#pragma mark - Khay story: viền theo dữ liệu GraphQL

// Log cho thấy các hàm ghi cục bộ ở trên có chạy nhưng viền vẫn còn: khay story vẽ viền theo fragment
// GraphQL của bucket (FBSnacksTrayBucketFragment), chỉ cập nhật khi server xác nhận. Với bucket đã xem
// ẩn danh, trả về "đã xem" ở các trường cục bộ của fragment:
//   localOverrideSeenStateIsNonNull / localOverrideSeenStateValue -> YES, cappedUnseenThreadCountValue -> 0.
// Chỉ là đọc dữ liệu trên máy; không gọi gì lên server. Danh sách lưu trong file, tự xoá sau 26 giờ.

static NSMutableDictionary<NSString *, NSDate *> *gLocalSeen; // bucketID -> thời điểm xem

static NSString *FXLocalSeenPath(void) {
    return [FXSupportDirectory() stringByAppendingPathComponent:@"local-seen-buckets.plist"];
}

static NSMutableDictionary<NSString *, NSDate *> *FXLocalSeen(void) {
    if (!gLocalSeen) {
        gLocalSeen = [NSMutableDictionary dictionary];
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:FXLocalSeenPath()];
        NSDate *cutoff = [NSDate dateWithTimeIntervalSinceNow:-26 * 3600];
        for (NSString *k in d) {
            NSDate *t = d[k];
            if ([k isKindOfClass:[NSString class]] && [t isKindOfClass:[NSDate class]] && [t compare:cutoff] == NSOrderedDescending)
                gLocalSeen[k] = t;
        }
    }
    return gLocalSeen;
}

static void FXRememberLocallySeen(NSString *bid) {
    if (![bid isKindOfClass:[NSString class]] || !bid.length) return;
    @synchronized (FXRingLock()) {
        FXLocalSeen()[bid] = [NSDate date];
        [FXLocalSeen() writeToFile:FXLocalSeenPath() atomically:YES];
    }
}

static BOOL FXFragmentLocallySeen(id fragment) {
    if (!FXPrefBool(FXKeyStoryLocalSeen)) return NO;
    NSString *gid = nil;
    for (NSString *k in @[ @"graphQLID", @"strongId", @"primaryKeyValue", @"id" ]) {
        gid = FXSafeObject(fragment, k);
        if ([gid isKindOfClass:[NSString class]] && gid.length) break;
        gid = nil;
    }
    if (![gid isKindOfClass:[NSString class]] || !gid.length) return NO;
    BOOL seen;
    static NSMutableSet *sampled;
    @synchronized (FXRingLock()) {
        seen = FXLocalSeen()[gid] != nil;
        // Chẩn đoán: vài ID fragment đầu tiên, để so với ID bucket trong "ring: marked bucket …".
        if (!sampled) sampled = [NSMutableSet set];
        if (sampled.count < 6 && ![sampled containsObject:gid]) {
            [sampled addObject:gid];
            FXLog(@"ring: tray fragment id %@ (%@)", gid, NSStringFromClass([fragment class]));
        }
    }
    static NSUInteger logged;
    if (seen && logged < 20) { logged++; FXLog(@"ring: tray fragment %@ (%@) -> seen locally", gid, NSStringFromClass([fragment class])); }
    return seen;
}

// Model GraphQL của Facebook (FBMem…, lớp con của FBMemModelObject) không có method cố định: accessor được
// tạo lúc chạy qua +resolveInstanceMethod:. Vì vậy móc vào đó: khi một accessor ta cần vừa được tạo cho một
// lớp, thay nó trên lớp đó. (Duyệt protocol FBSnacksTrayBucketFragment không thấy lớp nào — log "0 classes".)

static NSMutableSet<NSString *> *gTrayHooked; // "Lớp|selector"

static void FXHookTrayAccessor(Class cls, SEL sel) {
    NSString *name = NSStringFromSelector(sel);
    int kind = [name isEqualToString:@"cappedUnseenThreadCountValue"] ? 2 : 1;
    NSString *key = [NSString stringWithFormat:@"%@|%@", NSStringFromClass(cls), name];
    @synchronized (FXRingLock()) {
        if (!gTrayHooked) gTrayHooked = [NSMutableSet set];
        if ([gTrayHooked containsObject:key]) return;
        [gTrayHooked addObject:key];
    }
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    char rt = method_getTypeEncoding(m)[0];
    IMP done = NULL;
    if (kind == 1 && (rt == 'B' || rt == 'c')) {
        __block IMP o = NULL;
        o = FXSwizzle(cls, sel, imp_implementationWithBlock(^BOOL(id self) {
            if (FXFragmentLocallySeen(self)) return YES;
            return ((BOOL (*)(id, SEL))o)(self, sel);
        }));
        done = o;
    } else if (kind == 2 && (rt == 'q' || rt == 'l')) {
        __block IMP o = NULL;
        o = FXSwizzle(cls, sel, imp_implementationWithBlock(^long long(id self) {
            if (FXFragmentLocallySeen(self)) return 0;
            return ((long long (*)(id, SEL))o)(self, sel);
        }));
        done = o;
    }
    FXLog(@"ring: tray accessor %@ %@ (type %c)", key, done ? @"hooked" : @"skipped", rt);
}

static void FXInstallTrayRingOverride(void) {
    Class base = NSClassFromString(@"FBMemModelObject");
    if (!base) { FXLog(@"ring: FBMemModelObject not found"); return; }
    NSSet *wanted = [NSSet setWithObjects:@"localOverrideSeenStateIsNonNull", @"localOverrideSeenStateValue",
                                          @"cappedUnseenThreadCountValue", nil];
    SEL rsel = @selector(resolveInstanceMethod:);
    __block IMP orig = NULL;
    orig = FXSwizzle(object_getClass(base), rsel, imp_implementationWithBlock(^BOOL(Class self, SEL sel) {
        BOOL r = ((BOOL (*)(id, SEL, SEL))orig)(self, rsel, sel);
        if (r) {
            NSString *n = NSStringFromSelector(sel);
            if ([wanted containsObject:n]) {
                FXHookTrayAccessor(self, sel);
            } else if ([n rangeOfString:@"seen" options:NSCaseInsensitiveSearch].location != NSNotFound) {
                // Chẩn đoán: các trường "seen" khác mà app đọc (để biết khay story dùng trường nào).
                static NSUInteger logged;
                if (logged < 40) { logged++; FXLog(@"ring: resolved %@ -%@", NSStringFromClass(self), n); }
            }
        }
        return r;
    }));
    FXLog(@"ring: tray override via +[FBMemModelObject resolveInstanceMethod:] %@", orig ? @"OK" : @"failed");
}

#pragma mark - Public

void FXStoryRingNoteViewController(UIViewController *vc) {
    // Lấy writer từ FBSnacksBucketViewController (ivar _seenStateWriter) để có sẵn cả khi chưa xem story bạn bè.
    static Class bucketVC;
    static Ivar writerIvar;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ gSetHasSeenSel = NSSelectorFromString(@"setHasSeenBucketWithID:lastSeenThreadID:isLastIndex:"); });
    if (!bucketVC) {
        bucketVC = NSClassFromString(@"FBSnacksBucketViewController");
        if (bucketVC) writerIvar = class_getInstanceVariable(bucketVC, "_seenStateWriter");
    }
    if (!bucketVC || !writerIvar || ![vc isKindOfClass:bucketVC]) return;
    FXAddWriter(object_getIvar(vc, writerIvar));
}

void FXStoryRingFlush(void) {
    NSDictionary<NSString *, NSDictionary *> *pending;
    NSArray *writers;
    NSSet *written;
    @synchronized (FXRingLock()) {
        pending = [gPending copy];
        written = [gWrittenBuckets copy];
        writers = gWriters.allValues;
        [gPending removeAllObjects];
        [gWrittenBuckets removeAllObjects];
    }
    if (!pending.count || !FXPrefBool(FXKeyStoryLocalSeen) || !FXSeenShouldBlock()) return;
    SEL setIsSeen = NSSelectorFromString(@"setIsSeen:");
    for (NSString *bid in pending) {
        if ([written containsObject:bid]) continue; // Facebook đã tự đánh dấu (story bạn bè)
        id bucket = pending[bid][@"bucket"];
        id thread = pending[bid][@"thread"] ?: FXLastThreadIDOfBucket(bucket);
        @try {
            if ([bucket respondsToSelector:setIsSeen]) ((void (*)(id, SEL, BOOL))objc_msgSend)(bucket, setIsSeen, YES);
            if (thread) {
                for (id w in writers) {
                    ((void (*)(id, SEL, id, id, BOOL))objc_msgSend)(w, gSetHasSeenSel, bid, thread, YES);
                }
            }
        } @catch (NSException *e) {
            FXLog(@"ring: mark %@ failed: %@", bid, e);
        }
        FXLog(@"ring: marked bucket %@ seen locally (thread %@, %lu writers)", bid, thread, (unsigned long)writers.count);
        FXRememberLocallySeen(bid);
    }
}

void FXInstallStoryRing(void) {
    gSetHasSeenSel = NSSelectorFromString(@"setHasSeenBucketWithID:lastSeenThreadID:isLastIndex:");
    FXTryRingHooks();
    FXOnImagesAdded(^{ FXTryRingHooks(); });
    FXInstallTrayRingOverride();
}
