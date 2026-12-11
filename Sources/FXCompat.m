#import "FXCompat.h"
#import "FXPrefs.h"
#import <dlfcn.h>
#import <mach-o/dyld.h>

@implementation FXHookRecord
@end

static NSMutableArray<FXHookRecord *> *gRecords;

NSArray<FXHookRecord *> *FXHookRecords(void) {
    @synchronized ([FXHookRecord class]) {
        return gRecords ? [gRecords copy] : @[];
    }
}

FXHookRecord *FXRecordHook(NSString *feature, NSString *cls, NSString *sel, NSString *kind, FXHookState state, NSString *note) {
    FXHookRecord *r = [FXHookRecord new];
    r.feature = feature;
    r.className = cls;
    r.selectorName = sel;
    r.kind = kind;
    r.state = state;
    r.note = note;
    @synchronized ([FXHookRecord class]) {
        if (!gRecords) gRecords = [NSMutableArray array];
        [gRecords addObject:r];
    }
    return r;
}

IMP FXSwizzle(Class cls, SEL sel, IMP newImp) {
    if (!cls || !sel || !newImp) return NULL;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NULL;
    IMP orig = method_getImplementation(m);
    const char *types = method_getTypeEncoding(m);
    // Nếu method được kế thừa: thêm override vào chính class này, `orig` là IMP của lớp cha.
    if (!class_addMethod(cls, sel, newImp, types)) {
        orig = method_setImplementation(class_getInstanceMethod(cls, sel), newImp);
    }
    return orig;
}

static NSMethodSignature *FXSig(id obj, SEL sel) {
    if (!obj || ![obj respondsToSelector:sel]) return nil;
    @try {
        return [obj methodSignatureForSelector:sel];
    } @catch (__unused NSException *e) {
        return nil;
    }
}

id FXSafeObject(id obj, NSString *keyPath) {
    id cur = obj;
    for (NSString *comp in [keyPath componentsSeparatedByString:@"."]) {
        if (!cur) return nil;
        SEL sel = NSSelectorFromString(comp);
        NSMethodSignature *sig = FXSig(cur, sel);
        if (!sig || sig.numberOfArguments != 2 || sig.methodReturnType[0] != '@') return nil;
        @try {
            cur = ((id (*)(id, SEL))objc_msgSend)(cur, sel);
        } @catch (__unused NSException *e) {
            return nil;
        }
    }
    return cur;
}

BOOL FXSafeBool(id obj, NSString *selName, BOOL *outValue) {
    SEL sel = NSSelectorFromString(selName);
    NSMethodSignature *sig = FXSig(obj, sel);
    if (!sig || sig.numberOfArguments != 2) return NO;
    char t = sig.methodReturnType[0];
    @try {
        switch (t) {
            case 'B':
            case 'c':
            case 'C':
                if (outValue) *outValue = ((BOOL (*)(id, SEL))objc_msgSend)(obj, sel);
                return YES;
            case 'i': case 'I': case 's': case 'S':
            case 'l': case 'L': case 'q': case 'Q':
                if (outValue) *outValue = ((long long (*)(id, SEL))objc_msgSend)(obj, sel) != 0;
                return YES;
            default:
                return NO;
        }
    } @catch (__unused NSException *e) {
        return NO;
    }
}

void FXLoadFacebookFrameworks(void) {
    NSString *fw = [[NSBundle mainBundle].bundlePath stringByAppendingPathComponent:@"Frameworks"];
    NSArray<NSString *> *names = @[
        @"FBSharedFramework", @"FBSharedDynamicFramework", @"FBSharedModules",
        @"FBMessagingFramework", @"FBCoreFramework",
    ];
    for (NSString *name in names) {
        NSString *bin = [fw stringByAppendingFormat:@"/%@.framework/%@", name, name];
        if ([[NSFileManager defaultManager] fileExistsAtPath:bin]) {
            if (!dlopen(bin.fileSystemRepresentation, RTLD_NOW | RTLD_GLOBAL)) {
                FXLog(@"dlopen %@ failed: %s", name, dlerror());
            }
        }
    }
}

static NSMutableArray<dispatch_block_t> *gImageBlocks;
static volatile int32_t gImagesScheduled;

static void FXRunImageBlocks(void) {
    gImagesScheduled = 0;
    NSArray *blocks;
    @synchronized ([FXHookRecord class]) {
        blocks = [gImageBlocks copy];
    }
    for (dispatch_block_t b in blocks) b();
}

static void FXImageAdded(const struct mach_header *mh, intptr_t slide) {
    if (__sync_bool_compare_and_swap(&gImagesScheduled, 0, 1)) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            FXRunImageBlocks();
        });
    }
}

void FXOnImagesAdded(dispatch_block_t block) {
    static dispatch_once_t once;
    @synchronized ([FXHookRecord class]) {
        if (!gImageBlocks) gImageBlocks = [NSMutableArray array];
        [gImageBlocks addObject:[block copy]];
    }
    dispatch_once(&once, ^{
        _dyld_register_func_for_add_image(FXImageAdded);
    });
}

NSString *FXLogPath(void) {
    return [FXSupportDirectory() stringByAppendingPathComponent:@"fbxamer.log"];
}

void FXLog(NSString *format, ...) {
    va_list ap;
    va_start(ap, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:ap];
    va_end(ap);
    NSLog(@"[fbxamer] %@", msg);

    static dispatch_queue_t q;
    static NSDateFormatter *df;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        q = dispatch_queue_create("fbxamer.log", DISPATCH_QUEUE_SERIAL);
        df = [NSDateFormatter new];
        df.dateFormat = @"yyyy-MM-dd HH:mm:ss.SSS";
    });
    NSDate *now = [NSDate date];
    dispatch_async(q, ^{
        NSString *path = FXLogPath();
        NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
        if ([attrs fileSize] > 2 * 1024 * 1024) {
            [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        }
        if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
            [[NSData data] writeToFile:path atomically:NO];
        }
        NSString *line = [NSString stringWithFormat:@"%@ %@\n", [df stringFromDate:now], msg];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
        [fh seekToEndOfFile];
        [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
        [fh closeFile];
    });
}
