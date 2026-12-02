#import <Foundation/Foundation.h>

/// 读取已连接 AirPods 电量（左右耳 + 充电盒）
@interface AirPodsBattery : NSObject

/// 汇总文案，如「AirPods 100% · 盒 65%」；未连接或读不到返回 nil
+ (NSString *)summaryText;

@end
