#import "FXFeedFilter.h"
#import "FXCompat.h"
#import "FXPrefs.h"

static NSString *FXStringProp(id obj, NSArray<NSString *> *names) {
    for (NSString *n in names) {
        id v = FXSafeObject(obj, n);
        if ([v isKindOfClass:[NSString class]] && [v length]) return v;
    }
    return nil;
}

static NSString *FXTypeName(id obj) {
    return FXStringProp(obj, @[@"typeName", @"__typename", @"graphQLTypeName", @"typename", @"unitType"]);
}

static NSString *FXCategory(id obj) {
    return [FXStringProp(obj, @[@"category", @"storyCategory", @"feedUnitCategory"]) uppercaseString];
}

static BOOL FXContainsAny(NSString *s, NSArray<NSString *> *needles) {
    if (!s) return NO;
    for (NSString *n in needles) {
        if ([s rangeOfString:n options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    }
    return NO;
}

BOOL FXLooksLikeAd(id obj) {
    if (!obj) return NO;
    BOOL b = NO;
    for (NSString *sel in @[@"isSponsored", @"isAd", @"isSponsoredAd", @"isAdStory"]) {
        if (FXSafeBool(obj, sel, &b) && b) return YES;
    }
    for (NSString *path in @[@"sponsoredData", @"adData", @"sponsoredInfo", @"adInfo"]) {
        if (FXSafeObject(obj, path)) return YES;
    }
    NSString *cat = FXCategory(obj);
    if ([cat isEqualToString:@"SPONSORED"] || [cat isEqualToString:@"AD"] || FXContainsAny(cat, @[@"SPONSOR", @"PROMOTED"])) {
        return YES;
    }
    return FXContainsAny(FXTypeName(obj), @[@"Sponsored", @"AdStory", @"FeedAd", @"InstreamAd", @"StoryAd", @"ReelsAd"]);
}

BOOL FXLooksLikePYMK(id obj) {
    if (!obj) return NO;
    return FXContainsAny(FXTypeName(obj), @[@"PeopleYouMayKnow", @"PYMK", @"FriendSuggestion"]) ||
           FXContainsAny(FXCategory(obj), @[@"PYMK", @"PEOPLE_YOU_MAY_KNOW"]);
}

BOOL FXLooksLikeSuggested(id obj) {
    if (!obj) return NO;
    return FXContainsAny(FXCategory(obj), @[@"SUGGEST", @"RECOMMEND", @"ENGAGEMENT"]) ||
           FXContainsAny(FXTypeName(obj), @[@"Suggested", @"Recommended"]);
}

BOOL FXLooksLikeReelsUnit(id obj) {
    if (!obj) return NO;
    NSString *t = FXTypeName(obj);
    return (FXContainsAny(t, @[@"Reels", @"Shorts"]) && FXContainsAny(t, @[@"Unit", @"Carousel", @"Tray", @"Chaining"])) ||
           FXContainsAny(FXCategory(obj), @[@"REELS"]);
}

BOOL FXShouldDropFeedObject(id obj) {
    if (FXPrefBool(FXKeyNoAds) && FXLooksLikeAd(obj)) return YES;
    if (FXPrefBool(FXKeyNoPYMK) && FXLooksLikePYMK(obj)) return YES;
    if (FXPrefBool(FXKeyNoSuggested) && FXLooksLikeSuggested(obj)) return YES;
    if (FXPrefBool(FXKeyNoReelsCarousel) && FXLooksLikeReelsUnit(obj)) return YES;
    return NO;
}
