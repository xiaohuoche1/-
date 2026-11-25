#import "WeatherManager.h"

@implementation WCDayForecast
@end

@implementation WCCurrentCondition
@end

@implementation WeatherManager

+ (instancetype)shared {
    static WeatherManager *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (void)requestLocationAndWeather:(WCWeatherCompletion)completion {
    // 占位骨架：暂不接定位 / 私有 Weather.framework / WeatherKit。
    // 返回占位条件，界面显示“定位中 / -- / 0°”。
    WCCurrentCondition *condition = [[WCCurrentCondition alloc] init];
    condition.locationName = @"定位中";
    condition.conditionText = @"--";
    condition.tempC = 0;
    condition.lowC = 0;
    condition.highC = 0;
    condition.aqi = 0;
    condition.aqiLevel = @"--";
    condition.forecasts = @[];

    dispatch_async(dispatch_get_main_queue(), ^{
        if (completion) completion(condition, nil);
    });
}

@end
