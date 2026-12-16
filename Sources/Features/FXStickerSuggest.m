// Gợi ý sticker/emoji khi gõ bình luận.
//
// Không swizzle class nào của Facebook: chỉ nghe thông báo chuẩn của UIKit
// (UITextView/UITextField …DidBeginEditing/DidChange/DidEndEditing). Khi ô đang gõ được nhận ra là ô
// bình luận (theo tên class của chuỗi view cha, view controller, placeholder hoặc nhãn trợ năng), đoán ý
// định từ cuối đoạn chữ ("kkk", "haha", "=))" → cười; "chúc mừng" → chúc mừng…) và hiện một thanh chip
// ngay phía trên ô nhập. Bấm chip là chèn emoji/câu bình luận vào cuối bằng -insertText: (đi qua delegate
// của Facebook như khi gõ phím).
//
// Khi ô vừa mở và chưa gõ gì: hiện bình luận nhanh. Nếu có hàm FXCommentContextSuggestions (gợi ý theo
// nội dung bài, file khác) thì lấy gợi ý từ đó qua dlsym, không cần liên kết cứng.
//
// Facebook 589 (tra từ bản đã giải mã, không đưa header vào repo):
//   - Ô bình luận là FBGrowingTextView (lớp con UITextView, có -placeholderText), delegate là
//     FBCommentComposerGrowingTextViewComponentController; chuỗi view cha có FBCommentComposer….
//   - Nút sticker: FBCommentComposerStickerButtonComponentController (-didMount, -willUnmount,
//     -didReceiveTap:). Chip "Sticker" cuối thanh gọi -didReceiveTap: để mở bảng sticker thật của Facebook.
//     Chèn thẳng một sticker cụ thể cần model sticker của Facebook (…StickerDrawerInputViewController
//     -stickerInputView:didSelectStickerModel:…), chưa làm.
// Log `sticker: controls …` ghi các nút quanh ô bình luận để kiểm tra trên máy.

#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXPrefs.h"
#import <objc/runtime.h>
#import <dlfcn.h>

#pragma mark - Log chẩn đoán (giới hạn)

static NSMutableSet<NSString *> *gLogged;
static NSInteger gLogLines;
static const NSInteger kFXStickerMaxLogLines = 40;

static void FXStickerLogOnce(NSString *key, NSString *line) {
    if (gLogLines >= kFXStickerMaxLogLines) return;
    if (!gLogged) gLogged = [NSMutableSet set];
    if ([gLogged containsObject:key]) return;
    [gLogged addObject:key];
    gLogLines++;
    FXLog(@"sticker: %@", line);
}

static NSString *FXShort(NSString *s, NSUInteger max) {
    if (![s isKindOfClass:[NSString class]]) return @"";
    s = [s stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    return s.length > max ? [[s substringToIndex:max] stringByAppendingString:@"…"] : s;
}

#pragma mark - Nhận diện ý định

static NSString *FXNormalize(NSString *s) {
    if (!s.length) return @"";
    NSString *t = [s stringByReplacingOccurrencesOfString:@"đ" withString:@"d" options:NSCaseInsensitiveSearch range:NSMakeRange(0, s.length)];
    t = [t stringByFoldingWithOptions:NSDiacriticInsensitiveSearch | NSCaseInsensitiveSearch locale:nil];
    return t.lowercaseString;
}

/// Thứ tự quan trọng: mục trước thắng mục sau. Mẫu áp dụng trên chữ đã bỏ dấu, chữ thường,
/// và phải nằm ở CUỐI đoạn đang gõ (cho phép dấu câu/khoảng trắng phía sau).
static NSArray<NSArray<NSString *> *> *FXIntentPatterns(void) {
    return @[
        @[@"congrats", @"chuc mung|cmsn|hpbd|happy birthday|sinh nhat(?: vui ve)?|congrat[a-z]*|chuc mung nam moi"],
        @[@"thanks",   @"cam on|camon|thanks?|tks|thx|thank you"],
        @[@"laugh",    @"k{3,}|(?:h[aei]){2,}h?|kaka+|lol+|lmao|=+\\){2,}|:+\\){2,}|cuoi(?: xiu| ia| be bung)?|hai (?:qua|vai|the)|buon cuoi|😂+|🤣+"],
        @[@"sad",      @"buon(?: qua| the)?|khoc|huhu+|hu hu|hic+|:+\\(+|tiec qua|chia buon|😢+|😭+"],
        @[@"angry",    @"tuc(?: qua| the)?|cay(?: qua| the)?|buc minh|dien(?: qua)?|ghet|😡+|😤+"],
        @[@"love",     @"yeu(?: qua| the)?|iu|thuong(?: qua| the)?|love|<3+|tha tim|❤️?|😍+|🥰+"],
        @[@"wow",      @"wow+|ghe|dinh(?: qua| that)?|xin(?: xo)?|omg|vip|dep(?: qua| the)?|chat(?: qua)?|uay|u la troi"],
        @[@"agree",    @"dung roi|dung vay|chuan(?: luon)?|ok+|oke+|okay|dong y|\\+1|uh+|uk|um+|👍+"],
    ];
}

NSString *FXStickerIntentForText(NSString *text) {
    static NSArray<NSArray *> *compiled;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray *out = [NSMutableArray array];
        for (NSArray<NSString *> *p in FXIntentPatterns()) {
            NSString *pattern = [NSString stringWithFormat:@"(?:^|[^a-z0-9])(?:%@)[\\s.,!?~]*$", p[1]];
            NSError *err;
            NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:&err];
            if (re) [out addObject:@[p[0], re]];
            else FXLog(@"sticker: bad pattern %@: %@", p[0], err.localizedDescription);
        }
        compiled = out;
    });
    NSString *t = FXNormalize(text);
    if (!t.length) return nil;
    // Chỉ xét phần cuối để nhẹ và để gợi ý bám theo từ vừa gõ.
    if (t.length > 40) t = [t substringFromIndex:[t rangeOfComposedCharacterSequenceAtIndex:t.length - 40].location];
    NSRange all = NSMakeRange(0, t.length);
    for (NSArray *c in compiled) {
        if ([(NSRegularExpression *)c[1] firstMatchInString:t options:0 range:all]) return c[0];
    }
    return nil;
}

NSArray<NSString *> *FXStickerSuggestionsForIntent(NSString *intent) {
    static NSDictionary<NSString *, NSArray<NSString *> *> *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        table = @{
            @"laugh":    @[@"😂", @"🤣", @"😆", @"=)))))", @"Cười xỉu 🤣", @"Hài thật sự 😂", @"Đau bụng quá 😂"],
            @"love":     @[@"❤️", @"😍", @"🥰", @"💕", @"Yêu ghê 🥰", @"Thả tim ❤️"],
            @"sad":      @[@"😢", @"😭", @"🥺", @"💔", @"Thương quá 🥺", @"Ôm cái nè 🫂"],
            @"wow":      @[@"😮", @"🤩", @"🔥", @"👏", @"Đỉnh thật 🔥", @"Xịn xò quá 🤩"],
            @"angry":    @[@"😡", @"😤", @"🤬", @"Bình tĩnh nào 😤"],
            @"congrats": @[@"🎉", @"🥳", @"🎂", @"🎁", @"Chúc mừng nha 🎉", @"Mừng sinh nhật 🎂🥳"],
            @"thanks":   @[@"🙏", @"🥰", @"❤️", @"Cảm ơn nhiều nha 🙏"],
            @"agree":    @[@"👍", @"💯", @"👌", @"Chuẩn luôn 💯", @"Quá đúng 👍"],
            @"quick":    @[@"Hay quá 👏", @"Haha 😂", @"Đỉnh 🔥", @"Thả tim ❤️", @"Hóng 👀", @"Chấm 🫡"],
        };
    });
    return intent ? table[intent] : nil;
}

#pragma mark - Nhận diện ô bình luận

static const void *kFXCommentBoxKey = &kFXCommentBoxKey;

static BOOL FXTextHasCommentWord(NSString *s) {
    NSString *t = FXNormalize(s);
    if (!t.length) return NO;
    for (NSString *w in @[@"binh luan", @"comment", @"tra loi", @"reply", @"phan hoi"]) {
        if ([t containsString:w]) return YES;
    }
    return NO;
}

static NSString *FXPlainString(id obj) {
    if ([obj isKindOfClass:[NSString class]]) return obj;
    if ([obj isKindOfClass:[NSAttributedString class]]) return [(NSAttributedString *)obj string];
    return nil;
}

/// Ghi các nút/nhãn quanh ô bình luận (một lần mỗi kiểu ô) để tìm nút sticker/GIF của Facebook.
static void FXLogComposerControls(UIView *tv, NSString *key) {
    UIView *box = tv;
    for (int i = 0; i < 4 && box.superview; i++) box = box.superview;
    NSMutableArray<NSString *> *found = [NSMutableArray array];
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:box];
    NSUInteger visited = 0;
    while (queue.count && visited < 200 && found.count < 16) {
        UIView *v = queue.firstObject;
        [queue removeObjectAtIndex:0];
        visited++;
        if (v != tv && !v.hidden) {
            NSString *lbl = v.accessibilityLabel;
            if ([v isKindOfClass:[UIControl class]] || lbl.length) {
                [found addObject:[NSString stringWithFormat:@"%@ \"%@\"", NSStringFromClass(v.class), FXShort(lbl, 24)]];
            }
        }
        [queue addObjectsFromArray:v.subviews];
    }
    FXStickerLogOnce([@"controls." stringByAppendingString:key],
                     [NSString stringWithFormat:@"controls near %@: %@", NSStringFromClass(tv.class), [found componentsJoinedByString:@", "]]);
}

static BOOL FXIsCommentBox(UIView *tv) {
    NSNumber *cached = objc_getAssociatedObject(tv, kFXCommentBoxKey);
    if (cached) return cached.boolValue;

    BOOL comment = NO, search = NO;
    NSMutableArray<NSString *> *chain = [NSMutableArray array];
    UIView *v = tv;
    for (int depth = 0; v && depth < 14; depth++, v = v.superview) {
        NSString *cn = NSStringFromClass(v.class);
        if (chain.count < 8) [chain addObject:cn];
        NSString *l = cn.lowercaseString;
        if ([l containsString:@"search"]) search = YES;
        if ([l containsString:@"comment"] || [l containsString:@"reply"]) comment = YES;
    }

    id delegate = [tv respondsToSelector:@selector(delegate)] ? FXSafeObject(tv, @"delegate") : nil;
    NSString *delegateName = delegate ? NSStringFromClass([delegate class]) : @"";
    if ([delegateName rangeOfString:@"CommentComposer"].location != NSNotFound) comment = YES;

    NSString *vcName = @"";
    UIResponder *r = tv.nextResponder;
    for (int i = 0; r && i < 40; i++, r = r.nextResponder) {
        if ([r isKindOfClass:[UIViewController class]]) { vcName = NSStringFromClass(r.class); break; }
    }
    NSString *vcl = vcName.lowercaseString;
    if ([vcl containsString:@"comment"] || [vcl containsString:@"ufi"]) comment = YES;
    if ([vcl containsString:@"search"]) search = YES;

    NSMutableArray<NSString *> *labels = [NSMutableArray array];
    id candidates[5] = {FXSafeObject(tv, @"placeholderText"), FXSafeObject(tv, @"placeholder"),
                        FXSafeObject(tv, @"attributedPlaceholder"), tv.accessibilityLabel, tv.accessibilityHint};
    for (int i = 0; i < 5; i++) {
        NSString *s = FXPlainString(candidates[i]);
        if (s.length) [labels addObject:s];
    }
    for (NSString *s in labels) if (FXTextHasCommentWord(s)) comment = YES;
    if (search) comment = NO;

    objc_setAssociatedObject(tv, kFXCommentBoxKey, @(comment), OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    NSString *key = [NSString stringWithFormat:@"%@|%@", [chain componentsJoinedByString:@">"], vcName];
    FXStickerLogOnce(key, [NSString stringWithFormat:@"text box %@ comment=%d delegate=%@ vc=%@ chain=%@ labels=%@",
                           NSStringFromClass(tv.class), comment, delegateName, vcName,
                           [chain componentsJoinedByString:@">"],
                           FXShort([labels componentsJoinedByString:@" | "], 60)]);
    if (comment) FXLogComposerControls(tv, key);
    return comment;
}

#pragma mark - Nút sticker thật của Facebook

/// Chip đặc biệt cuối thanh: mở bảng sticker của Facebook.
static NSString *const kFXOpenStickerChip = @"Sticker 🔎";
static __weak id gStickerButtonController;   // FBCommentComposerStickerButtonComponentController đang hiển thị
static IMP oStickerDidMount, oStickerWillUnmount;
static FXHookRecord *gStickerRecord;

static void FXTryHookStickerButton(void) {
    if (oStickerDidMount) return;
    Class cls = NSClassFromString(@"FBCommentComposerStickerButtonComponentController");
    if (!cls) { gStickerRecord.state = FXHookStateMissingClass; return; }
    SEL mountSel = NSSelectorFromString(@"didMount");
    SEL unmountSel = NSSelectorFromString(@"willUnmount");
    if (![cls instancesRespondToSelector:NSSelectorFromString(@"didReceiveTap:")]) {
        gStickerRecord.state = FXHookStateMissingMethod;
        return;
    }
    oStickerDidMount = FXSwizzle(cls, mountSel, imp_implementationWithBlock(^(id self) {
        gStickerButtonController = self;
        if (oStickerDidMount) ((void (*)(id, SEL))oStickerDidMount)(self, mountSel);
    }));
    oStickerWillUnmount = FXSwizzle(cls, unmountSel, imp_implementationWithBlock(^(id self) {
        if (gStickerButtonController == self) gStickerButtonController = nil;
        if (oStickerWillUnmount) ((void (*)(id, SEL))oStickerWillUnmount)(self, unmountSel);
    }));
    gStickerRecord.state = oStickerDidMount ? FXHookStateInstalled : FXHookStateMissingMethod;
    FXLog(@"sticker: sticker button hook %@", oStickerDidMount ? @"installed" : @"missing didMount");
}

static BOOL FXCanOpenStickerTray(void) {
    return gStickerButtonController != nil;
}

static void FXOpenStickerTray(void) {
    id ctl = gStickerButtonController;
    SEL tapSel = NSSelectorFromString(@"didReceiveTap:");
    if (!ctl || ![ctl respondsToSelector:tapSel]) {
        FXStickerLogOnce(@"open.none", @"open sticker tray: no mounted sticker button controller");
        return;
    }
    // Đoán: tham số là component gửi tap, controller không dùng tới. Ghi log để xác nhận trên máy.
    FXStickerLogOnce(@"open.call", [NSString stringWithFormat:@"open sticker tray via %@ -didReceiveTap:", NSStringFromClass([ctl class])]);
    @try {
        ((void (*)(id, SEL, id))objc_msgSend)(ctl, tapSel, nil);
    } @catch (NSException *e) {
        FXStickerLogOnce(@"open.exc", [NSString stringWithFormat:@"open sticker tray failed: %@", e.reason]);
    }
}

#pragma mark - Thanh gợi ý

static void FXStickerInsert(UIView *tv, NSString *item, NSString *intent);

@interface FXStickerBar : UIView
@property (nonatomic, weak) UIView *target;
@property (nonatomic, copy) NSString *intent;
- (void)setItems:(NSArray<NSString *> *)items;
@end

@implementation FXStickerBar {
    UIScrollView *_scroll;
    NSArray<NSString *> *_items;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.layer.cornerRadius = 20;
        self.clipsToBounds = YES;
        self.accessibilityIdentifier = @"fbxamer.stickerSuggest";
        UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThickMaterial]];
        blur.frame = self.bounds;
        blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:blur];
        _scroll = [[UIScrollView alloc] initWithFrame:self.bounds];
        _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _scroll.showsHorizontalScrollIndicator = NO;
        _scroll.alwaysBounceHorizontal = YES;
        _scroll.contentInset = UIEdgeInsetsMake(0, 6, 0, 6);
        [self addSubview:_scroll];
    }
    return self;
}

- (void)setItems:(NSArray<NSString *> *)items {
    if ([items isEqualToArray:_items]) return;
    _items = [items copy];
    for (UIView *v in [_scroll.subviews copy]) {
        if ([v isKindOfClass:[UIButton class]]) [v removeFromSuperview];
    }
    CGFloat x = 0, h = 40;
    for (NSUInteger i = 0; i < _items.count; i++) {
        NSString *s = _items[i];
        BOOL emojiOnly = [s rangeOfCharacterFromSet:NSCharacterSet.letterCharacterSet].location == NSNotFound &&
                         [s rangeOfString:@"="].location == NSNotFound;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:s forState:UIControlStateNormal];
        [b setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:emojiOnly ? 22 : 15];
        b.backgroundColor = UIColor.tertiarySystemFillColor;
        b.layer.cornerRadius = 15;
        b.contentEdgeInsets = UIEdgeInsetsMake(0, 10, 0, 10);
        b.tag = (NSInteger)i;
        [b sizeToFit];
        CGFloat w = MAX(b.bounds.size.width, 38);
        b.frame = CGRectMake(x, (h - 30) / 2, w, 30);
        [b addTarget:self action:@selector(fx_tap:) forControlEvents:UIControlEventTouchUpInside];
        [_scroll addSubview:b];
        x += w + 6;
    }
    _scroll.contentSize = CGSizeMake(MAX(x - 6, 0), h);
    _scroll.contentOffset = CGPointMake(-_scroll.contentInset.left, 0);
}

- (void)fx_tap:(UIButton *)b {
    if (b.tag < 0 || (NSUInteger)b.tag >= _items.count) return;
    NSString *item = _items[(NSUInteger)b.tag];
    if ([item isEqualToString:kFXOpenStickerChip]) { FXOpenStickerTray(); return; }
    FXStickerInsert(self.target, item, self.intent);
}

@end

#pragma mark - Điều khiển

static FXStickerBar *gBar;
static NSString *gSuppressText;   // chữ ngay sau khi chèn: không hiện lại thanh cho tới khi người dùng gõ tiếp

static NSString *FXTextOf(UIView *v) {
    if ([v isKindOfClass:[UITextView class]]) return ((UITextView *)v).text ?: @"";
    if ([v isKindOfClass:[UITextField class]]) return ((UITextField *)v).text ?: @"";
    return @"";
}

static void FXStickerHide(void) {
    gBar.hidden = YES;
    gBar.target = nil;
}

static void FXStickerLayout(void) {
    UIView *tv = gBar.target;
    UIWindow *win = tv.window;
    if (!gBar || !tv || !win) return;
    CGRect r = [tv convertRect:tv.bounds toView:win];
    CGFloat h = 40;
    CGFloat top = CGRectGetMinY(r) - h - 10;
    if (top < win.safeAreaInsets.top + 4) top = CGRectGetMaxY(r) + 6; // ô nhập ở sát mép trên
    gBar.frame = CGRectMake(8, top, CGRectGetWidth(win.bounds) - 16, h);
}

static void FXStickerShow(UIView *tv, NSString *intent, NSArray<NSString *> *items) {
    UIWindow *win = tv.window;
    if (!win || !items.count) { FXStickerHide(); return; }
    if (!gBar) gBar = [[FXStickerBar alloc] initWithFrame:CGRectMake(0, 0, 100, 40)];
    if (gBar.superview != win) [win addSubview:gBar];
    else [win bringSubviewToFront:gBar];
    gBar.target = tv;
    gBar.intent = intent;
    FXStickerLayout();
    [gBar setItems:items];
    gBar.hidden = NO;
}

/// Gợi ý theo nội dung bài (nếu file khác cung cấp), tra bằng dlsym để không phụ thuộc liên kết.
static NSArray<NSString *> *FXContextSuggestions(UIView *tv) {
    typedef NSArray<NSString *> *(*FXCtxFn)(UIView *);
    static FXCtxFn fn;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ fn = (FXCtxFn)dlsym(RTLD_DEFAULT, "FXCommentContextSuggestions"); });
    if (!fn) return nil;
    NSArray *out = nil;
    @try { out = fn(tv); } @catch (__unused NSException *e) { out = nil; }
    if (![out isKindOfClass:[NSArray class]] || !out.count) return nil;
    NSMutableArray<NSString *> *clean = [NSMutableArray array];
    for (id s in out) {
        if ([s isKindOfClass:[NSString class]] && [(NSString *)s length]) [clean addObject:s];
        if (clean.count >= 8) break;
    }
    return clean.count ? clean : nil;
}

static void FXStickerUpdate(UIView *tv) {
    if (!FXPrefBool(FXKeyStickerSuggest) || !tv.window || !tv.isFirstResponder) { FXStickerHide(); return; }
    BOOL isComment = FXIsCommentBox(tv); // luôn gọi để có log chẩn đoán
    if (!isComment && !FXPrefBool(FXKeyStickerAnyBox)) { FXStickerHide(); return; }

    NSString *text = FXTextOf(tv);
    if (gSuppressText) {
        if ([text isEqualToString:gSuppressText]) { FXStickerHide(); return; }
        gSuppressText = nil;
    }

    NSString *intent = FXStickerIntentForText(text);
    NSArray<NSString *> *items = FXStickerSuggestionsForIntent(intent);
    if (!items && ![text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length) {
        items = FXContextSuggestions(tv);
        intent = items ? @"context" : @"quick";
        if (!items) items = FXStickerSuggestionsForIntent(@"quick");
    }
    if (!items) { FXStickerHide(); return; }
    if (isComment && FXCanOpenStickerTray()) items = [items arrayByAddingObject:kFXOpenStickerChip];
    FXStickerLogOnce([@"intent." stringByAppendingString:intent], [NSString stringWithFormat:@"show %@ (%lu chips)", intent, (unsigned long)items.count]);
    FXStickerShow(tv, intent, items);
}

static void FXStickerInsert(UIView *tv, NSString *item, NSString *intent) {
    if (!tv.window || ![tv conformsToProtocol:@protocol(UITextInput)]) { FXStickerHide(); return; }
    id<UITextInput> input = (id<UITextInput>)tv;
    if (input.markedTextRange) [input unmarkText]; // đang gõ dở Telex/VNI
    NSString *text = FXTextOf(tv);
    NSString *ins = item;
    if (text.length) {
        unichar last = [text characterAtIndex:text.length - 1];
        if (![NSCharacterSet.whitespaceAndNewlineCharacterSet characterIsMember:last]) ins = [@" " stringByAppendingString:item];
    }
    UITextPosition *end = input.endOfDocument;
    UITextRange *endRange = end ? [input textRangeFromPosition:end toPosition:end] : nil;
    if (endRange) input.selectedTextRange = endRange;
    [input insertText:ins];
    gSuppressText = FXTextOf(tv);
    FXStickerHide();
    FXStickerLogOnce([@"insert." stringByAppendingString:intent ?: @"?"],
                     [NSString stringWithFormat:@"inserted (%@) into %@, length %lu -> %lu", intent, NSStringFromClass(tv.class),
                      (unsigned long)text.length, (unsigned long)gSuppressText.length]);
}

void FXInstallStickerSuggest(void) {
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    void (^update)(NSNotification *) = ^(NSNotification *n) {
        if (!NSThread.isMainThread) return;
        UIView *v = n.object;
        if ([v isKindOfClass:[UIView class]]) FXStickerUpdate(v);
    };
    void (^end)(NSNotification *) = ^(NSNotification *n) {
        if (!NSThread.isMainThread) return;
        if (n.object == gBar.target) FXStickerHide();
        gSuppressText = nil;
    };
    for (NSString *name in @[UITextViewTextDidBeginEditingNotification, UITextViewTextDidChangeNotification,
                             UITextFieldTextDidBeginEditingNotification, UITextFieldTextDidChangeNotification]) {
        [nc addObserverForName:name object:nil queue:nil usingBlock:update];
    }
    for (NSString *name in @[UITextViewTextDidEndEditingNotification, UITextFieldTextDidEndEditingNotification]) {
        [nc addObserverForName:name object:nil queue:nil usingBlock:end];
    }
    [nc addObserverForName:UIKeyboardDidChangeFrameNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        if (gBar && !gBar.hidden) FXStickerLayout();
    }];
    [nc addObserverForName:FXPrefsChangedNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
        if (!FXPrefBool(FXKeyStickerSuggest)) FXStickerHide();
    }];
    gStickerRecord = FXRecordHook(FXKeyStickerSuggest, @"FBCommentComposerStickerButtonComponentController", @"didMount", @"sticker",
                                  FXHookStatePending, nil);
    FXTryHookStickerButton();
    FXOnImagesAdded(^{ FXTryHookStickerButton(); });
    FXLog(@"sticker: installed (enabled=%d, anyBox=%d)", FXPrefBool(FXKeyStickerSuggest), FXPrefBool(FXKeyStickerAnyBox));
}
