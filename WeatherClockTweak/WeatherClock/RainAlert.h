#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 未来一小时降雨提醒（Open-Meteo 免费接口，不需要 key）
@interface WCRainAlert : NSObject

/// 查询未来一小时是否下雨
/// 回调：0 = 正在下；>0 = 还有多少分钟开始下；-1 = 一小时内有雨的概率很低 / 查询失败
+ (void)requestForCity:(NSString *)city completion:(void (^)(NSInteger minutesUntilRain))completion;

@end

NS_ASSUME_NONNULL_END
