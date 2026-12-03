#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 当前正在播放（通过私有 MediaRemote 读取）
@interface WCNowPlayingItem : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *album;
/// 正在播放的 App bundle id（如 com.tencent.qqmusic），拿不到为空
@property (nonatomic, copy) NSString *bundleId;
@property (nonatomic, strong, nullable) UIImage *artwork;
@property (nonatomic, assign) double duration;
@property (nonatomic, assign) double elapsed;
@property (nonatomic, assign) BOOL playing;
@end

@interface WCNowPlaying : NSObject

+ (instancetype)shared;

/// 拉一次当前播放信息（异步，回调在主线程）；无播放时 item 为 nil
- (void)fetch:(void (^)(WCNowPlayingItem *_Nullable item))completion;

@end

NS_ASSUME_NONNULL_END
