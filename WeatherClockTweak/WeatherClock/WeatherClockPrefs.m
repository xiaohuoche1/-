#import "WeatherClockPrefs.h"

NSString *const kWCPreferenceSuite = @"com.doubao.weatherclock";
NSString *const kWCShowSeconds      = @"WCShowSeconds";
NSString *const kWCShowWeather      = @"WCShowWeather";
NSString *const kWCShowForecast     = @"WCShowForecast";
NSString *const kWCForecastDays     = @"WCForecastDays";
NSString *const kWCShowSpeed        = @"WCShowSpeed";
NSString *const kWCShowUptime       = @"WCShowUptime";
NSString *const kWCShowPower        = @"WCShowPower";
NSString *const kWCShowBattery      = @"WCShowBattery";
NSString *const kWCCityName         = @"WCCityName";
NSString *const kWCWeatherCity      = @"WCWeatherCity";
NSString *const kWCCustomColor      = @"WCCustomColor";
NSString *const kWCCardBgColor      = @"WCCardBgColor";
NSString *const kWCCardTextColor    = @"WCCardTextColor";

@implementation WCPPrefs

+ (NSUserDefaults *)defaults {
    return [[NSUserDefaults alloc] initWithSuiteName:kWCPreferenceSuite];
}

+ (BOOL)boolForKey:(NSString *)key default:(BOOL)def {
    NSNumber *n = [[self defaults] objectForKey:key];
    return n ? n.boolValue : def;
}

+ (NSInteger)integerForKey:(NSString *)key default:(NSInteger)def {
    NSNumber *n = [[self defaults] objectForKey:key];
    return n ? n.integerValue : def;
}

+ (NSString *)stringForKey:(NSString *)key default:(NSString *)def {
    NSString *s = [[self defaults] stringForKey:key];
    return s.length ? s : def;
}

+ (void)setBool:(BOOL)value forKey:(NSString *)key {
    [[self defaults] setBool:value forKey:key];
}

+ (void)setInteger:(NSInteger)value forKey:(NSString *)key {
    [[self defaults] setInteger:value forKey:key];
}

+ (void)setString:(NSString *)value forKey:(NSString *)key {
    [[self defaults] setObject:value ?: @"" forKey:key];
}

@end
