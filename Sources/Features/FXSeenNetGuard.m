// Lớp 2 (dự phòng) cho ẩn danh story: chặn các request GraphQL đánh dấu story đã xem đi qua NSURLSession.
// Facebook có thể gửi phần lớn GraphQL qua stack mạng C++ riêng; khi đó lớp 1 (FXHookTables) là chính.
// Logger ghi lại friendly-name của mọi request GraphQL để tìm đúng tên mutation "seen" của bản FB hiện tại.

#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXPrefs.h"
#import "FXHookEngine.h"

static NSString *FXFriendlyName(NSURLRequest *req, NSData *body) {
    NSString *name = [req valueForHTTPHeaderField:@"X-FB-Friendly-Name"];
    if (name.length) return name;
    NSData *data = body ?: req.HTTPBody;
    if (data.length == 0 || data.length > 512 * 1024) return nil;
    NSString *s = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!s) return nil;
    NSRange r = [s rangeOfString:@"fb_api_req_friendly_name="];
    if (r.location == NSNotFound) return nil;
    NSString *rest = [s substringFromIndex:NSMaxRange(r)];
    NSRange amp = [rest rangeOfString:@"&"];
    if (amp.location != NSNotFound) rest = [rest substringToIndex:amp.location];
    return rest.stringByRemovingPercentEncoding ?: rest;
}

BOOL FXFriendlyNameIsSeenMutation(NSString *name) {
    if (!name.length) return NO;
    for (NSString *raw in [FXPrefString(FXKeySeenPatterns) componentsSeparatedByString:@","]) {
        NSString *p = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (p.length && [name rangeOfString:p options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    }
    // Quy tắc chung: có "seen" và liên quan story/bucket (không đụng tới seen của thông báo/tin nhắn).
    BOOL seen = [name rangeOfString:@"seen" options:NSCaseInsensitiveSearch].location != NSNotFound;
    BOOL story = [name rangeOfString:@"stor" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                 [name rangeOfString:@"bucket" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                 [name rangeOfString:@"snack" options:NSCaseInsensitiveSearch].location != NSNotFound;
    return seen && story;
}

/// Trả về request thay thế (data: URL trả {"data":{}}) nếu cần chặn, ngược lại nil.
static NSURLRequest *FXGuard(NSURLRequest *req, NSData *body) {
    if (!req.URL) return nil;
    BOOL logging = FXPrefBool(FXKeyNetLogger);
    BOOL guarding = FXPrefBool(FXKeyNetGuard) && FXSeenShouldBlock();
    if (!logging && !guarding) return nil;
    NSString *host = req.URL.host.lowercaseString;
    if (![host hasSuffix:@"facebook.com"]) return nil;
    NSString *name = FXFriendlyName(req, body);
    BOOL block = guarding && FXFriendlyNameIsSeenMutation(name);
    if (logging) FXLog(@"[net] %@ %@ %@", block ? @"BLOCK" : @"pass", name ?: @"(no-name)", req.URL.path);
    if (!block) return nil;
    NSMutableURLRequest *fake = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"data:application/json;charset=utf-8,%7B%22data%22%3A%7B%7D%7D"]];
    fake.HTTPMethod = @"GET";
    return fake;
}

typedef void (^FXDataCompletion)(NSData *, NSURLResponse *, NSError *);

static IMP oDataTask, oDataTaskCH, oUpload, oUploadCH, oStreamed;

static NSURLSessionDataTask *FXFakeTask(NSURLSession *session, NSURLRequest *fake, FXDataCompletion ch) {
    if (ch && oDataTaskCH) {
        return ((NSURLSessionDataTask *(*)(id, SEL, NSURLRequest *, FXDataCompletion))oDataTaskCH)(session, @selector(dataTaskWithRequest:completionHandler:), fake, ch);
    }
    if (oDataTask) {
        return ((NSURLSessionDataTask *(*)(id, SEL, NSURLRequest *))oDataTask)(session, @selector(dataTaskWithRequest:), fake);
    }
    return nil;
}

void FXInstallNetGuard(void) {
    NSURLSession *probe = [NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.ephemeralSessionConfiguration];
    Class cls = [probe class];
    [probe invalidateAndCancel];
    NSString *clsName = NSStringFromClass(cls);

    oDataTask = FXSwizzle(cls, @selector(dataTaskWithRequest:), imp_implementationWithBlock(^NSURLSessionDataTask *(NSURLSession *self, NSURLRequest *req) {
        NSURLRequest *fake = FXGuard(req, nil);
        return ((NSURLSessionDataTask *(*)(id, SEL, NSURLRequest *))oDataTask)(self, @selector(dataTaskWithRequest:), fake ?: req);
    }));
    oDataTaskCH = FXSwizzle(cls, @selector(dataTaskWithRequest:completionHandler:), imp_implementationWithBlock(^NSURLSessionDataTask *(NSURLSession *self, NSURLRequest *req, FXDataCompletion ch) {
        NSURLRequest *fake = FXGuard(req, nil);
        return ((NSURLSessionDataTask *(*)(id, SEL, NSURLRequest *, FXDataCompletion))oDataTaskCH)(self, @selector(dataTaskWithRequest:completionHandler:), fake ?: req, ch);
    }));
    oUpload = FXSwizzle(cls, @selector(uploadTaskWithRequest:fromData:), imp_implementationWithBlock(^NSURLSessionUploadTask *(NSURLSession *self, NSURLRequest *req, NSData *data) {
        NSURLRequest *fake = FXGuard(req, data);
        if (fake) {
            NSURLSessionDataTask *t = FXFakeTask(self, fake, nil);
            if (t) return (NSURLSessionUploadTask *)t;
        }
        return ((NSURLSessionUploadTask *(*)(id, SEL, NSURLRequest *, NSData *))oUpload)(self, @selector(uploadTaskWithRequest:fromData:), req, data);
    }));
    oUploadCH = FXSwizzle(cls, @selector(uploadTaskWithRequest:fromData:completionHandler:), imp_implementationWithBlock(^NSURLSessionUploadTask *(NSURLSession *self, NSURLRequest *req, NSData *data, FXDataCompletion ch) {
        NSURLRequest *fake = FXGuard(req, data);
        if (fake) {
            NSURLSessionDataTask *t = FXFakeTask(self, fake, ch);
            if (t) return (NSURLSessionUploadTask *)t;
        }
        return ((NSURLSessionUploadTask *(*)(id, SEL, NSURLRequest *, NSData *, FXDataCompletion))oUploadCH)(self, @selector(uploadTaskWithRequest:fromData:completionHandler:), req, data, ch);
    }));
    oStreamed = FXSwizzle(cls, @selector(uploadTaskWithStreamedRequest:), imp_implementationWithBlock(^NSURLSessionUploadTask *(NSURLSession *self, NSURLRequest *req) {
        NSURLRequest *fake = FXGuard(req, nil);
        if (fake) {
            NSURLSessionDataTask *t = FXFakeTask(self, fake, nil);
            if (t) return (NSURLSessionUploadTask *)t;
        }
        return ((NSURLSessionUploadTask *(*)(id, SEL, NSURLRequest *))oStreamed)(self, @selector(uploadTaskWithStreamedRequest:), req);
    }));

    struct { const char *sel; IMP imp; } rows[] = {
        { "dataTaskWithRequest:", oDataTask },
        { "dataTaskWithRequest:completionHandler:", oDataTaskCH },
        { "uploadTaskWithRequest:fromData:", oUpload },
        { "uploadTaskWithRequest:fromData:completionHandler:", oUploadCH },
        { "uploadTaskWithStreamedRequest:", oStreamed },
    };
    for (size_t i = 0; i < sizeof(rows) / sizeof(rows[0]); i++) {
        FXRecordHook(FXKeyNetGuard, clsName, @(rows[i].sel), @"net", rows[i].imp ? FXHookStateInstalled : FXHookStateMissingMethod, nil);
    }
}
