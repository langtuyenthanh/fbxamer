// Tải media: tìm nguồn video/ảnh đang hiển thị trong một cây view.
//   1. Model playback của Facebook (HD/SD URL) qua getter an toàn
//   2. AVPlayerLayer -> AVURLAsset (http/https)
//   3. Ảnh lớn nhất đang hiển thị (UIImageView hoặc CALayer.contents)

#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXPrefs.h"
#import "FXL10n.h"
#import "FXUI.h"
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>

#pragma mark - Downloader

@interface FXDownloader : NSObject <NSURLSessionDownloadDelegate>
+ (void)downloadVideoURL:(NSURL *)url;
+ (void)saveImage:(UIImage *)image;
@end

@implementation FXDownloader {
    FXProgressHUD *_hud;
    NSURLSession *_session;
}

static NSMutableSet *gActiveDownloads;

+ (void)withPhotosAccess:(void (^)(void))block {
    void (^handle)(PHAuthorizationStatus) = ^(PHAuthorizationStatus st) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (st == PHAuthorizationStatusAuthorized || st == PHAuthorizationStatusLimited) block();
            else FXAlert(FXL(@"Error"), FXL(@"PhotosDenied"));
        });
    };
    PHAuthorizationStatus st = [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelAddOnly];
    if (st == PHAuthorizationStatusNotDetermined) {
        [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:handle];
    } else {
        handle(st);
    }
}

+ (void)saveImage:(UIImage *)image {
    [self withPhotosAccess:^{
        [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
            [PHAssetChangeRequest creationRequestForAssetFromImage:image];
        } completionHandler:^(BOOL ok, NSError *err) {
            if (ok) FXToast(FXL(@"Saved"));
            else FXAlert(FXL(@"Error"), err.localizedDescription);
        }];
    }];
}

+ (void)downloadVideoURL:(NSURL *)url {
    [self withPhotosAccess:^{
        FXDownloader *d = [FXDownloader new];
        if (!gActiveDownloads) gActiveDownloads = [NSMutableSet set];
        [gActiveDownloads addObject:d];
        [d start:url];
    }];
}

- (void)start:(NSURL *)url {
    _hud = [FXProgressHUD show];
    [_hud setText:[NSString stringWithFormat:FXL(@"Downloading"), 0]];
    _session = [NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.defaultSessionConfiguration delegate:self delegateQueue:nil];
    [[_session downloadTaskWithURL:url] resume];
    FXLog(@"download %@", url.absoluteString);
}

- (void)finishWithError:(NSError *)error {
    [_hud dismiss];
    if (error) FXAlert(FXL(@"Error"), error.localizedDescription);
    [_session finishTasksAndInvalidate];
    dispatch_async(dispatch_get_main_queue(), ^{ [gActiveDownloads removeObject:self]; });
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task didWriteData:(int64_t)bytes totalBytesWritten:(int64_t)written totalBytesExpectedToWrite:(int64_t)total {
    if (total > 0) [_hud setText:[NSString stringWithFormat:FXL(@"Downloading"), (int)(written * 100 / total)]];
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task didFinishDownloadingToURL:(NSURL *)location {
    NSURL *dest = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"mp4"]]];
    NSError *err;
    if (![[NSFileManager defaultManager] moveItemAtURL:location toURL:dest error:&err]) {
        [self finishWithError:err];
        return;
    }
    [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
        [PHAssetChangeRequest creationRequestForAssetFromVideoAtFileURL:dest];
    } completionHandler:^(BOOL ok, NSError *saveErr) {
        [[NSFileManager defaultManager] removeItemAtURL:dest error:nil];
        if (ok) FXToast(FXL(@"Saved"));
        [self finishWithError:ok ? nil : saveErr];
    }];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (error) [self finishWithError:error];
}
@end

#pragma mark - Resolver

static NSURL *FXURLValue(id v) {
    if ([v isKindOfClass:[NSURL class]]) return v;
    if ([v isKindOfClass:[NSString class]] && [v hasPrefix:@"http"]) return [NSURL URLWithString:v];
    return nil;
}

static BOOL FXIsOnScreen(UIView *v) {
    if (!v.window || v.hidden || v.alpha < 0.05) return NO;
    CGRect r = [v convertRect:v.bounds toView:nil];
    CGRect screen = v.window.bounds;
    CGPoint c = CGPointMake(CGRectGetMidX(screen), CGRectGetMidY(screen));
    return CGRectIntersectsRect(r, screen) && (CGRectContainsPoint(r, c) || CGRectGetWidth(r) * CGRectGetHeight(r) > 0.3 * screen.size.width * screen.size.height);
}

/// Duyệt view theo chiều rộng, giới hạn số node.
static void FXWalk(UIView *root, BOOL (^visit)(UIView *v)) {
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:root];
    NSUInteger budget = 4000;
    while (queue.count && budget--) {
        UIView *v = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if (!visit(v)) return;
        [queue addObjectsFromArray:v.subviews];
    }
}

static void FXPlaybackURLs(id holder, NSURL * __strong *hd, NSURL * __strong *sd) {
    NSArray *itemPaths = @[@"currentVideoPlaybackItem", @"controller.currentVideoPlaybackItem", @"manager.currentVideoPlaybackItem",
                           @"videoPlaybackItem", @"playbackItem", @"videoController.currentVideoPlaybackItem"];
    for (NSString *path in itemPaths) {
        id item = FXSafeObject(holder, path);
        if (!item) continue;
        for (NSString *k in @[@"HDPlaybackURL", @"hdPlaybackURL", @"playableUrlHd", @"hdURL"]) {
            if (!*hd) *hd = FXURLValue(FXSafeObject(item, k));
        }
        for (NSString *k in @[@"SDPlaybackURL", @"sdPlaybackURL", @"playableUrl", @"sdURL", @"playbackURL"]) {
            if (!*sd) *sd = FXURLValue(FXSafeObject(item, k));
        }
        if (*hd || *sd) return;
    }
}

static AVPlayerLayer *FXFindPlayerLayer(CALayer *layer, NSUInteger depth) {
    if ([layer isKindOfClass:[AVPlayerLayer class]] && ((AVPlayerLayer *)layer).player.currentItem) return (AVPlayerLayer *)layer;
    if (depth > 40) return nil;
    for (CALayer *sub in layer.sublayers) {
        AVPlayerLayer *found = FXFindPlayerLayer(sub, depth + 1);
        if (found) return found;
    }
    return nil;
}

static void FXPresentMenu(NSURL *hd, NSURL *sd, UIImage *image, UIView *sourceView) {
    if (!hd && !sd && !image) {
        FXToast(FXL(@"NoMedia"));
        return;
    }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:FXL(@"Download") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    if (hd) [ac addAction:[UIAlertAction actionWithTitle:(sd ? FXL(@"DownloadHD") : FXL(@"DownloadVideoGeneric")) style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { [FXDownloader downloadVideoURL:hd]; }]];
    if (sd && ![sd isEqual:hd]) [ac addAction:[UIAlertAction actionWithTitle:(hd ? FXL(@"DownloadSD") : FXL(@"DownloadVideoGeneric")) style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { [FXDownloader downloadVideoURL:sd]; }]];
    if (image) [ac addAction:[UIAlertAction actionWithTitle:FXL(@"SaveImage") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { [FXDownloader saveImage:image]; }]];
    [ac addAction:[UIAlertAction actionWithTitle:FXL(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    ac.popoverPresentationController.sourceView = sourceView;
    ac.popoverPresentationController.sourceRect = sourceView.bounds;
    [FXTopViewController() presentViewController:ac animated:YES completion:nil];
}

void FXPresentDownloadMenu(UIView *root, UIView *sourceView) {
    if (!root) return;
    __block NSURL *hd = nil, *sd = nil;

    // 1. Model playback của Facebook: chính view, các view cha, rồi view con đang hiển thị.
    for (UIView *v = sourceView; v && !hd && !sd; v = v.superview) FXPlaybackURLs(v, &hd, &sd);
    if (!hd && !sd) {
        FXWalk(root, ^BOOL(UIView *v) {
            if (FXIsOnScreen(v)) FXPlaybackURLs(v, &hd, &sd);
            return !(hd || sd);
        });
    }

    // 2. AVPlayerLayer.
    if (!hd && !sd) {
        AVPlayerLayer *pl = FXFindPlayerLayer(root.layer, 0);
        AVAsset *asset = pl.player.currentItem.asset;
        if ([asset isKindOfClass:[AVURLAsset class]]) {
            NSURL *u = ((AVURLAsset *)asset).URL;
            if ([u.scheme hasPrefix:@"http"]) sd = u;
        }
    }

    // 3. Ảnh lớn nhất đang hiển thị (chỉ khi không có video).
    __block UIImage *image = nil;
    if (!hd && !sd) {
        __block CGFloat best = 0;
        FXWalk(root, ^BOOL(UIView *v) {
            if (!FXIsOnScreen(v)) return YES;
            UIImage *img = nil;
            if ([v isKindOfClass:[UIImageView class]]) img = ((UIImageView *)v).image;
            else if (v.layer.contents && CFGetTypeID((__bridge CFTypeRef)v.layer.contents) == CGImageGetTypeID()) {
                img = [UIImage imageWithCGImage:(__bridge CGImageRef)v.layer.contents];
            }
            CGFloat area = img.size.width * img.scale * img.size.height * img.scale;
            if (img && area > best && img.size.width >= 200) { best = area; image = img; }
            return YES;
        });
    }
    FXPresentMenu(hd, sd, image, sourceView ?: root);
}

#pragma mark - Long press on feed/Reels videos

@interface FXLongPressTarget : NSObject <UIGestureRecognizerDelegate>
@end
@implementation FXLongPressTarget
- (void)handle:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan || !FXPrefBool(FXKeyDownloadVideo)) return;
    FXPresentDownloadMenu(g.view, g.view);
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}
@end

static const void *kFXLongPressKey = &kFXLongPressKey;

static FXLongPressTarget *gLongPressTarget;
static NSMutableDictionary<NSString *, FXHookRecord *> *gLongPressRecords;

static void FXTryLongPressHooks(void) {
    FXLongPressTarget *target = gLongPressTarget;
    SEL sel = @selector(didMoveToWindow);
    for (NSString *name in FXVideoViewClassNames()) {
        FXHookRecord *rec = gLongPressRecords[name];
        if (!rec) {
            rec = FXRecordHook(FXKeyDownloadVideo, name, @"didMoveToWindow", @"longpress", FXHookStatePending, nil);
            gLongPressRecords[name] = rec;
        }
        if (rec.state == FXHookStateInstalled) continue;
        Class cls = NSClassFromString(name);
        if (!cls) {
            rec.state = FXHookStateMissingClass;
            continue;
        }
        __block IMP orig = NULL;
        orig = FXSwizzle(cls, sel, imp_implementationWithBlock(^(UIView *self) {
            ((void (*)(id, SEL))orig)(self, sel);
            if (!self.window) return;
            FXTrackVideoView(self); // cho nút ⬇︎ nổi của Reels
            if (objc_getAssociatedObject(self, kFXLongPressKey)) return;
            UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:target action:@selector(handle:)];
            lp.minimumPressDuration = 0.6;
            lp.delegate = target;
            [self addGestureRecognizer:lp];
            objc_setAssociatedObject(self, kFXLongPressKey, lp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }));
        rec.state = orig ? FXHookStateInstalled : FXHookStateMissingMethod;
    }
}

void FXInstallVideoLongPress(void) {
    gLongPressTarget = [FXLongPressTarget new];
    gLongPressRecords = [NSMutableDictionary dictionary];
    FXTryLongPressHooks();
    // Class có thể nằm trong framework nạp muộn: thử lại khi dyld nạp thêm image (main queue).
    FXOnImagesAdded(^{ FXTryLongPressHooks(); });
}
