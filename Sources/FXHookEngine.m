#import "FXHookEngine.h"
#import "FXCompat.h"
#import "FXPrefs.h"
#import "FXFeedFilter.h"
#import "FXUI.h"
#import "FXL10n.h"
#import "FXFeatures.h"

// Hook tổng quát: chỉ hỗ trợ method có tối đa 6 tham số kiểu số nguyên/con trỏ/object
// và giá trị trả về void/số nguyên/con trỏ/object (truyền qua thanh ghi x0..x7 trên arm64).
#define FX_MAX_ARGS 6
typedef uintptr_t (*FXRawIMP)(id, SEL, uintptr_t, uintptr_t, uintptr_t, uintptr_t, uintptr_t, uintptr_t);

@interface FXHookContext : NSObject
@property (nonatomic, copy) NSString *className;
@property (nonatomic, copy) NSString *selectorName;
@property (nonatomic) SEL sel;
@property (nonatomic) BOOL classMethod;
@property (nonatomic) FXHookKind kind;
@property (nonatomic, copy) NSString *pref;
@property (nonatomic) IMP orig;
@property (nonatomic) char returnType;
@property (nonatomic) BOOL returnsRetained;   // init/copy/new family: kết quả +1
@property (nonatomic) NSUInteger argCount;
@property (nonatomic, copy) NSArray<NSString *> *argTypes;
@property (nonatomic) BOOL replayable;
@property (nonatomic, strong) FXHookRecord *record;
@end
@implementation FXHookContext
@end

@interface FXPendingCall : NSObject {
@public
    uintptr_t raw[FX_MAX_ARGS];
}
@property (nonatomic, strong) id target;
@property (nonatomic, strong) FXHookContext *ctx;
@property (nonatomic, strong) NSMutableArray *retainedArgs;
@end
@implementation FXPendingCall
@end

#pragma mark - State

static NSMutableArray<FXHookContext *> *gPending;      // chưa gắn được (class chưa nạp)
static NSMutableArray<FXPendingCall *> *gSeenCalls;    // lời gọi "đã xem" bị giữ
static NSMutableArray<dispatch_block_t> *gSeenBlocks;    // lời gọi seen tự hook, phát lại bằng block
static BOOL gAllowThrough;
static BOOL gLowLevelBlocked;
static __thread BOOL tReplaying;

static NSObject *FXLock(void) {
    static NSObject *lock;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ lock = [NSObject new]; });
    return lock;
}

BOOL FXSeenAllowThrough(void) { return gAllowThrough || tReplaying; }
void FXSeenSetAllowThrough(BOOL allow) { gAllowThrough = allow; }
BOOL FXSeenShouldBlock(void) { return FXPrefBool(FXKeyAnonStory) && !FXSeenAllowThrough(); }

NSUInteger FXSeenPendingCount(void) {
    @synchronized (FXLock()) { return gSeenCalls.count; }
}

void FXSeenClearPending(void) {
    @synchronized (FXLock()) {
        [gSeenCalls removeAllObjects];
        [gSeenBlocks removeAllObjects];
    }
}

void FXSeenEnqueueReplay(dispatch_block_t replay) {
    if (!replay) return;
    @synchronized (FXLock()) {
        if (!gSeenBlocks) gSeenBlocks = [NSMutableArray array];
        [gSeenBlocks addObject:[replay copy]];
        if (gSeenBlocks.count > 300) [gSeenBlocks removeObjectAtIndex:0];
    }
}

void FXSeenSetLowLevelBlocked(BOOL blocked) { gLowLevelBlocked = blocked; }

static uintptr_t FXCallOrig(FXHookContext *ctx, id target, const uintptr_t *a) {
    return ((FXRawIMP)ctx.orig)(target, ctx.sel, a[0], a[1], a[2], a[3], a[4], a[5]);
}

static void FXReplay(FXPendingCall *call) {
    BOOL prev = tReplaying;
    tReplaying = YES;
    @try {
        uintptr_t r = FXCallOrig(call.ctx, call.target, call->raw);
        if (call.ctx.returnsRetained && r) CFRelease((CFTypeRef)(void *)r);
    } @catch (NSException *e) {
        FXLog(@"replay %@ %@ failed: %@", call.ctx.className, call.ctx.selectorName, e);
    }
    tReplaying = prev;
}

NSUInteger FXSeenReplayAll(void) {
    NSArray<FXPendingCall *> *calls;
    NSArray<dispatch_block_t> *blocks;
    @synchronized (FXLock()) {
        calls = [gSeenCalls copy];
        blocks = [gSeenBlocks copy];
        [gSeenCalls removeAllObjects];
        [gSeenBlocks removeAllObjects];
    }
    for (FXPendingCall *c in calls) FXReplay(c);
    BOOL prev = tReplaying;
    tReplaying = YES;
    for (dispatch_block_t b in blocks) {
        @try { b(); } @catch (NSException *e) { FXLog(@"replay block failed: %@", e); }
    }
    tReplaying = prev;
    FXLog(@"replayed %lu seen calls", (unsigned long)(calls.count + blocks.count));
    return calls.count + blocks.count;
}

#pragma mark - Signature helpers

static char FXBaseType(const char *t) {
    // Bỏ qua type qualifier: r n N o O R V A
    while (*t && strchr("rnNoORVA", *t)) t++;
    return *t;
}

static BOOL FXTypeIsRegisterSized(char t) {
    return t && strchr("@#:*^cislqCISLQB?", t) != NULL;
}

static BOOL FXSelectorReturnsRetained(NSString *sel) {
    for (NSString *family in @[@"init", @"copy", @"mutableCopy", @"new"]) {
        if ([sel hasPrefix:family]) {
            if (sel.length == family.length) return YES;
            unichar c = [sel characterAtIndex:family.length];
            if (!(c >= 'a' && c <= 'z')) return YES;
        }
    }
    return NO;
}

static NSString *FXKindName(FXHookKind k) {
    switch (k) {
        case FXKindSeen: return @"seen";
        case FXKindNoop: return @"noop";
        case FXKindReturnYES: return @"yes";
        case FXKindFilterAd: return @"ad";
        case FXKindFilterPYMK: return @"pymk";
        case FXKindFilterSuggested: return @"suggested";
        case FXKindFilterReels: return @"reels";
        case FXKindFilterFeed: return @"feed";
        case FXKindConfirmLike: return @"confirm";
        case FXKindBlockAuto: return @"auto";
        case FXKindSeenLocal: return @"seen-local";
    }
    return @"?";
}

static BOOL FXKindFromName(NSString *name, FXHookKind *out) {
    NSDictionary *map = @{
        @"seen": @(FXKindSeen), @"noop": @(FXKindNoop), @"yes": @(FXKindReturnYES),
        @"ad": @(FXKindFilterAd), @"pymk": @(FXKindFilterPYMK), @"suggested": @(FXKindFilterSuggested),
        @"reels": @(FXKindFilterReels), @"feed": @(FXKindFilterFeed), @"confirm": @(FXKindConfirmLike), @"auto": @(FXKindBlockAuto), @"seen-local": @(FXKindSeenLocal),
    };
    NSNumber *n = map[name.lowercaseString];
    if (!n) return NO;
    *out = (FXHookKind)n.integerValue;
    return YES;
}

#pragma mark - Behaviour

static BOOL FXPrefOn(FXHookContext *ctx) {
    return ctx.pref.length == 0 || FXPrefBool(ctx.pref);
}

static FXPendingCall *FXCapture(FXHookContext *ctx, id self, const uintptr_t *a) {
    FXPendingCall *call = [FXPendingCall new];
    call.target = self;
    call.ctx = ctx;
    call.retainedArgs = [NSMutableArray array];
    for (NSUInteger i = 0; i < FX_MAX_ARGS; i++) {
        uintptr_t v = a[i];
        if (i < ctx.argCount && v) {
            NSString *type = ctx.argTypes[i];
            if ([type hasPrefix:@"@"]) {
                id obj = (__bridge id)(void *)v;
                if ([type hasPrefix:@"@?"]) obj = [obj copy]; // block có thể nằm trên stack
                [call.retainedArgs addObject:obj];
                v = (uintptr_t)(__bridge void *)obj;
            }
        }
        call->raw[i] = v;
    }
    return call;
}

static uintptr_t FXDispatch(FXHookContext *ctx, id self, uintptr_t *a) {
    switch (ctx.kind) {
        case FXKindSeenLocal:
            // Tầng trên: cập nhật trạng thái đã xem trên máy (viền story mất đi) rồi mới gọi xuống tầng gửi.
            // Chỉ cho chạy khi tầng gửi đã bị chặn chắc chắn; nếu không, chặn luôn ở đây như trước.
            if (FXPrefBool(FXKeyStoryLocalSeen) && gLowLevelBlocked) {
                if (FXSeenShouldBlock()) FXLog(@"local seen: %@ %@", ctx.className, ctx.selectorName);
                return FXCallOrig(ctx, self, a);
            }
            // fall through
        case FXKindSeen: {
            if (!FXPrefOn(ctx) || FXSeenAllowThrough()) return FXCallOrig(ctx, self, a);
            if (ctx.replayable) {
                FXPendingCall *call = FXCapture(ctx, self, a);
                @synchronized (FXLock()) {
                    if (!gSeenCalls) gSeenCalls = [NSMutableArray array];
                    [gSeenCalls addObject:call];
                    if (gSeenCalls.count > 300) [gSeenCalls removeObjectAtIndex:0];
                }
            }
            FXLog(@"blocked seen: %@ %@", ctx.className, ctx.selectorName);
            return 0;
        }
        case FXKindNoop:
            return FXPrefOn(ctx) ? 0 : FXCallOrig(ctx, self, a);
        case FXKindReturnYES:
            return FXPrefOn(ctx) ? 1 : FXCallOrig(ctx, self, a);
        case FXKindFilterAd:
        case FXKindFilterPYMK:
        case FXKindFilterSuggested:
        case FXKindFilterReels:
        case FXKindFilterFeed: {
            uintptr_t r = FXCallOrig(ctx, self, a);
            if (!r || ctx.returnType != '@' || !FXPrefOn(ctx)) return r;
            id obj = (__bridge id)(void *)r;
            BOOL drop = NO;
            switch (ctx.kind) {
                case FXKindFilterAd: drop = FXLooksLikeAd(obj); break;
                case FXKindFilterPYMK: drop = FXLooksLikePYMK(obj); break;
                case FXKindFilterSuggested: drop = FXLooksLikeSuggested(obj); break;
                case FXKindFilterReels: drop = FXLooksLikeReelsUnit(obj); break;
                default: drop = FXShouldDropFeedObject(obj); break;
            }
            if (!drop) return r;
            if (ctx.returnsRetained) CFRelease((CFTypeRef)(void *)r);
            return 0;
        }
        case FXKindBlockAuto: {
            double idle = FXSecondsSinceLastTouch();
            BOOL block = FXPrefOn(ctx) && idle > 1.0;
            FXLog(@"%@ %@ %@ (arg0=%lu, idle %.1fs)", block ? @"blocked auto" : @"allowed", ctx.className, ctx.selectorName,
                  (unsigned long)a[0], idle);
            return block ? 0 : FXCallOrig(ctx, self, a);
        }
        case FXKindConfirmLike: {
            if (!FXPrefOn(ctx) || tReplaying || !ctx.replayable) return FXCallOrig(ctx, self, a);
            FXPendingCall *call = FXCapture(ctx, self, a);
            dispatch_async(dispatch_get_main_queue(), ^{
                FXConfirm(FXL(@"LikeConfirm.Title"), FXL(@"LikeConfirm.Yes"), ^{ FXReplay(call); });
            });
            return 0;
        }
    }
    return FXCallOrig(ctx, self, a);
}

#pragma mark - Install

static FXHookState FXInstall(FXHookContext *ctx) {
    Class cls = objc_getClass(ctx.className.UTF8String);
    if (!cls) return FXHookStateMissingClass;
    Class target = ctx.classMethod ? object_getClass(cls) : cls;
    Method m = class_getInstanceMethod(target, ctx.sel);
    if (!m) return FXHookStateMissingMethod;

    NSMethodSignature *sig = [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(m)];
    NSUInteger argc = sig.numberOfArguments - 2;
    if (argc > FX_MAX_ARGS) return FXHookStateUnsupported;
    NSMutableArray *types = [NSMutableArray array];
    BOOL replayable = YES;
    for (NSUInteger i = 0; i < argc; i++) {
        const char *t = [sig getArgumentTypeAtIndex:i + 2];
        char b = FXBaseType(t);
        if (!FXTypeIsRegisterSized(b)) return FXHookStateUnsupported;
        if (b == '^' || b == '*') replayable = NO; // con trỏ thô có thể không còn hợp lệ khi phát lại
        while (*t && strchr("rnNoORVA", *t)) t++;
        [types addObject:@(t)];
    }
    char ret = FXBaseType(sig.methodReturnType);
    if (ret != 'v' && !FXTypeIsRegisterSized(ret)) return FXHookStateUnsupported;

    ctx.returnType = ret;
    ctx.argCount = argc;
    ctx.argTypes = types;
    ctx.replayable = replayable;
    ctx.returnsRetained = FXSelectorReturnsRetained(ctx.selectorName);
    if (ctx.kind == FXKindNoop && ctx.returnsRetained) return FXHookStateUnsupported;

    __unsafe_unretained FXHookContext *weakCtx = ctx; // ctx được giữ sống bởi gContexts
    id block = ^uintptr_t(__unsafe_unretained id self, uintptr_t a0, uintptr_t a1, uintptr_t a2, uintptr_t a3, uintptr_t a4, uintptr_t a5) {
        uintptr_t args[FX_MAX_ARGS] = {a0, a1, a2, a3, a4, a5};
        return FXDispatch(weakCtx, self, args);
    };
    IMP orig = FXSwizzle(target, ctx.sel, imp_implementationWithBlock(block));
    if (!orig) return FXHookStateMissingMethod;
    ctx.orig = orig;
    return FXHookStateInstalled;
}

static NSMutableArray<FXHookContext *> *gContexts;

static void FXTryInstall(FXHookContext *ctx) {
    FXHookState st;
    @try {
        st = FXInstall(ctx);
    } @catch (NSException *e) {
        FXLog(@"install %@ %@ threw: %@", ctx.className, ctx.selectorName, e);
        st = FXHookStateUnsupported;
    }
    ctx.record.state = st;
    if (st == FXHookStateInstalled) {
        FXLog(@"hooked %@ %@%@ (%@)", ctx.className, ctx.classMethod ? @"+" : @"-", ctx.selectorName, FXKindName(ctx.kind));
    }
    @synchronized (FXLock()) {
        if (st == FXHookStateMissingClass) {
            if (![gPending containsObject:ctx]) [gPending addObject:ctx];
        } else {
            [gPending removeObject:ctx];
        }
    }
}

static void FXRegisterOne(NSString *cls, NSString *sel, FXHookKind kind, NSString *pref) {
    FXHookContext *ctx = [FXHookContext new];
    ctx.className = cls;
    ctx.classMethod = [sel hasPrefix:@"+"];
    ctx.selectorName = ctx.classMethod ? [sel substringFromIndex:1] : ([sel hasPrefix:@"-"] ? [sel substringFromIndex:1] : sel);
    ctx.sel = NSSelectorFromString(ctx.selectorName);
    ctx.kind = kind;
    ctx.pref = pref;
    ctx.record = FXRecordHook(pref ?: @"-", cls, sel, FXKindName(kind), FXHookStatePending, nil);
    @synchronized (FXLock()) {
        if (!gContexts) gContexts = [NSMutableArray array];
        if (!gPending) gPending = [NSMutableArray array];
        [gContexts addObject:ctx];
    }
    FXTryInstall(ctx);
}

void FXHookEngineRetryPending(void) {
    NSArray *pending;
    @synchronized (FXLock()) { pending = [gPending copy]; }
    for (FXHookContext *ctx in pending) FXTryInstall(ctx);
}

void FXHookEngineRegister(const FXHookSpec *specs, size_t count) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        FXOnImagesAdded(^{ FXHookEngineRetryPending(); });
    });
    for (size_t i = 0; i < count; i++) {
        FXRegisterOne(@(specs[i].cls), @(specs[i].sel), specs[i].kind, specs[i].pref ? @(specs[i].pref) : nil);
    }
}

NSUInteger FXHookEngineRegisterJSON(NSString *json, NSError **error) {
    NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
    if (!data) return 0;
    id arr = [NSJSONSerialization JSONObjectWithData:data options:0 error:error];
    if (![arr isKindOfClass:[NSArray class]]) return 0;
    NSUInteger n = 0;
    for (NSDictionary *d in arr) {
        if (![d isKindOfClass:[NSDictionary class]]) continue;
        NSString *cls = d[@"cls"], *sel = d[@"sel"], *kindName = d[@"kind"], *pref = d[@"pref"];
        FXHookKind kind;
        if (![cls isKindOfClass:[NSString class]] || ![sel isKindOfClass:[NSString class]] ||
            ![kindName isKindOfClass:[NSString class]] || !FXKindFromName(kindName, &kind)) continue;
        FXRegisterOne(cls, sel, kind, [pref isKindOfClass:[NSString class]] ? pref : nil);
        n++;
    }
    return n;
}
