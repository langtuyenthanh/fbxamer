// Sửa lỗi "mỗi lần tắt app phải đăng nhập lại" khi sideload.
//
// Facebook lưu phiên đăng nhập trong keychain với access group dùng chung của Meta
// (<TeamID của Meta>.com.facebook.…) và trong app group container (group.com.facebook.…).
// Bản sideload được ký bằng Team ID khác nên không có quyền vào các group đó:
//   - SecItemAdd/SecItemCopyMatching trả errSecMissingEntitlement (-34018) → phiên không được lưu
//   - containerURLForSecurityApplicationGroupIdentifier: trả nil → dữ liệu dùng chung bị mất
// Cách sửa (như các tweak sideload khác):
//   1. Đổi kSecAttrAccessGroup trong mọi truy vấn keychain sang access group thật của bản đã ký.
//   2. Thay app group container không có quyền bằng một thư mục trong sandbox của app.

#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXPrefs.h"
#import "FXHookEngine.h"
#import "fishhook.h"
#import <Security/Security.h>

static OSStatus (*oSecItemAdd)(CFDictionaryRef, CFTypeRef *);
static OSStatus (*oSecItemCopyMatching)(CFDictionaryRef, CFTypeRef *);
static OSStatus (*oSecItemUpdate)(CFDictionaryRef, CFDictionaryRef);
static OSStatus (*oSecItemDelete)(CFDictionaryRef);

static NSString *gAccessGroup;

/// Access group mặc định của bản đã ký (<TeamID>.<bundle id>): tạo một item thử rồi đọc lại.
static NSString *FXRealAccessGroup(void) {
    // Thử lại ở lần gọi sau nếu chưa lấy được (ví dụ app được mở nền khi máy đang khoá).
    @synchronized ([NSFileManager class]) {
        if (gAccessGroup) return gAccessGroup;
        NSDictionary *query = @{
            (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
            (__bridge id)kSecAttrService: @"fbxamer",
            (__bridge id)kSecAttrAccount: @"fbxamer.accessgroup.probe",
            (__bridge id)kSecReturnAttributes: @YES,
        };
        CFTypeRef result = NULL;
        OSStatus st = oSecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
        if (st == errSecItemNotFound) st = oSecItemAdd((__bridge CFDictionaryRef)query, &result);
        if (st == errSecSuccess && result) {
            NSDictionary *attrs = (__bridge_transfer NSDictionary *)result;
            gAccessGroup = [attrs[(__bridge id)kSecAttrAccessGroup] copy];
        } else if (result) {
            CFRelease(result);
        }
        FXLog(@"keychain access group: %@ (status %d)", gAccessGroup, (int)st);
        return gAccessGroup;
    }
}

/// Trả về bản sao truy vấn đã đổi access group, hoặc NULL nếu không cần đổi.
static CFDictionaryRef FXPatchQuery(CFDictionaryRef query) {
    if (!query || !CFDictionaryContainsKey(query, kSecAttrAccessGroup)) return NULL;
    NSString *group = (__bridge NSString *)CFDictionaryGetValue(query, kSecAttrAccessGroup);
    if (![group isKindOfClass:[NSString class]] || [group hasPrefix:@"com.apple."]) return NULL;
    NSString *real = FXRealAccessGroup();
    if ([group isEqualToString:real]) return NULL;
    NSMutableDictionary *d = [(__bridge NSDictionary *)query mutableCopy];
    if (real) d[(__bridge id)kSecAttrAccessGroup] = real;
    else [d removeObjectForKey:(__bridge id)kSecAttrAccessGroup];
    return (CFDictionaryRef)CFBridgingRetain(d);
}

static OSStatus FXSecItemAdd(CFDictionaryRef attrs, CFTypeRef *result) {
    CFDictionaryRef p = FXPatchQuery(attrs);
    OSStatus st = oSecItemAdd(p ?: attrs, result);
    if (p) CFRelease(p);
    return st;
}

static OSStatus FXSecItemCopyMatching(CFDictionaryRef query, CFTypeRef *result) {
    CFDictionaryRef p = FXPatchQuery(query);
    OSStatus st = oSecItemCopyMatching(p ?: query, result);
    if (p) CFRelease(p);
    return st;
}

static OSStatus FXSecItemUpdate(CFDictionaryRef query, CFDictionaryRef attrs) {
    CFDictionaryRef p = FXPatchQuery(query), pa = FXPatchQuery(attrs);
    OSStatus st = oSecItemUpdate(p ?: query, pa ?: attrs);
    if (p) CFRelease(p);
    if (pa) CFRelease(pa);
    return st;
}

static OSStatus FXSecItemDelete(CFDictionaryRef query) {
    CFDictionaryRef p = FXPatchQuery(query);
    OSStatus st = oSecItemDelete(p ?: query);
    if (p) CFRelease(p);
    return st;
}

#pragma mark - App group container

static IMP oContainerURL;

static NSURL *FXFallbackGroupURL(NSString *groupID) {
    NSString *lib = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject;
    NSString *safe = [groupID stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    NSString *dir = [[lib stringByAppendingPathComponent:@"fbxamer-AppGroups"] stringByAppendingPathComponent:safe];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [NSURL fileURLWithPath:dir isDirectory:YES];
}

void FXInstallSideloadFix(void) {
    if (!FXPrefBool(FXKeySideloadFix)) {
        FXRecordHook(FXKeySideloadFix, @"Security", @"SecItem*", @"sideload", FXHookStatePending, @"off");
        return;
    }
    // Gán sẵn IMP gốc để FXRealAccessGroup dùng được cả khi rebind thất bại.
    oSecItemAdd = SecItemAdd;
    oSecItemCopyMatching = SecItemCopyMatching;
    oSecItemUpdate = SecItemUpdate;
    oSecItemDelete = SecItemDelete;
    struct rebinding rb[] = {
        { "SecItemAdd", (void *)FXSecItemAdd, (void **)&oSecItemAdd },
        { "SecItemCopyMatching", (void *)FXSecItemCopyMatching, (void **)&oSecItemCopyMatching },
        { "SecItemUpdate", (void *)FXSecItemUpdate, (void **)&oSecItemUpdate },
        { "SecItemDelete", (void *)FXSecItemDelete, (void **)&oSecItemDelete },
    };
    int rc = rebind_symbols(rb, sizeof(rb) / sizeof(rb[0]));
    FXRealAccessGroup();
    FXRecordHook(FXKeySideloadFix, @"Security", @"SecItemAdd/CopyMatching/Update/Delete", @"sideload",
                 rc == 0 ? FXHookStateInstalled : FXHookStateUnsupported, gAccessGroup);

    SEL sel = @selector(containerURLForSecurityApplicationGroupIdentifier:);
    oContainerURL = FXSwizzle([NSFileManager class], sel, imp_implementationWithBlock(^NSURL *(NSFileManager *self, NSString *groupID) {
        NSURL *url = ((NSURL *(*)(id, SEL, NSString *))oContainerURL)(self, sel, groupID);
        if (url || !groupID.length) return url;
        return FXFallbackGroupURL(groupID);
    }));
    FXRecordHook(FXKeySideloadFix, @"NSFileManager", NSStringFromSelector(sel), @"sideload",
                 oContainerURL ? FXHookStateInstalled : FXHookStateMissingMethod, nil);
}
