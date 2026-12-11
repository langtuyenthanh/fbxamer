#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

typedef NS_ENUM(NSInteger, FXHookState) {
    FXHookStatePending = 0,     // class chưa nạp, sẽ thử lại
    FXHookStateInstalled,
    FXHookStateMissingClass,
    FXHookStateMissingMethod,
    FXHookStateUnsupported,     // chữ ký method không hỗ trợ (float/struct…)
};

@interface FXHookRecord : NSObject
@property (nonatomic, copy) NSString *feature;
@property (nonatomic, copy) NSString *className;
@property (nonatomic, copy) NSString *selectorName;
@property (nonatomic, copy) NSString *kind;
@property (nonatomic) FXHookState state;
@property (nonatomic, copy) NSString *note;
@end

/// Bản sao danh sách hook đã đăng ký (để hiển thị trong Debug).
FOUNDATION_EXPORT NSArray<FXHookRecord *> *FXHookRecords(void);
FOUNDATION_EXPORT FXHookRecord *FXRecordHook(NSString *feature, NSString *cls, NSString *sel, NSString *kind, FXHookState state, NSString *note);

/// Thay IMP của `sel` trên `cls` (kể cả khi method được kế thừa). Trả về IMP gốc hoặc NULL nếu không có method.
FOUNDATION_EXPORT IMP FXSwizzle(Class cls, SEL sel, IMP newImp);

/// Gọi chuỗi getter "a.b.c" an toàn: chỉ gọi selector không tham số trả về object.
FOUNDATION_EXPORT id FXSafeObject(id obj, NSString *keyPath);
/// Gọi getter BOOL/integer an toàn. Trả về NO nếu không gọi được.
FOUNDATION_EXPORT BOOL FXSafeBool(id obj, NSString *selName, BOOL *outValue);

/// dlopen các framework dùng chung của Facebook để class có sẵn khi gắn hook.
FOUNDATION_EXPORT void FXLoadFacebookFrameworks(void);
/// Gọi block (trên main queue, có debounce) mỗi khi dyld nạp thêm image.
FOUNDATION_EXPORT void FXOnImagesAdded(dispatch_block_t block);

/// Log vào Documents/fbxamer/fbxamer.log (giới hạn kích thước) và NSLog.
FOUNDATION_EXPORT void FXLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
FOUNDATION_EXPORT NSString *FXLogPath(void);
