// Gợi ý sticker (emoji/kaomoji) và câu bình luận vui theo NỘI DUNG BÀI VIẾT khi mở ô bình luận.
//
// File này không có UI và không hook gì. Nó chỉ cung cấp hàm
//     NSArray<NSString *> *FXCommentContextSuggestions(UIView *composer)
// cho thanh gợi ý của FXStickerSuggest.m (gợi ý khi gõ, nhánh khác). Thanh đó tìm hàm này bằng
// dlsym(RTLD_DEFAULT, "FXCommentContextSuggestions") khi ô bình luận vừa mở (chưa gõ gì), nên hai
// nhánh không phụ thuộc nhau lúc link.
//
// Cách làm:
//   1. Gom chữ đang hiển thị ở màn hình trên cùng (UILabel, UITextView, nhãn trợ năng của view vẽ chữ
//      của ComponentKit), bỏ chính ô bình luận. Bài viết thường là đoạn dài nhất. Đây là PHỎNG ĐOÁN:
//      chưa có class-dump của màn hình bình luận.
//   2. Bộ gợi ý chạy hoàn toàn trên máy (không gửi gì lên mạng), chấm điểm theo chủ đề từ khoá
//      (cười, buồn, đồ ăn, chúc mừng…), so khớp nguyên từ sau khi bỏ dấu tiếng Việt.
//   3. Trả về tối đa 4 emoji/kaomoji rồi tối đa 4 câu bình luận (tiếng Việt nếu màn hình có chữ có dấu).
//
// "Sticker" ở đây là emoji/kaomoji: gửi sticker thật của Facebook cần class của bộ chọn sticker.
// Log (tiền tố "comment suggest:") không bao giờ chứa nội dung bài viết, chỉ số lượng và tên chủ đề.

#import <UIKit/UIKit.h>
#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXPrefs.h"
#import "FXUI.h"

#pragma mark - Bộ gợi ý (thuần Foundation)

@interface FXSuggestTopic : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSArray<NSString *> *keywords;   // đã bỏ dấu, chữ thường; có thể nhiều từ
@property (nonatomic, copy) NSArray<NSString *> *stickers;
@property (nonatomic, copy) NSArray<NSString *> *commentsVI;
@property (nonatomic, copy) NSArray<NSString *> *commentsEN;
@end
@implementation FXSuggestTopic
@end

static FXSuggestTopic *FXTopic(NSString *name, NSArray *kw, NSArray *st, NSArray *vi, NSArray *en) {
    FXSuggestTopic *t = [FXSuggestTopic new];
    t.name = name;
    t.keywords = kw;
    t.stickers = st;
    t.commentsVI = vi;
    t.commentsEN = en;
    return t;
}

static NSArray<FXSuggestTopic *> *FXTopics(void) {
    static NSArray *topics;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        topics = @[
            FXTopic(@"laugh",
                    @[@"haha", @"hihi", @"hehe", @"kkk", @"lol", @"lmao", @"cuoi", @"buon cuoi", @"meme", @"funny", @"troll", @"vui", @"xam", @"ba dao", @"lay loi", @"hai huoc", @"hai vl"],
                    @[@"😂", @"🤣🤣🤣", @"(≧▽≦)", @"😆", @"(￣▽￣)ノ", @"💀"],
                    @[@"Cười xỉu thật sự 🤣", @"Ai cho bạn hài vậy 😂", @"Đọc xong cười như được mùa", @"Admin cho xin thuốc cầm cười với",
                      @"Hài vô tri nhưng mà cuốn 😆"],
                    @[@"I'm crying 😂", @"This made my day 🤣", @"Who allowed you to be this funny"]),
            FXTopic(@"sad",
                    @[@"buon", @"khoc", @"that tinh", @"chia tay", @"co don", @"met", @"rip", @"vinh biet", @"sad", @"cry", @"miss", @"dau long"],
                    @[@"🥲", @"😢", @"(｡•́︿•̀｡)", @"🫂", @"💔"],
                    @[@"Ôm cái nè 🫂", @"Buồn gì kể nghe, mai mình đi trà sữa", @"Mọi chuyện rồi sẽ ổn thôi 💪",
                      @"Cười lên cho đời bớt khổ 🥲"],
                    @[@"Sending hugs 🫂", @"It'll get better 💪", @"Here if you need to talk"]),
            FXTopic(@"love",
                    @[@"yeu", @"thuong", @"crush", @"nguoi yeu", @"ny", @"hen ho", @"dam cuoi", @"ky niem", @"love", @"couple", @"valentine", @"anh yeu", @"em yeu"],
                    @[@"🥰", @"😍", @"(♡˙︶˙♡)", @"💕", @"🫶"],
                    @[@"Ngọt xỉu, cho xin ít đường với 🥰", @"Ghen tị ghê á 😍", @"Khi nào phát kẹo đây",
                      @"Đẹp đôi quá trời 💕"],
                    @[@"Too cute 🥰", @"Goals 😍", @"Love this 💕"]),
            FXTopic(@"food",
                    @[@"do an", @"mon", @"ngon", @"doi", @"tra sua", @"lau", @"nuong", @"pho", @"bun", @"banh", @"cafe", @"ca phe", @"nau", @"food", @"yummy", @"recipe", @"pizza", @"an vat", @"an gi", @"an uong", @"com tam", @"an com"],
                    @[@"🤤", @"😋", @"🍜", @"(っ˘ڡ˘ς)", @"🍲"],
                    @[@"Nhìn mà đói bụng ghê 🤤", @"Quán nào vậy, cho xin địa chỉ", @"Lần sau nhớ rủ mình với 😋",
                      @"Đang giảm cân mà thấy cái này là thua"],
                    @[@"Now I'm hungry 🤤", @"Where is this place?", @"Save me a bite 😋"]),
            FXTopic(@"congrats",
                    @[@"chuc mung", @"sinh nhat", @"hpbd", @"happy birthday", @"tot nghiep", @"thang chuc", @"trung tuyen", @"ra mat", @"khai truong", @"thanh cong", @"congrats", @"congratulations", @"birthday", @"anniversary", @"ky niem", @"len chuc", @"dat giai", @"giai nhat", @"do dai hoc"],
                    @[@"🎉", @"🥳", @"👏👏👏", @"\\(^o^)/", @"🎂"],
                    @[@"Chúc mừng nha 🎉", @"Đỉnh quá, khao đi chứ 🥳", @"Xứng đáng lắm luôn 👏",
                      @"Mãi đỉnh nha, chúc mọi điều tốt đẹp"],
                    @[@"Congrats! 🎉", @"So well deserved 👏", @"Party time 🥳"]),
            FXTopic(@"wow",
                    @[@"dinh", @"dep", @"wow", @"tuyet", @"pro", @"ghe", @"amazing", @"awesome", @"cool", @"view", @"hoang hon", @"bien", @"nui", @"xin xo", @"canh dep"],
                    @[@"🤩", @"😮", @"🔥", @"(⊙_⊙)", @"👍"],
                    @[@"Đỉnh của chóp 🔥", @"Xịn xò quá trời", @"Cho xin bí kíp với", @"Đẹp muốn xỉu 🤩"],
                    @[@"This is fire 🔥", @"Wow, stunning 🤩", @"Teach me your ways"]),
            FXTopic(@"pet",
                    @[@"meo", @"cun", @"boss", @"sen", @"pet", @"cat", @"dog", @"puppy", @"kitten", @"chu cho", @"cun con", @"cho con"],
                    @[@"🐶", @"🐱", @"(=^･ω･^=)", @"🥹", @"🐾"],
                    @[@"Boss cưng xỉu 🥹", @"Cho mình xin vía nuôi boss với", @"Sen này hạnh phúc ghê",
                      @"Muốn bắt cóc bé về nuôi quá 🐾"],
                    @[@"So cute 🥹", @"Protect at all costs 🐾", @"I need one"]),
            FXTopic(@"work",
                    @[@"deadline", @"hoc", @"di lam", @"lam viec", @"luong", @"sep", @"thu hai", @"tang ca", @"ot", @"kpi", @"exam", @"work", @"monday", @"office", @"boss", @"task", @"bai tap", @"di thi", @"ky thi", @"thi cu"],
                    @[@"😵‍💫", @"🫠", @"(╯°□°）╯︵ ┻━┻", @"😮‍💨", @"☕"],
                    @[@"Đúng tâm trạng của mình luôn 🫠", @"Deadline dí chạy không kịp thở", @"Lương về là đi luôn 💸",
                      @"Cố lên, cuối tuần sắp tới rồi ☕"],
                    @[@"Felt this 🫠", @"Mood every Monday", @"Coffee first ☕"]),
            FXTopic(@"money",
                    @[@"tien", @"sale", @"giam gia", @"re", @"dau tu", @"chung khoan", @"vang", @"crypto", @"money", @"price", @"cheap", @"expensive", @"gia bao nhieu", @"bao nhieu tien", @"mua sam"],
                    @[@"💸", @"🤑", @"(¬‿¬)", @"😳"],
                    @[@"Ví mình đang khóc 💸", @"Giá này là thật hả trời 😳", @"Ib giá giúp mình với",
                      @"Nhìn xong muốn chốt đơn liền"],
                    @[@"My wallet is crying 💸", @"Take my money", @"Is this price real? 😳"]),
            FXTopic(@"angry",
                    @[@"buc", @"tuc", @"kho chiu", @"phot", @"drama", @"lua dao", @"scam", @"angry", @"hate", @"wtf", @"tuc gian", @"buc minh"],
                    @[@"😤", @"🙄", @"(ಠ_ಠ)", @"🍿"],
                    @[@"Hóng drama 🍿", @"Bình tĩnh, hít thở sâu nào", @"Ủa gì kỳ vậy 🙄", @"Cho xin thêm chi tiết với"],
                    @[@"Grabbing popcorn 🍿", @"Deep breaths", @"Wait, what? 🙄"]),
            FXTopic(@"travel",
                    @[@"du lich", @"di choi", @"phuot", @"da lat", @"vung tau", @"phu quoc", @"sa pa", @"ha noi", @"sai gon",
                      @"travel", @"trip", @"vacation", @"beach", @"bien", @"check in"],
                    @[@"✈️", @"🏖️", @"😎", @"(•̀ᴗ•́)و"],
                    @[@"Cho mình đi ké với 😎", @"Chỗ này ở đâu vậy, đẹp ghê", @"Ghen tị với người đi chơi ✈️"],
                    @[@"Take me with you ✈️", @"Where is this?", @"Living the dream 😎"]),
        ];
    });
    return topics;
}

static FXSuggestTopic *FXGenericTopic(void) {
    static FXSuggestTopic *t;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        t = FXTopic(@"generic", @[],
                    @[@"👍", @"😂", @"🔥", @"🥰", @"(￣▽￣)ノ"],
                    @[@"Hay quá, cho mình lưu lại", @"Chuẩn không cần chỉnh 👍", @"Hóng phần tiếp theo", @"Đỉnh thật sự 🔥"],
                    @[@"Love this 👍", @"So true", @"Waiting for part 2"]);
    });
    return t;
}

/// Chữ thường, bỏ dấu tiếng Việt (kể cả đ), mọi ký tự không phải chữ/số → khoảng trắng.
/// Trả về " tu1 tu2 … " để so khớp nguyên từ bằng " kw ".
static NSString *FXNormalize(NSString *s) {
    if (!s.length) return @" ";
    NSString *l = [[s lowercaseString] stringByReplacingOccurrencesOfString:@"đ" withString:@"d"];
    l = [l stringByApplyingTransform:NSStringTransformStripDiacritics reverse:NO] ?: l;
    NSMutableString *out = [NSMutableString stringWithCapacity:l.length + 2];
    [out appendString:@" "];
    NSCharacterSet *alnum = NSCharacterSet.alphanumericCharacterSet;
    BOOL lastSpace = YES;
    for (NSUInteger i = 0; i < l.length; i++) {
        unichar c = [l characterAtIndex:i];
        if ([alnum characterIsMember:c]) {
            [out appendFormat:@"%C", c];
            lastSpace = NO;
        } else if (!lastSpace) {
            [out appendString:@" "];
            lastSpace = YES;
        }
    }
    if (!lastSpace) [out appendString:@" "];
    return out;
}

/// "kkk", "hahaha", "hihi", "=))", ":)))", "lol", 😂… trong chữ người dùng gõ.
static BOOL FXLooksLikeLaugh(NSString *raw) {
    if (!raw.length) return NO;
    static NSRegularExpression *re;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        re = [NSRegularExpression regularExpressionWithPattern:
              @"(^|[^a-z])(k{3,}|(ha){2,}h?|(he){2,}|(hi){2,}|(hj){2,}|(kaka)+|lo+l|lmao+|xd+)([^a-z]|$)|[=:;]\\){2,}|😂|🤣|😆"
                                                      options:NSRegularExpressionCaseInsensitive error:nil];
    });
    NSString *l = raw.lowercaseString;
    return [re firstMatchInString:l options:0 range:NSMakeRange(0, l.length)] != nil;
}

static NSArray *FXShuffled(NSArray *a) {
    NSMutableArray *m = [a mutableCopy];
    for (NSUInteger i = m.count; i > 1; i--) [m exchangeObjectAtIndex:i - 1 withObjectAtIndex:arc4random_uniform((uint32_t)i)];
    return m;
}

static BOOL FXTextLooksVietnamese(NSString *s) {
    if (!s.length) return NO;
    static NSCharacterSet *vi;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        vi = [NSCharacterSet characterSetWithCharactersInString:
              @"ăâđêôơưáàảãạắằẳẵặấầẩẫậéèẻẽẹếềểễệíìỉĩịóòỏõọốồổỗộớờởỡợúùủũụứừửữựýỳỷỹỵ"];
    });
    return [s.lowercaseString rangeOfCharacterFromSet:vi].location != NSNotFound;
}

/// Kết quả: @{@"stickers": [...], @"comments": [...], @"topics": [...]}.
/// Chữ đang gõ tính gấp 3 lần nội dung bài; gõ kiểu cười ("kkk") luôn đưa chủ đề cười lên đầu.
static NSDictionary *FXSuggestForContext(NSString *postText, NSString *typedText) {
    NSString *post = FXNormalize(postText);
    NSString *typed = FXNormalize(typedText);
    NSMutableArray<NSDictionary *> *scored = [NSMutableArray array];
    for (FXSuggestTopic *t in FXTopics()) {
        NSInteger score = 0;
        for (NSString *kw in t.keywords) {
            NSString *needle = [NSString stringWithFormat:@" %@ ", kw];
            if ([post containsString:needle]) score += 1;
            if ([typed containsString:needle]) score += 3;
        }
        if ([t.name isEqualToString:@"laugh"] && FXLooksLikeLaugh(typedText)) score += 100;
        if (score > 0) [scored addObject:@{@"t": t, @"s": @(score)}];
    }
    [scored sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"s"] compare:a[@"s"]];
    }];
    NSMutableArray<FXSuggestTopic *> *picked = [NSMutableArray array];
    for (NSDictionary *d in scored) {
        if (picked.count >= 2) break;
        [picked addObject:d[@"t"]];
    }
    if (!picked.count) [picked addObject:FXGenericTopic()];

    BOOL vi = FXTextLooksVietnamese(postText) || FXTextLooksVietnamese(typedText) ||
              (!postText.length && [[NSLocale preferredLanguages].firstObject hasPrefix:@"vi"]);
    NSMutableArray *stickers = [NSMutableArray array], *comments = [NSMutableArray array], *names = [NSMutableArray array];
    // Chủ đề đầu nhận phần lớn chỗ, chủ đề thứ hai bổ sung.
    NSUInteger stickerQuota[2] = {4, 2}, commentQuota[2] = {3, 2};
    for (NSUInteger i = 0; i < picked.count; i++) {
        FXSuggestTopic *t = picked[i];
        [names addObject:t.name];
        NSUInteger sq = picked.count == 1 ? 6 : stickerQuota[i], cq = picked.count == 1 ? 4 : commentQuota[i];
        for (NSString *s in FXShuffled(t.stickers)) {
            if (sq == 0) break;
            if (![stickers containsObject:s]) { [stickers addObject:s]; sq--; }
        }
        for (NSString *c in FXShuffled(vi ? t.commentsVI : t.commentsEN)) {
            if (cq == 0) break;
            if (![comments containsObject:c]) { [comments addObject:c]; cq--; }
        }
    }
    return @{@"stickers": stickers, @"comments": comments, @"topics": names};
}

#pragma mark - Đọc nội dung bài viết trên màn hình

/// Gom chữ đang hiển thị trong `root` (cap bài viết + bình luận đang hiện), bỏ `exclude`.
/// Có giới hạn số view và số ký tự; chỉ chạy một lần mỗi khi mở ô bình luận.
static NSString *FXCollectVisibleText(UIView *root, UIView *exclude, UIWindow *win, NSUInteger *outCount) {
    NSMutableOrderedSet<NSString *> *texts = [NSMutableOrderedSet orderedSet];
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:root];
    NSUInteger budget = 2500, head = 0;
    while (head < queue.count && budget--) {
        UIView *v = queue[head++];
        if (v.hidden || v.alpha < 0.05 || v == exclude) continue;
        if (win && !CGRectIntersectsRect([v convertRect:v.bounds toView:nil], win.bounds)) continue;
        NSString *t = nil;
        if ([v isKindOfClass:[UILabel class]]) t = ((UILabel *)v).text;
        else if ([v isKindOfClass:[UITextView class]]) t = ((UITextView *)v).text;
        else if (v.accessibilityLabel.length && [NSStringFromClass([v class]) rangeOfString:@"Text"].location != NSNotFound)
            t = v.accessibilityLabel; // CKTextComponentView…: ComponentKit vẽ chữ, không có UILabel
        if ([t isKindOfClass:[NSString class]] && t.length >= 4) [texts addObject:t];
        [queue addObjectsFromArray:v.subviews];
    }
    // Đoạn dài trước (thường là bài viết), tối đa ~2000 ký tự.
    NSArray<NSString *> *sorted = [texts.array sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return a.length > b.length ? NSOrderedAscending : (a.length < b.length ? NSOrderedDescending : NSOrderedSame);
    }];
    NSMutableString *out = [NSMutableString string];
    for (NSString *t in sorted) {
        if (out.length > 2000) break;
        [out appendString:t];
        [out appendString:@"\n"];
    }
    if (outCount) *outCount = texts.count;
    return out;
}

#pragma mark - Hàm cho thanh gợi ý

static __weak UIView *gLastComposer;
static NSArray<NSString *> *gLastResult;
static double gLastTime;

NSArray<NSString *> *FXCommentContextSuggestions(UIView *composer) {
    if (!composer || !FXPrefBool(FXKeyCommentSuggest) || ![NSThread isMainThread]) return nil;
    double now = CFAbsoluteTimeGetCurrent();
    // Cùng một ô, mở lại trong 10 giây: dùng lại kết quả (không quét lại cây view).
    if (composer == gLastComposer && gLastResult && now - gLastTime < 10) return gLastResult;

    UIWindow *win = composer.window ?: FXKeyWindow();
    UIViewController *top = FXTopViewController();
    UIView *root = (top.view && top.view.window == win) ? top.view : win;
    if (!root) return nil;
    // Bỏ cả khối composer (placeholder, nút gửi…), không chỉ ô chữ. Tên class lấy từ FB 589.
    UIView *exclude = composer;
    Class host = NSClassFromString(@"FBCommentComposerComponentHostingView");
    for (UIView *v = composer.superview; host && v; v = v.superview) {
        if ([v isKindOfClass:host]) { exclude = v; break; }
    }
    NSUInteger count = 0;
    NSString *post = FXCollectVisibleText(root, exclude, win, &count);
    NSString *typed = nil;
    if ([composer isKindOfClass:[UITextView class]]) typed = ((UITextView *)composer).text;
    else if ([composer isKindOfClass:[UITextField class]]) typed = ((UITextField *)composer).text;

    NSDictionary *s = FXSuggestForContext(post, typed);
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (NSString *x in s[@"stickers"]) { if (out.count < 4) [out addObject:x]; }
    NSUInteger stickers = out.count;
    for (NSString *x in s[@"comments"]) { if (out.count < stickers + 4) [out addObject:x]; }

    static NSUInteger logs;
    if (logs < 30) {
        logs++;
        FXLog(@"comment suggest: %@ in %@: %lu texts, %lu chars, topics=%@", NSStringFromClass([composer class]),
              NSStringFromClass([top class]), (unsigned long)count, (unsigned long)post.length,
              [s[@"topics"] componentsJoinedByString:@","]);
    }
    gLastComposer = composer;
    gLastResult = [out copy];
    gLastTime = now;
    return gLastResult;
}
