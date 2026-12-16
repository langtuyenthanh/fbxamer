#import "FXSettingsViewController.h"
#import "FXFeatures.h"
#import "FXCompat.h"
#import "FXPrefs.h"
#import "FXHookEngine.h"
#import "FXL10n.h"
#import "FXUI.h"
#import <mach-o/dyld.h>

#pragma mark - Model

@interface FXRow : NSObject
@property (nonatomic, copy) NSString *key;      // switch
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) void (^action)(UITableViewCell *cell);
@property (nonatomic) BOOL destructive;
@end
@implementation FXRow
+ (instancetype)toggle:(NSString *)key {
    FXRow *r = [FXRow new];
    r.key = key;
    // pref "anonStory" -> chuỗi "AnonStory"
    NSString *l10nKey = [[key substringToIndex:1].uppercaseString stringByAppendingString:[key substringFromIndex:1]];
    r.title = FXL(l10nKey);
    NSString *subKey = [l10nKey stringByAppendingString:@".Sub"];
    NSString *sub = FXL(subKey);
    r.subtitle = [sub isEqualToString:subKey] ? nil : sub;
    return r;
}
+ (instancetype)action:(NSString *)titleKey block:(void (^)(UITableViewCell *))block {
    FXRow *r = [FXRow new];
    r.title = FXL(titleKey);
    r.action = block;
    return r;
}
@end

@interface FXSection : NSObject
@property (nonatomic, copy) NSString *header;
@property (nonatomic, copy) NSString *footer;
@property (nonatomic, copy) NSArray<FXRow *> *rows;
@end
@implementation FXSection
+ (instancetype)header:(NSString *)h footer:(NSString *)f rows:(NSArray *)rows {
    FXSection *s = [FXSection new];
    s.header = h;
    s.footer = f;
    s.rows = rows;
    return s;
}
@end

#pragma mark - Class scan (tìm hook seen ngay trên máy)

static NSString *FXScanClasses(void) {
    NSString *bundle = [NSBundle mainBundle].bundlePath;
    NSRegularExpression *clsRe = [NSRegularExpression regularExpressionWithPattern:@"(stor|snack|bucket|seen|viewer|sponsor|ad(s)?unit|pymk|reels)" options:NSRegularExpressionCaseInsensitive error:nil];
    NSRegularExpression *selRe = [NSRegularExpression regularExpressionWithPattern:@"(seen|markread|markasread|viewed|sponsor|isad|autoadvance|advanceto)" options:NSRegularExpressionCaseInsensitive error:nil];
    NSMutableString *out = [NSMutableString string];
    NSMutableArray *json = [NSMutableArray array];
    [out appendFormat:@"Facebook %@ (%@)\n\n",
        [NSBundle mainBundle].infoDictionary[@"CFBundleShortVersionString"],
        [NSBundle mainBundle].infoDictionary[@"CFBundleVersion"]];

    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *imgName = _dyld_get_image_name(i);
        if (!imgName || ![@(imgName) hasPrefix:bundle]) continue;
        unsigned int nClasses = 0;
        const char **names = objc_copyClassNamesForImage(imgName, &nClasses);
        if (!names) continue;
        for (unsigned int c = 0; c < nClasses; c++) {
            NSString *cn = @(names[c]);
            if (![clsRe firstMatchInString:cn options:0 range:NSMakeRange(0, cn.length)]) continue;
            Class cls = objc_getClass(names[c]);
            if (!cls) continue;
            unsigned int nm = 0;
            Method *methods = class_copyMethodList(cls, &nm);
            NSMutableArray *hits = [NSMutableArray array];
            for (unsigned int m = 0; m < nm; m++) {
                NSString *sel = NSStringFromSelector(method_getName(methods[m]));
                if ([selRe firstMatchInString:sel options:0 range:NSMakeRange(0, sel.length)]) {
                    [hits addObject:[NSString stringWithFormat:@"  - %@  %s", sel, method_getTypeEncoding(methods[m])]];
                    if ([sel rangeOfString:@"seen" options:NSCaseInsensitiveSearch].location != NSNotFound &&
                        ([sel rangeOfString:@"send" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                         [sel rangeOfString:@"mark" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                         [sel rangeOfString:@"update" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
                        [json addObject:@{@"cls": cn, @"sel": sel, @"kind": @"seen", @"pref": FXKeyAnonStory}];
                    }
                }
            }
            free(methods);
            if (hits.count) {
                [out appendFormat:@"%@  [%@]\n%@\n", cn, @(imgName).lastPathComponent, [hits componentsJoinedByString:@"\n"]];
            }
        }
        free(names);
    }
    NSData *jd = [NSJSONSerialization dataWithJSONObject:json options:NSJSONWritingPrettyPrinted error:nil];
    [out appendFormat:@"\n\n# Ứng viên hook seen (xem kỹ trước khi nhập):\n%@\n", [[NSString alloc] initWithData:jd encoding:NSUTF8StringEncoding]];
    return out;
}

#pragma mark - Settings

@implementation FXSettingsViewController {
    NSArray<FXSection *> *_sections;
}

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = FXL(@"Title");
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(close)];
    [self buildSections];
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)buildSections {
    __weak typeof(self) weakSelf = self;
    _sections = @[
        [FXSection header:FXL(@"Section.Stories") footer:FXL(@"Stories.Footer") rows:@[
            [FXRow toggle:FXKeyAnonStory],
            [FXRow toggle:FXKeyStoryLocalSeen],
            [FXRow toggle:FXKeyMarkSeenButton],
            [FXRow toggle:FXKeyDisableAutoNext],
        ]],
        [FXSection header:FXL(@"Section.Ads") footer:nil rows:@[
            [FXRow toggle:FXKeyNoAds],
            [FXRow toggle:FXKeyNoPYMK],
            [FXRow toggle:FXKeyNoSuggested],
            [FXRow toggle:FXKeyNoReelsCarousel],
        ]],
        [FXSection header:FXL(@"Section.Download") footer:nil rows:@[
            [FXRow toggle:FXKeyDownloadVideo],
            [FXRow toggle:FXKeyReelsButton],
            [FXRow toggle:FXKeyDownloadStory],
        ]],
        [FXSection header:FXL(@"Section.Feed") footer:nil rows:@[
            [FXRow toggle:FXKeyHideComposer],
            [FXRow toggle:FXKeyHideStoriesTray],
            [FXRow toggle:FXKeyLikeConfirm],
            [FXRow toggle:FXKeyStickerSuggest],
            [FXRow toggle:FXKeyStickerAnyBox],
            [FXRow toggle:FXKeyAutoClearCache],
            [FXRow action:@"ClearCache" block:^(UITableViewCell *cell) {
                unsigned long long n = FXClearCache();
                FXToast([NSString stringWithFormat:FXL(@"CacheCleared"), [NSByteCountFormatter stringFromByteCount:(long long)n countStyle:NSByteCountFormatterCountStyleFile]]);
            }],
        ]],
        [FXSection header:FXL(@"Section.Advanced") footer:FXL(@"Advanced.Footer") rows:@[
            [FXRow toggle:FXKeySideloadFix],
            [FXRow toggle:FXKeyNetGuard],
            [FXRow action:@"SeenPatterns" block:^(UITableViewCell *cell) { [weakSelf editPatterns]; }],
            [FXRow toggle:FXKeyNetLogger],
            [FXRow toggle:FXKeyLogTaps],
            [FXRow action:@"HookStatus" block:^(UITableViewCell *cell) {
                [weakSelf.navigationController pushViewController:[FXHookStatusViewController new] animated:YES];
            }],
            [FXRow action:@"ScanClasses" block:^(UITableViewCell *cell) { [weakSelf scan:cell]; }],
            [FXRow action:@"ImportHooks" block:^(UITableViewCell *cell) { [weakSelf importHooks]; }],
            [FXRow action:@"ExportLogs" block:^(UITableViewCell *cell) { [weakSelf shareFiles:@[FXLogPath()] from:cell]; }],
            ({
                FXRow *r = [FXRow action:@"ResetPrefs" block:^(UITableViewCell *cell) {
                    FXResetPrefs();
                    [weakSelf.tableView reloadData];
                    FXToast(FXL(@"Restart"));
                }];
                r.destructive = YES;
                r;
            }),
        ]],
    ];
}

#pragma mark Actions

- (void)editPatterns {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:FXL(@"SeenPatterns") message:FXL(@"SeenPatterns.Msg") preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = FXPrefString(FXKeySeenPatterns);
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [ac addAction:[UIAlertAction actionWithTitle:FXL(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:FXL(@"OK") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        FXSetPrefString(FXKeySeenPatterns, ac.textFields.firstObject.text ?: @"");
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)importHooks {
    NSString *json = UIPasteboard.generalPasteboard.string;
    NSError *err;
    id arr = json ? [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:&err] : nil;
    if (![arr isKindOfClass:[NSArray class]] || [arr count] == 0) {
        FXAlert(FXL(@"Error"), FXL(@"ImportHooks.Bad"));
        return;
    }
    // Gộp với hook đã nhập trước đó, áp dụng ngay cho phần mới.
    NSMutableArray *all = [NSMutableArray array];
    NSString *old = FXPrefString(FXKeyCustomHooks);
    id oldArr = old.length ? [NSJSONSerialization JSONObjectWithData:[old dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil] : nil;
    if ([oldArr isKindOfClass:[NSArray class]]) [all addObjectsFromArray:oldArr];
    [all addObjectsFromArray:arr];
    NSData *merged = [NSJSONSerialization dataWithJSONObject:all options:0 error:nil];
    FXSetPrefString(FXKeyCustomHooks, [[NSString alloc] initWithData:merged encoding:NSUTF8StringEncoding]);
    NSUInteger n = FXHookEngineRegisterJSON(json, nil);
    FXAlert(FXL(@"ImportHooks"), [NSString stringWithFormat:FXL(@"ImportHooks.OK"), (unsigned long)n]);
}

- (void)scan:(UITableViewCell *)cell {
    FXProgressHUD *hud = [FXProgressHUD show];
    [hud setText:FXL(@"Scanning")];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *report = FXScanClasses();
        NSString *path = [FXSupportDirectory() stringByAppendingPathComponent:@"scan.txt"];
        [report writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
        dispatch_async(dispatch_get_main_queue(), ^{
            [hud dismiss];
            [self shareFiles:@[path] from:cell];
        });
    });
}

- (void)shareFiles:(NSArray<NSString *> *)paths from:(UIView *)source {
    NSMutableArray *urls = [NSMutableArray array];
    for (NSString *p in paths) {
        if ([[NSFileManager defaultManager] fileExistsAtPath:p]) [urls addObject:[NSURL fileURLWithPath:p]];
    }
    if (!urls.count) {
        FXToast(FXL(@"NoMedia"));
        return;
    }
    UIActivityViewController *avc = [[UIActivityViewController alloc] initWithActivityItems:urls applicationActivities:nil];
    avc.popoverPresentationController.sourceView = source;
    avc.popoverPresentationController.sourceRect = source.bounds;
    [self presentViewController:avc animated:YES completion:nil];
}

#pragma mark Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return _sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _sections[section].rows.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return _sections[section].header;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return _sections[section].footer;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    FXRow *row = _sections[indexPath.section].rows[indexPath.row];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.textLabel.text = row.title;
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.text = row.subtitle;
    cell.detailTextLabel.numberOfLines = 0;
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    if (row.key) {
        UISwitch *sw = [UISwitch new];
        sw.on = FXPrefBool(row.key);
        sw.accessibilityIdentifier = row.key;
        [sw addTarget:self action:@selector(toggled:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else {
        cell.textLabel.textColor = row.destructive ? UIColor.systemRedColor : self.view.tintColor;
    }
    return cell;
}

- (void)toggled:(UISwitch *)sw {
    FXSetPrefBool(sw.accessibilityIdentifier, sw.on);
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    FXRow *row = _sections[indexPath.section].rows[indexPath.row];
    if (row.action) row.action([tableView cellForRowAtIndexPath:indexPath]);
}
@end

#pragma mark - Hook status

@implementation FXHookStatusViewController {
    NSArray<FXHookRecord *> *_records;
}

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = FXL(@"HookStatus");
    _records = FXHookRecords();
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction target:self action:@selector(copyAll)];
}

static NSString *FXStateText(FXHookState s) {
    switch (s) {
        case FXHookStateInstalled: return @"OK";
        case FXHookStatePending: return @"pending";
        case FXHookStateMissingClass: return @"no class";
        case FXHookStateMissingMethod: return @"no method";
        case FXHookStateUnsupported: return @"unsupported";
    }
    return @"?";
}

- (void)copyAll {
    NSMutableString *s = [NSMutableString string];
    for (FXHookRecord *r in _records) {
        [s appendFormat:@"[%@] %@ %@ %@ (%@)\n", FXStateText(r.state), r.feature, r.className, r.selectorName, r.kind];
    }
    UIPasteboard.generalPasteboard.string = s;
    FXToast(@"Copied");
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _records.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    FXHookRecord *r = _records[indexPath.row];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    BOOL ok = r.state == FXHookStateInstalled;
    cell.imageView.image = [UIImage systemImageNamed:ok ? @"checkmark.circle.fill" : @"xmark.octagon.fill"];
    cell.imageView.tintColor = ok ? UIColor.systemGreenColor : UIColor.systemRedColor;
    cell.textLabel.text = [NSString stringWithFormat:@"%@ %@", r.className, r.selectorName];
    cell.textLabel.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@ · %@", r.feature, r.kind, FXStateText(r.state)];
    cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}
@end
