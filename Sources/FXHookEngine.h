#import <Foundation/Foundation.h>

/// Kiểu hành vi của một hook khai báo theo bảng.
typedef NS_ENUM(NSInteger, FXHookKind) {
    FXKindSeen = 0,       // chặn gửi "đã xem" story lên server (có thể phát lại bằng nút Đánh dấu đã xem)
    FXKindNoop,           // không làm gì (trả 0/nil/NO) khi pref bật
    FXKindReturnYES,      // trả YES khi pref bật
    FXKindFilterAd,       // gọi gốc, trả nil nếu kết quả là quảng cáo
    FXKindFilterPYMK,     // ... nếu là "Những người bạn có thể biết"
    FXKindFilterSuggested,// ... nếu là bài viết gợi ý
    FXKindFilterReels,    // ... nếu là băng chuyền Reels
    FXKindFilterFeed,     // gộp 4 bộ lọc trên, mỗi bộ theo pref riêng
    FXKindConfirmLike,    // hỏi xác nhận trước khi gọi gốc
    FXKindBlockAuto,      // bỏ qua lời gọi nếu không do người dùng chạm (không có touch trong ~1 giây)
    FXKindSeenLocal,      // hàm "đánh dấu đã xem" tầng trên (cập nhật trên máy rồi mới gửi): cho chạy khi
                          // bật storyLocalSeen VÀ hàm gửi tầng dưới đã bị chặn; ngược lại xử lý như seen
};

typedef struct {
    const char *cls;   // tên class
    const char *sel;   // selector; tiền tố "+" = class method
    FXHookKind kind;
    const char *pref;  // key trong FXPrefs; NULL = luôn bật
} FXHookSpec;

/// Đăng ký và gắn các hook. Hook nào chưa có class sẽ được thử lại khi dyld nạp thêm image.
FOUNDATION_EXPORT void FXHookEngineRegister(const FXHookSpec *specs, size_t count);
/// Hook bổ sung từ JSON: [{"cls":"…","sel":"…","kind":"seen","pref":"anonStory"}]
FOUNDATION_EXPORT NSUInteger FXHookEngineRegisterJSON(NSString *json, NSError **error);
FOUNDATION_EXPORT void FXHookEngineRetryPending(void);

// --- Story seen ---
/// Số lời gọi "đã xem" đang bị giữ lại.
FOUNDATION_EXPORT NSUInteger FXSeenPendingCount(void);
/// Phát lại tất cả lời gọi bị giữ (gửi "đã xem" thật). Trả về số lời gọi đã phát lại.
FOUNDATION_EXPORT NSUInteger FXSeenReplayAll(void);
FOUNDATION_EXPORT void FXSeenClearPending(void);
/// Giữ lại một lời gọi seen tự hook (ngoài bảng) để nút 👁 phát lại.
FOUNDATION_EXPORT void FXSeenEnqueueReplay(dispatch_block_t replay);
/// Đặt YES khi hàm gửi seen tầng dưới (_markThreadsAsSeen…) đã được chặn thành công.
FOUNDATION_EXPORT void FXSeenSetLowLevelBlocked(BOOL blocked);
/// Khi bật: hook seen và NetGuard cho đi qua (dùng cho "Đánh dấu đã xem" trong phiên xem hiện tại).
FOUNDATION_EXPORT void FXSeenSetAllowThrough(BOOL allow);
FOUNDATION_EXPORT BOOL FXSeenAllowThrough(void);
/// TRUE nếu ẩn danh story đang có hiệu lực (pref bật và không ở chế độ allow-through).
FOUNDATION_EXPORT BOOL FXSeenShouldBlock(void);
