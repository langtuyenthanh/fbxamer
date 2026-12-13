// Tải media: tìm nguồn video/ảnh đang hiển thị trong một cây view.
//   1. Model playback của Facebook (FBVideoPlaybackItem / FNFVideoPlaybackItem: HDPlaybackURL, SDPlaybackURL,
//      DashPlaylist). Bộ phát được tìm bằng cách ghi lại mọi controller gọi -currentVideoPlaybackItem rồi
//      so con trỏ với view đang hiển thị (không phụ thuộc tên view của Reels).
//   2. AVPlayerLayer -> AVURLAsset (http/https)
//   3. Ảnh lớn nhất đang hiển thị (UIImageView hoặc CALayer.contents)
// Video chỉ có DASH (hình và tiếng tách riêng) được tải cả hai rồi ghép lại bằng AVFoundation.

#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXHookEngine.h"
#import "FXPrefs.h"
#import "FXL10n.h"
#import "FXUI.h"
#import <AVFoundation/AVFoundation.h>
#import <Photos/Photos.h>

#pragma mark - Media info

@interface FXMedia : NSObject
@property (nonatomic, strong) NSURL *hd;
@property (nonatomic, strong) NSURL *sd;
@property (nonatomic, strong) NSURL *dashVideo;
@property (nonatomic, strong) NSURL *dashAudio;
@property (nonatomic, strong) NSURL *dashManifestURL; // MPD cần tải về rồi mới biết dashVideo/dashAudio
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, copy) NSString *source;          // để ghi log
- (BOOL)hasVideo;
@end
@implementation FXMedia
- (BOOL)hasVideo { return self.hd || self.sd || self.dashVideo || self.dashManifestURL; }
@end

#pragma mark - Downloader

@interface FXDownloader : NSObject <NSURLSessionDownloadDelegate>
+ (void)downloadVideoURL:(NSURL *)url;
+ (void)downloadVideo:(NSURL *)video audio:(NSURL *)audio;
+ (void)saveImage:(UIImage *)image;
@end

@implementation FXDownloader {
    FXProgressHUD *_hud;
    NSURLSession *_session;
    NSArray<NSURL *> *_urls;
    NSMutableArray<NSURL *> *_files;
    NSUInteger _index;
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
    [self downloadURLs:@[url]];
}

+ (void)downloadVideo:(NSURL *)video audio:(NSURL *)audio {
    [self downloadURLs:audio ? @[video, audio] : @[video]];
}

+ (void)downloadURLs:(NSArray<NSURL *> *)urls {
    [self withPhotosAccess:^{
        FXDownloader *d = [FXDownloader new];
        if (!gActiveDownloads) gActiveDownloads = [NSMutableSet set];
        [gActiveDownloads addObject:d];
        [d start:urls];
    }];
}

- (void)start:(NSArray<NSURL *> *)urls {
    _urls = urls;
    _files = [NSMutableArray array];
    _index = 0;
    _hud = [FXProgressHUD show];
    [_hud setText:[NSString stringWithFormat:FXL(@"Downloading"), 0]];
    _session = [NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.defaultSessionConfiguration delegate:self delegateQueue:nil];
    [self next];
}

- (void)next {
    if (_index >= _urls.count) {
        [self finishFiles];
        return;
    }
    NSURL *url = _urls[_index];
    FXLog(@"download %@", url.absoluteString);
    [[_session downloadTaskWithURL:url] resume];
}

- (void)finishWithError:(NSError *)error {
    [_hud dismiss];
    if (error) FXAlert(FXL(@"Error"), error.localizedDescription);
    [_session finishTasksAndInvalidate];
    for (NSURL *f in _files) [[NSFileManager defaultManager] removeItemAtURL:f error:nil];
    dispatch_async(dispatch_get_main_queue(), ^{ [gActiveDownloads removeObject:self]; });
}

- (void)saveVideoFile:(NSURL *)file {
    [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
        [PHAssetChangeRequest creationRequestForAssetFromVideoAtFileURL:file];
    } completionHandler:^(BOOL ok, NSError *saveErr) {
        [[NSFileManager defaultManager] removeItemAtURL:file error:nil];
        if (ok) FXToast(FXL(@"Saved"));
        [self finishWithError:ok ? nil : saveErr];
    }];
}

- (void)finishFiles {
    if (_files.count == 1) {
        NSURL *f = _files.firstObject;
        [_files removeAllObjects];
        [self saveVideoFile:f];
        return;
    }
    // DASH: ghép hình + tiếng.
    [_hud setText:FXL(@"Merging")];
    AVURLAsset *video = [AVURLAsset URLAssetWithURL:_files[0] options:nil];
    AVURLAsset *audio = [AVURLAsset URLAssetWithURL:_files[1] options:nil];
    AVMutableComposition *comp = [AVMutableComposition composition];
    NSError *err;
    AVAssetTrack *vt = [video tracksWithMediaType:AVMediaTypeVideo].firstObject;
    AVAssetTrack *at = [audio tracksWithMediaType:AVMediaTypeAudio].firstObject;
    if (!vt) {
        [self finishWithError:[NSError errorWithDomain:@"fbxamer" code:1 userInfo:@{NSLocalizedDescriptionKey: FXL(@"NoMedia")}]];
        return;
    }
    CMTimeRange range = CMTimeRangeMake(kCMTimeZero, video.duration);
    AVMutableCompositionTrack *cvt = [comp addMutableTrackWithMediaType:AVMediaTypeVideo preferredTrackID:kCMPersistentTrackID_Invalid];
    [cvt insertTimeRange:range ofTrack:vt atTime:kCMTimeZero error:&err];
    cvt.preferredTransform = vt.preferredTransform;
    if (at) {
        AVMutableCompositionTrack *cat = [comp addMutableTrackWithMediaType:AVMediaTypeAudio preferredTrackID:kCMPersistentTrackID_Invalid];
        CMTimeRange ar = CMTimeRangeMake(kCMTimeZero, CMTimeMinimum(video.duration, audio.duration));
        [cat insertTimeRange:ar ofTrack:at atTime:kCMTimeZero error:nil];
    }
    NSURL *out = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"mp4"]]];
    AVAssetExportSession *ex = [[AVAssetExportSession alloc] initWithAsset:comp presetName:AVAssetExportPresetPassthrough];
    ex.outputURL = out;
    ex.outputFileType = AVFileTypeMPEG4;
    [ex exportAsynchronouslyWithCompletionHandler:^{
        for (NSURL *f in self->_files) [[NSFileManager defaultManager] removeItemAtURL:f error:nil];
        [self->_files removeAllObjects];
        if (ex.status == AVAssetExportSessionStatusCompleted) [self saveVideoFile:out];
        else [self finishWithError:ex.error ?: [NSError errorWithDomain:@"fbxamer" code:2 userInfo:nil]];
    }];
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task didWriteData:(int64_t)bytes totalBytesWritten:(int64_t)written totalBytesExpectedToWrite:(int64_t)total {
    if (total <= 0) return;
    double part = (double)written / total;
    int pct = (int)((_index + part) * 100 / MAX(_urls.count, 1));
    [_hud setText:[NSString stringWithFormat:FXL(@"Downloading"), pct]];
}

- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task didFinishDownloadingToURL:(NSURL *)location {
    NSURL *dest = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"mp4"]]];
    NSError *err;
    if (![[NSFileManager defaultManager] moveItemAtURL:location toURL:dest error:&err]) {
        [self finishWithError:err];
        return;
    }
    [_files addObject:dest];
    _index++;
    [self next];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (error) [self finishWithError:error];
}
@end

#pragma mark - DASH manifest

static NSString *FXXMLUnescape(NSString *s) {
    s = [s stringByReplacingOccurrencesOfString:@"&amp;" withString:@"&"];
    s = [s stringByReplacingOccurrencesOfString:@"&quot;" withString:@"\""];
    s = [s stringByReplacingOccurrencesOfString:@"&apos;" withString:@"'"];
    s = [s stringByReplacingOccurrencesOfString:@"&lt;" withString:@"<"];
    return [s stringByReplacingOccurrencesOfString:@"&gt;" withString:@">"];
}

/// Chọn luồng hình bitrate cao nhất và luồng tiếng bitrate cao nhất trong MPD.
static void FXParseMPD(NSString *mpd, NSURL **video, NSURL **audio) {
    if (!mpd.length) return;
    NSRegularExpression *setRe = [NSRegularExpression regularExpressionWithPattern:@"<AdaptationSet\\b([^>]*)>(.*?)</AdaptationSet>" options:NSRegularExpressionDotMatchesLineSeparators error:nil];
    NSRegularExpression *repRe = [NSRegularExpression regularExpressionWithPattern:@"<Representation\\b([^>]*)>(.*?)</Representation>" options:NSRegularExpressionDotMatchesLineSeparators error:nil];
    NSRegularExpression *bwRe = [NSRegularExpression regularExpressionWithPattern:@"bandwidth=\"(\\d+)\"" options:0 error:nil];
    NSRegularExpression *baseRe = [NSRegularExpression regularExpressionWithPattern:@"<BaseURL>([^<]+)</BaseURL>" options:0 error:nil];
    long long bestV = -1, bestA = -1;
    for (NSTextCheckingResult *set in [setRe matchesInString:mpd options:0 range:NSMakeRange(0, mpd.length)]) {
        NSString *setAttrs = [mpd substringWithRange:[set rangeAtIndex:1]];
        NSString *body = [mpd substringWithRange:[set rangeAtIndex:2]];
        for (NSTextCheckingResult *rep in [repRe matchesInString:body options:0 range:NSMakeRange(0, body.length)]) {
            NSString *attrs = [[body substringWithRange:[rep rangeAtIndex:1]] stringByAppendingString:setAttrs];
            NSString *inner = [body substringWithRange:[rep rangeAtIndex:2]];
            NSTextCheckingResult *b = [baseRe firstMatchInString:inner options:0 range:NSMakeRange(0, inner.length)];
            if (!b) continue;
            NSURL *url = [NSURL URLWithString:FXXMLUnescape([[inner substringWithRange:[b rangeAtIndex:1]] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet])];
            if (!url) continue;
            NSTextCheckingResult *bw = [bwRe firstMatchInString:attrs options:0 range:NSMakeRange(0, attrs.length)];
            long long bandwidth = bw ? [[attrs substringWithRange:[bw rangeAtIndex:1]] longLongValue] : 0;
            BOOL isAudio = [attrs rangeOfString:@"audio" options:NSCaseInsensitiveSearch].location != NSNotFound;
            BOOL isVideo = [attrs rangeOfString:@"video" options:NSCaseInsensitiveSearch].location != NSNotFound;
            if (isAudio && !isVideo) {
                if (bandwidth > bestA) { bestA = bandwidth; *audio = url; }
            } else if (isVideo) {
                if (bandwidth > bestV) { bestV = bandwidth; *video = url; }
            }
        }
    }
}

#pragma mark - Playback item

static NSURL *FXURLValue(id v) {
    if ([v isKindOfClass:[NSURL class]]) return [((NSURL *)v).scheme hasPrefix:@"http"] ? v : nil;
    if ([v isKindOfClass:[NSString class]] && [v hasPrefix:@"http"]) return [NSURL URLWithString:v];
    return nil;
}

static BOOL FXFillFromItem(id item, FXMedia *m) {
    if (!item) return NO;
    for (NSString *k in @[@"HDPlaybackURL", @"hdPlaybackURL", @"playableUrlHd", @"hdURL"]) {
        if (!m.hd) m.hd = FXURLValue(FXSafeObject(item, k));
    }
    for (NSString *k in @[@"SDPlaybackURL", @"sdPlaybackURL", @"playableUrl", @"sdURL", @"playbackURL"]) {
        if (!m.sd) m.sd = FXURLValue(FXSafeObject(item, k));
    }
    if (!m.hd && !m.sd) {
        for (NSString *k in @[@"DashPlaylist", @"dashPlaylist", @"dashManifest", @"DASHManifest"]) {
            id v = FXSafeObject(item, k);
            if ([v isKindOfClass:[NSString class]]) {
                NSURL *vu = nil, *au = nil;
                FXParseMPD(v, &vu, &au);
                if (vu) { m.dashVideo = vu; m.dashAudio = au; break; }
            }
        }
        if (!m.dashVideo) {
            for (NSString *k in @[@"DashPlaybackURL", @"dashPlaybackURL"]) {
                if (!m.dashManifestURL) m.dashManifestURL = FXURLValue(FXSafeObject(item, k));
            }
        }
    }
    return m.hasVideo;
}

#pragma mark - Registry of Facebook playback controllers

static NSMapTable *gControllerTimes;   // weak controller -> NSNumber (thời điểm gọi gần nhất)
static NSMutableArray<NSString *> *gRegistryHooked;

static NSArray<NSString *> *FXPlaybackControllerClasses(void) {
    return @[ @"FBVideoPlaybackController", @"FNFVideoPlaybackController", @"FBSnacksVideoManager",
              @"FBVideoHomeNonVideoVideoPlaybackController" ];
}

static void FXTryRegistryHooks(void) {
    if (!gRegistryHooked) gRegistryHooked = [NSMutableArray array];
    SEL sel = NSSelectorFromString(@"currentVideoPlaybackItem");
    for (NSString *name in FXPlaybackControllerClasses()) {
        if ([gRegistryHooked containsObject:name]) continue;
        Class cls = NSClassFromString(name);
        if (!cls || !class_getInstanceMethod(cls, sel)) continue;
        __block IMP orig = NULL;
        orig = FXSwizzle(cls, sel, imp_implementationWithBlock(^id(id self) {
            id item = ((id (*)(id, SEL))orig)(self, sel);
            if (item) {
                @synchronized (gRegistryHooked) {
                    if (!gControllerTimes) gControllerTimes = [NSMapTable weakToStrongObjectsMapTable];
                    [gControllerTimes setObject:@(CACurrentMediaTime()) forKey:self];
                }
            }
            return item;
        }));
        if (orig) {
            [gRegistryHooked addObject:name];
            FXRecordHook(FXKeyDownloadVideo, name, @"currentVideoPlaybackItem", @"registry", FXHookStateInstalled, nil);
        }
    }
}

static NSArray *FXRegisteredControllers(void) {
    @synchronized (gRegistryHooked) {
        NSMutableArray *a = [NSMutableArray array];
        for (id c in gControllerTimes) [a addObject:c];
        return a;
    }
}

static double FXControllerTime(id c) {
    @synchronized (gRegistryHooked) { return [[gControllerTimes objectForKey:c] doubleValue]; }
}

/// Gọi block với mọi ivar kiểu object của obj (chỉ đọc con trỏ, không gửi message tới giá trị).
static void FXEachObjectIvar(id obj, void (^block)(void *ptr)) {
    for (Class c = object_getClass(obj); c && c != [NSObject class]; c = class_getSuperclass(c)) {
        unsigned int n = 0;
        Ivar *ivars = class_copyIvarList(c, &n);
        for (unsigned int i = 0; i < n; i++) {
            const char *t = ivar_getTypeEncoding(ivars[i]);
            if (!t || t[0] != '@' || t[1] == '?') continue;
            void *p = *(void **)((uint8_t *)(__bridge void *)obj + ivar_getOffset(ivars[i]));
            if (p) block(p);
        }
        free(ivars);
    }
}

static void FXWalk(UIView *root, BOOL (^visit)(UIView *v));

static BOOL FXIsOnScreen(UIView *v) {
    if (!v.window || v.hidden || v.alpha < 0.05) return NO;
    CGRect r = [v convertRect:v.bounds toView:nil];
    CGRect screen = v.window.bounds;
    CGPoint c = CGPointMake(CGRectGetMidX(screen), CGRectGetMidY(screen));
    return CGRectIntersectsRect(r, screen) && (CGRectContainsPoint(r, c) || CGRectGetWidth(r) * CGRectGetHeight(r) > 0.3 * screen.size.width * screen.size.height);
}

/// Tìm controller phát video gắn với view: so con trỏ hai chiều giữa ivar của controller và view/VC/AVPlayer.
static id FXControllerForView(UIView *view, NSString **how) {
    NSArray *controllers = FXRegisteredControllers();
    if (!controllers.count) return nil;
    // Tập con trỏ thô (không retain, không gửi message): chỉ dùng để so sánh địa chỉ.
    CFMutableSetRef controllerSet = CFSetCreateMutable(NULL, 0, NULL);
    for (id c in controllers) CFSetAddValue(controllerSet, (__bridge const void *)c);

    // Tập đối tượng liên quan tới view: tổ tiên, view con đang hiển thị, VC sở hữu, AVPlayer/AVPlayerItem.
    NSMutableArray *related = [NSMutableArray array];
    NSUInteger depth = 0;
    for (UIView *v = view; v && depth < 15; v = v.superview, depth++) {
        [related addObject:v];
        if ([v.nextResponder isKindOfClass:[UIViewController class]]) [related addObject:v.nextResponder];
    }
    __block NSUInteger budget = 600;
    FXWalk(view, ^BOOL(UIView *v) {
        if (v != view && FXIsOnScreen(v)) [related addObject:v];
        for (CALayer *l in @[v.layer]) {
            if ([l isKindOfClass:[AVPlayerLayer class]] && ((AVPlayerLayer *)l).player) {
                [related addObject:((AVPlayerLayer *)l).player];
                if (((AVPlayerLayer *)l).player.currentItem) [related addObject:((AVPlayerLayer *)l).player.currentItem];
            }
            for (CALayer *sub in l.sublayers) {
                if ([sub isKindOfClass:[AVPlayerLayer class]] && ((AVPlayerLayer *)sub).player) {
                    [related addObject:((AVPlayerLayer *)sub).player];
                }
            }
        }
        return --budget > 0;
    });
    CFMutableSetRef relatedSet = CFSetCreateMutable(NULL, 0, NULL);
    for (id o in related) CFSetAddValue(relatedSet, (__bridge const void *)o);
    id result = nil;

    // a. view/VC giữ con trỏ tới controller
    for (id o in related) {
        __block const void *hit = NULL;
        FXEachObjectIvar(o, ^(void *p) { if (!hit && CFSetContainsValue(controllerSet, p)) hit = p; });
        if (hit) {
            for (id c in controllers) if ((__bridge const void *)c == hit) result = c;
            if (result) {
                if (how) *how = [NSString stringWithFormat:@"ivar of %@", NSStringFromClass([o class])];
                break;
            }
        }
    }
    // b. controller giữ con trỏ tới view/VC/player (chọn controller dùng gần nhất)
    if (!result) {
        double bestTime = 0;
        for (id c in controllers) {
            __block BOOL hit = NO;
            FXEachObjectIvar(c, ^(void *p) { if (!hit && CFSetContainsValue(relatedSet, p)) hit = YES; });
            if (hit && FXControllerTime(c) > bestTime) { result = c; bestTime = FXControllerTime(c); }
        }
        if (result && how) *how = @"controller ivar";
    }
    CFRelease(controllerSet);
    CFRelease(relatedSet);
    return result;
}

static id FXMostRecentController(double maxAge) {
    id best = nil;
    double bestTime = 0, now = CACurrentMediaTime();
    for (id c in FXRegisteredControllers()) {
        double t = FXControllerTime(c);
        if (t > bestTime && now - t <= maxAge) { best = c; bestTime = t; }
    }
    return best;
}

#pragma mark - Resolver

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

static BOOL FXPlaybackFromHolder(id holder, FXMedia *m) {
    NSArray *itemPaths = @[@"currentVideoPlaybackItem", @"controller.currentVideoPlaybackItem", @"manager.currentVideoPlaybackItem",
                           @"videoPlaybackItem", @"playbackItem", @"videoController.currentVideoPlaybackItem",
                           @"playbackController.currentVideoPlaybackItem", @"videoPlaybackController.currentVideoPlaybackItem"];
    for (NSString *path in itemPaths) {
        if (FXFillFromItem(FXSafeObject(holder, path), m)) return YES;
    }
    return NO;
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

static FXMedia *FXResolveMedia(UIView *root, UIView *sourceView, BOOL allowRecentFallback) {
    FXMedia *m = [FXMedia new];
    if (!root) return m;

    // 1a. Model playback qua chính view, các view cha, rồi view con đang hiển thị.
    for (UIView *v = sourceView ?: root; v && !m.hasVideo; v = v.superview) {
        if (FXPlaybackFromHolder(v, m)) m.source = [@"holder " stringByAppendingString:NSStringFromClass([v class])];
    }
    if (!m.hasVideo) {
        FXWalk(root, ^BOOL(UIView *v) {
            if (FXIsOnScreen(v) && FXPlaybackFromHolder(v, m)) m.source = [@"subview " stringByAppendingString:NSStringFromClass([v class])];
            return !m.hasVideo;
        });
    }
    // 1b. Controller phát video đã ghi nhận, khớp con trỏ với view.
    if (!m.hasVideo) {
        NSString *how = nil;
        id c = FXControllerForView(root, &how);
        if (c && FXFillFromItem(FXSafeObject(c, @"currentVideoPlaybackItem"), m)) {
            m.source = [NSString stringWithFormat:@"%@ (%@)", NSStringFromClass([c class]), how];
        }
    }
    // 2. AVPlayerLayer.
    if (!m.hasVideo) {
        AVPlayerLayer *pl = FXFindPlayerLayer(root.layer, 0);
        AVAsset *asset = pl.player.currentItem.asset;
        if ([asset isKindOfClass:[AVURLAsset class]]) {
            NSURL *u = ((AVURLAsset *)asset).URL;
            if ([u.scheme hasPrefix:@"http"]) { m.sd = u; m.source = @"AVURLAsset"; }
            else if (u) FXLog(@"download: AVURLAsset not http: %@", u.scheme);
        }
    }
    // 1c. Bộ phát vừa hoạt động gần nhất (Reels: chỉ video đang phát gọi liên tục).
    if (!m.hasVideo && allowRecentFallback) {
        id c = FXMostRecentController(2.0);
        if (c && FXFillFromItem(FXSafeObject(c, @"currentVideoPlaybackItem"), m)) {
            m.source = [NSString stringWithFormat:@"%@ (most recent)", NSStringFromClass([c class])];
        }
    }
    // 3. Ảnh lớn nhất đang hiển thị (chỉ khi không có video).
    if (!m.hasVideo) {
        __block UIImage *image = nil;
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
        m.image = image;
        if (image) m.source = @"image";
    }
    FXLog(@"download resolve: source=%@ hd=%d sd=%d dash=%d mpdURL=%d image=%d controllers=%lu root=%@",
          m.source, m.hd != nil, m.sd != nil, m.dashVideo != nil, m.dashManifestURL != nil, m.image != nil,
          (unsigned long)FXRegisteredControllers().count, NSStringFromClass([root class]));
    return m;
}

static void FXDownloadDashManifest(NSURL *mpdURL) {
    [[[NSURLSession sharedSession] dataTaskWithURL:mpdURL completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSString *mpd = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
        NSURL *v = nil, *a = nil;
        FXParseMPD(mpd, &v, &a);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (v) [FXDownloader downloadVideo:v audio:a];
            else FXAlert(FXL(@"Error"), err.localizedDescription ?: FXL(@"NoMedia"));
        });
    }] resume];
}

#pragma mark - Public

void FXDownloadBestMedia(UIView *root, UIView *sourceView) {
    FXMedia *m = FXResolveMedia(root, sourceView, YES);
    if (m.hd) [FXDownloader downloadVideoURL:m.hd];
    else if (m.sd) [FXDownloader downloadVideoURL:m.sd];
    else if (m.dashVideo) [FXDownloader downloadVideo:m.dashVideo audio:m.dashAudio];
    else if (m.dashManifestURL) FXDownloadDashManifest(m.dashManifestURL);
    else if (m.image) [FXDownloader saveImage:m.image];
    else FXToast(FXL(@"NoMedia"));
}

void FXPresentDownloadMenu(UIView *root, UIView *sourceView) {
    FXMedia *m = FXResolveMedia(root, sourceView, NO);
    if (!m.hasVideo && !m.image) {
        FXToast(FXL(@"NoMedia"));
        return;
    }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:FXL(@"Download") message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    NSURL *hd = m.hd, *sd = m.sd;
    if (hd) [ac addAction:[UIAlertAction actionWithTitle:(sd ? FXL(@"DownloadHD") : FXL(@"DownloadVideoGeneric")) style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { [FXDownloader downloadVideoURL:hd]; }]];
    if (sd && ![sd isEqual:hd]) [ac addAction:[UIAlertAction actionWithTitle:(hd ? FXL(@"DownloadSD") : FXL(@"DownloadVideoGeneric")) style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { [FXDownloader downloadVideoURL:sd]; }]];
    if (!hd && !sd && (m.dashVideo || m.dashManifestURL)) {
        [ac addAction:[UIAlertAction actionWithTitle:FXL(@"DownloadVideoGeneric") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            if (m.dashVideo) [FXDownloader downloadVideo:m.dashVideo audio:m.dashAudio];
            else FXDownloadDashManifest(m.dashManifestURL);
        }]];
    }
    UIImage *image = m.image;
    if (image) [ac addAction:[UIAlertAction actionWithTitle:FXL(@"SaveImage") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { [FXDownloader saveImage:image]; }]];
    [ac addAction:[UIAlertAction actionWithTitle:FXL(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    UIView *anchor = sourceView ?: root;
    ac.popoverPresentationController.sourceView = anchor;
    ac.popoverPresentationController.sourceRect = anchor.bounds;
    [FXTopViewController() presentViewController:ac animated:YES completion:nil];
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
    FXTryRegistryHooks();
    // Class có thể nằm trong framework nạp muộn: thử lại khi dyld nạp thêm image (main queue).
    FXOnImagesAdded(^{
        FXTryLongPressHooks();
        FXTryRegistryHooks();
    });
}
