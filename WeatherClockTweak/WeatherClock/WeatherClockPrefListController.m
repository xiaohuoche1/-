#import "WeatherClockPrefListController.h"
#import "WeatherClockPrefs.h"

@implementation WeatherClockPrefListController

- (id)specifiers {
    if (_specifiers == nil) {
        _specifiers = [[self loadSpecifiersFromPlistName:@"Root" target:self] retain];
    }
    return _specifiers;
}

/// 城市名称：读取（PSEditTextCell 自动调用）
- (NSString *)WCCityName {
    return [WCPPrefs stringForKey:kWCCityName default:@""];
}

/// 城市名称：写入（PSEditTextCell 自动调用）
- (void)setWCCityName:(NSString *)value {
    [WCPPrefs setString:value ?: @"" forKey:kWCCityName];
}

- (void)viewDidLoad {
    [super viewDidLoad];
}

@end
