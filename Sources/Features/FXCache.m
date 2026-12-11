#import "FXFeatures.h"
#import "FXCompat.h"

static unsigned long long FXClearDirectory(NSString *dir) {
    NSFileManager *fm = [NSFileManager defaultManager];
    unsigned long long total = 0;
    for (NSString *name in [fm contentsOfDirectoryAtPath:dir error:nil]) {
        NSString *path = [dir stringByAppendingPathComponent:name];
        NSDirectoryEnumerator *en = [fm enumeratorAtPath:path];
        BOOL isDir = NO;
        if ([fm fileExistsAtPath:path isDirectory:&isDir] && !isDir) {
            total += [[fm attributesOfItemAtPath:path error:nil] fileSize];
        }
        for (NSString *sub in en) {
            total += [[fm attributesOfItemAtPath:[path stringByAppendingPathComponent:sub] error:nil] fileSize];
        }
        [fm removeItemAtPath:path error:nil];
    }
    return total;
}

unsigned long long FXClearCache(void) {
    NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    unsigned long long freed = 0;
    if (caches) freed += FXClearDirectory(caches);
    freed += FXClearDirectory(NSTemporaryDirectory());
    [[NSURLCache sharedURLCache] removeAllCachedResponses];
    FXLog(@"cleared cache: %llu bytes", freed);
    return freed;
}
