#import <Foundation/Foundation.h>

/// Các bộ nhận diện dựa trên thuộc tính model của Facebook (chỉ gọi getter an toàn).
FOUNDATION_EXPORT BOOL FXLooksLikeAd(id obj);
FOUNDATION_EXPORT BOOL FXLooksLikePYMK(id obj);
FOUNDATION_EXPORT BOOL FXLooksLikeSuggested(id obj);
FOUNDATION_EXPORT BOOL FXLooksLikeReelsUnit(id obj);
/// Áp dụng các bộ lọc trên theo pref đang bật.
FOUNDATION_EXPORT BOOL FXShouldDropFeedObject(id obj);
