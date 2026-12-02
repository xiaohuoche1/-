#import <Foundation/Foundation.h>

/// 读取已连接 AirPods 电量（左右耳 + 充电盒）
@interface AirPodsBattery : NSObject

/// 汇总文案，如「AirPods 100% · 盒 65%」；未连接或读不到返回 nil
+ (NSString *)summaryText;

/// 诊断摘要：读不到电量时用来在卡片上显示设备/字段概况，便于定位
+ (NSString *)debugSummary;

@end
