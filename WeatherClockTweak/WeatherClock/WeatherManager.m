#import "WeatherManager.h"
#import "WeatherClockPrefs.h"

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
    // 城市名读取设置里手动填写的内容；未填写则显示“定位中”。
    WCCurrentCondition *condition = [[WCCurrentCondition alloc] init];
    NSString *city = [WCPPrefs stringForKey:kWCCityName default:@""];
    condition.locationName = city.length ? city : @"定位中";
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
