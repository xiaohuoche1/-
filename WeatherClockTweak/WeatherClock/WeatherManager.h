#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 单日预报
@interface WCDayForecast : NSObject
@property (nonatomic, copy) NSString *weekday;     // 周三 / 周四 ...
@property (nonatomic, copy) NSString *iconName;    // sunny / partlycloudy / cloudy
@property (nonatomic, assign) NSInteger lowC;
@property (nonatomic, assign) NSInteger highC;
@end

/// 当前天气
@interface WCCurrentCondition : NSObject
@property (nonatomic, copy)   NSString *locationName;
@property (nonatomic, copy)   NSString *conditionText;
@property (nonatomic, assign) NSInteger tempC;
@property (nonatomic, assign) NSInteger lowC;
@property (nonatomic, assign) NSInteger highC;
@property (nonatomic, assign) NSInteger aqi;
@property (nonatomic, copy)   NSString *aqiLevel; // 空气优 / 良 ...
@property (nonatomic, copy)   NSArray<WCDayForecast *> *forecasts;
@end

typedef void (^WCWeatherCompletion)(WCCurrentCondition * _Nullable condition, NSError * _Nullable error);

@interface WeatherManager : NSObject

+ (instancetype)shared;
/// 取系统天气（当前为占位骨架，直接回调占位条件）；完成回调回主线程
- (void)requestLocationAndWeather:(WCWeatherCompletion)completion;

@end

NS_ASSUME_NONNULL_END
