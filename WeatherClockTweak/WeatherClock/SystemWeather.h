#import <Foundation/Foundation.h>

@class WCCurrentCondition;

NS_ASSUME_NONNULL_BEGIN

/// 实验功能：尝试从系统自带「天气」的数据里取当前温度与天气现象。
/// 走的是「读本机已有的天气缓存 + 系统框架」这条路，不联网、不需要 Apple 账号；
/// 任何一步失败都返回 nil，调用方回退到原来的网络接口，卡片显示不受影响。
@interface WCSystemWeather : NSObject

/// 异步探测，结果回调在主线程；没有可用数据时 cond 为 nil
+ (void)fetchForCity:(NSString *)city completion:(void (^_Nullable)(WCCurrentCondition * _Nullable cond))completion;

/// 诊断日志（最近几轮探测的目录列表与结论），设置页「复制系统天气诊断」读它
+ (NSString *)diagnosticLog;

@end

NS_ASSUME_NONNULL_END
