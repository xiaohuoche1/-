#import "WeatherManager.h"

@interface WeatherManager () <CLLocationManagerDelegate>
@property (nonatomic, strong) CLLocationManager *locationManager;
@property (nonatomic, copy)   WCWeatherCompletion pendingCompletion;
@end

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

- (instancetype)init {
    self = [super init];
    if (self) {
        _locationManager = [[CLLocationManager alloc] init];
        _locationManager.delegate = self;
        _locationManager.desiredAccuracy = kCLLocationAccuracyThreeKilometers;
    }
    return self;
}

- (void)requestLocationAndWeather:(WCWeatherCompletion)completion {
    self.pendingCompletion = completion;

    CLAuthorizationStatus status = [CLLocationManager authorizationStatus];
    if (status == kCLAuthorizationStatusNotDetermined) {
        [self.locationManager requestWhenInUseAuthorization];
    }
    if (status == kCLAuthorizationStatusDenied || status == kCLAuthorizationStatusRestricted) {
        [self finishWithError:@"定位权限被拒绝"];
        return;
    }
    [self.locationManager requestLocation];
}

#pragma mark - CLLocationManagerDelegate

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    CLLocation *loc = locations.lastObject;
    if (!loc) { [self finishWithError:@"无法获取定位"]; return; }
    [self fetchSystemWeatherForLocation:loc completion:self.pendingCompletion];
}

- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
    [self finishWithError:error.localizedDescription ?: @"定位失败"];
}

#pragma mark - 系统天气取数

/// 说明：iOS 没有公开的系统天气 API。越狱插件通常走私有 Weather.framework，
/// 但私有类/方法随系统版本变化较大。这里用运行时调用做骨架：
///  - 先按目标设备 iOS 版本核对 Weather.framework 实际可用的类与方法；
///  - 取到数据后填充 WCCurrentCondition；取不到则回调 error，界面显示占位。
/// 若你改用 WeatherKit，需在 entitlements 中开启 com.apple.developer.weatherkit，
/// 并在该方法内替换为 WeatherKit 的异步请求。
- (void)fetchSystemWeatherForLocation:(CLLocation *)location completion:(WCWeatherCompletion)completion {

    // TODO(按 iOS 版本对接): 示例骨架 ——
    // Class wfLocation = NSClassFromString(@"WFLocation");
    // Class wfService  = NSClassFromString(@"WFWeatherService");
    // 私有接口在不同版本可能是 WFTodayConditions / WFCurrentConditions 等。

    // 占位：真实环境下应在此发起天气请求，成功后构造 condition。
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

- (void)finishWithError:(NSString *)message {
    NSError *error = [NSError errorWithDomain:@"WeatherClock" code:-1
                                      userInfo:@{NSLocalizedDescriptionKey: message}];
    WCWeatherCompletion cb = self.pendingCompletion;
    self.pendingCompletion = nil;
    dispatch_async(dispatch_get_main_queue(), ^{ if (cb) cb(nil, error); });
}

@end
