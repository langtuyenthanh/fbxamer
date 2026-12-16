#import "FXPrefs.h"

NSString *const FXPrefsChangedNotification = @"FXPrefsChangedNotification";

static NSString *const kSuite = @"com.fbxamer.prefs";

static NSUserDefaults *FXDefaults(void) {
    static NSUserDefaults *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = [[NSUserDefaults alloc] initWithSuiteName:kSuite];
        [d registerDefaults:@{
            FXKeyAnonStory: @YES,
            FXKeyMarkSeenButton: @YES,
            FXKeyStoryLocalSeen: @YES,
            FXKeyDisableAutoNext: @YES,
            FXKeyNetGuard: @YES,
            FXKeyNetLogger: @NO,
            FXKeySeenPatterns: @"StoriesUpdateSeenState,StorySeen,StoriesSeen,MarkStorySeen,BucketSeen,SnacksSeen",
            FXKeyNoAds: @YES,
            FXKeyNoPYMK: @YES,
            FXKeyNoSuggested: @NO,
            FXKeyNoReelsCarousel: @NO,
            FXKeyDownloadVideo: @YES,
            FXKeyDownloadStory: @YES,
            FXKeyReelsButton: @YES,
            FXKeySideloadFix: @YES,
            FXKeyHideComposer: @NO,
            FXKeyHideStoriesTray: @NO,
            FXKeyLikeConfirm: @YES,
            FXKeyStickerSuggest: @YES,
            FXKeyStickerAnyBox: @NO,
            FXKeyLogTaps: @NO,
            FXKeyAutoClearCache: @NO,
            FXKeyWelcomeShown: @NO,
        }];
    });
    return d;
}

// Cache để các hook gọi thường xuyên không phải chạm NSUserDefaults.
static NSMutableDictionary<NSString *, NSNumber *> *gBoolCache;
static dispatch_queue_t gCacheQueue;

static void FXEnsureCache(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gBoolCache = [NSMutableDictionary dictionary];
        gCacheQueue = dispatch_queue_create("fbxamer.prefs", DISPATCH_QUEUE_CONCURRENT);
    });
}

BOOL FXPrefBool(NSString *key) {
    FXEnsureCache();
    __block NSNumber *v;
    dispatch_sync(gCacheQueue, ^{ v = gBoolCache[key]; });
    if (v) return v.boolValue;
    BOOL b = [FXDefaults() boolForKey:key];
    dispatch_barrier_async(gCacheQueue, ^{ gBoolCache[key] = @(b); });
    return b;
}

void FXSetPrefBool(NSString *key, BOOL value) {
    FXEnsureCache();
    [FXDefaults() setBool:value forKey:key];
    dispatch_barrier_sync(gCacheQueue, ^{ gBoolCache[key] = @(value); });
    [[NSNotificationCenter defaultCenter] postNotificationName:FXPrefsChangedNotification object:key];
}

NSString *FXPrefString(NSString *key) {
    return [FXDefaults() stringForKey:key] ?: @"";
}

void FXSetPrefString(NSString *key, NSString *value) {
    [FXDefaults() setObject:value forKey:key];
    [[NSNotificationCenter defaultCenter] postNotificationName:FXPrefsChangedNotification object:key];
}

void FXResetPrefs(void) {
    FXEnsureCache();
    [FXDefaults() removePersistentDomainForName:kSuite];
    dispatch_barrier_sync(gCacheQueue, ^{ [gBoolCache removeAllObjects]; });
    [[NSNotificationCenter defaultCenter] postNotificationName:FXPrefsChangedNotification object:nil];
}

NSString *FXSupportDirectory(void) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *dir = [docs stringByAppendingPathComponent:@"fbxamer"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}
