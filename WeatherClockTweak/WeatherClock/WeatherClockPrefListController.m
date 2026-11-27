#import "WeatherClockPrefListController.h"

/// 与主 dylib 同一套偏好 suite（不引用主 dylib 里的 WCPPrefs 类，避免 bundle 载入时符号缺失）
static NSString *const kWCSuiteName = @"com.doubao.weatherclock";
static NSString *const kWCCityKey   = @"WCCityName";
static NSString *const kWCWeatherCityKey = @"WCWeatherCity";
static NSString *const kWCCardBgKey = @"WCCardBgColor";
static NSString *const kWCCardTextKey = @"WCCardTextColor";

@implementation WeatherClockPrefListController

- (id)specifiers {
    if (_specifiers == nil) {
        _specifiers = [[self loadSpecifiersFromPlistName:@"Root" target:self] retain];
    }
    return _specifiers;
}

/// 城市名称：读取（PSEditTextCell 自动调用）
- (NSString *)WCCityName {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    NSString *s = [d stringForKey:kWCCityKey];
    return s.length ? s : @"";
}

/// 城市名称：写入（PSEditTextCell 自动调用）
- (void)setWCCityName:(NSString *)value {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d setObject:value ?: @"" forKey:kWCCityKey];
}

/// 天气城市：读取
- (NSString *)WCWeatherCity {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    NSString *s = [d stringForKey:kWCWeatherCityKey];
    return s.length ? s : @"";
}

/// 天气城市：写入
- (void)setWCWeatherCity:(NSString *)value {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d setObject:value ?: @"" forKey:kWCWeatherCityKey];
}

/// 卡片背景色：读取
- (NSString *)WCCardBgColor {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    NSString *s = [d stringForKey:kWCCardBgKey];
    return s.length ? s : @"";
}

/// 卡片背景色：写入
- (void)setWCCardBgColor:(NSString *)value {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d setObject:value ?: @"" forKey:kWCCardBgKey];
}

/// 字体颜色：读取
- (NSString *)WCCardTextColor {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    NSString *s = [d stringForKey:kWCCardTextKey];
    return s.length ? s : @"";
}

/// 字体颜色：写入
- (void)setWCCardTextColor:(NSString *)value {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d setObject:value ?: @"" forKey:kWCCardTextKey];
}

- (void)viewDidLoad {
    [super viewDidLoad];
}

@end
