#import "WeatherManager.h"
#import "WeatherClockPrefs.h"
#import <CoreLocation/CoreLocation.h>
#import <math.h>

/// 天气结果缓存有效期（秒）
static const NSTimeInterval WCCacheTTL = 600;
/// 定位等待超时（秒），超时回退手动城市
static const NSTimeInterval WCLocateTimeout = 8;

@interface WeatherManager () <CLLocationManagerDelegate>
@property (nonatomic, copy)   WCWeatherCompletion pending;
@property (nonatomic, strong, nullable) WCCurrentCondition *cached;
@property (nonatomic, assign) NSTimeInterval cachedAt;
@property (nonatomic, strong) CLLocationManager *locMgr;
@property (nonatomic, strong) NSTimer *locateTimer;
@property (nonatomic, copy)   NSString *fallbackCity;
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

#pragma mark - 对外入口

- (void)requestLocationAndWeather:(WCWeatherCompletion)completion {
    self.pending = completion;

    NSString *city = [[WCPPrefs stringForKey:kWCWeatherCity default:@""]
                      stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    self.fallbackCity = city;

    // 缓存有效期内直接复用
    if (self.cached && ([[NSDate date] timeIntervalSince1970] - self.cachedAt) < WCCacheTTL) {
        [self finish:self.cached error:nil];
        return;
    }

    // 既没授权定位、又没填手动城市：返回空占位
    if (city.length == 0 && ![self locationAuthorized]) {
        [self finish:[self placeholderWithCity:@""] error:nil];
        return;
    }

    if ([self locationAuthorized]) {
        [self startLocation];
    } else {
        // 未授权：尝试请求一次授权，本次先用手动城市回退
        [self ensureLocMgr];
        if ([self.locMgr respondsToSelector:@selector(requestWhenInUseAuthorization)]) {
            [self.locMgr requestWhenInUseAuthorization];
        }
        if (city.length) {
            [self geocodeCity:city];
        } else {
            [self finish:[self placeholderWithCity:@""] error:nil];
        }
    }
}

#pragma mark - 定位

- (BOOL)locationAuthorized {
    CLAuthorizationStatus st = [CLLocationManager authorizationStatus];
    return (st == kCLAuthorizationStatusAuthorizedWhenInUse ||
            st == kCLAuthorizationStatusAuthorizedAlways);
}

- (void)ensureLocMgr {
    if (!self.locMgr) {
        self.locMgr = [[CLLocationManager alloc] init];
        self.locMgr.delegate = self;
        self.locMgr.desiredAccuracy = kCLLocationAccuracyThreeKilometers;
    }
}

- (void)startLocation {
    [self ensureLocMgr];
    [self.locMgr startUpdatingLocation];
    __weak typeof(self) weakSelf = self;
    self.locateTimer = [NSTimer scheduledTimerWithTimeInterval:WCLocateTimeout repeats:NO
        block:^(NSTimer * _Nonnull t) {
        __strong typeof(weakSelf) s = weakSelf;
        if (!s) return;
        [s.locMgr stopUpdatingLocation];
        if (s.fallbackCity.length) {
            [s geocodeCity:s.fallbackCity];
        } else {
            [s finish:[s placeholderWithCity:@""] error:nil];
        }
    }];
}

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    CLLocation *loc = locations.lastObject;
    if (!loc) return;
    [self.locateTimer invalidate]; self.locateTimer = nil;
    [manager stopUpdatingLocation];
    [self forecastLat:loc.coordinate.latitude lon:loc.coordinate.longitude name:self.fallbackCity];
}

- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
    [self.locateTimer invalidate]; self.locateTimer = nil;
    [manager stopUpdatingLocation];
    if (self.fallbackCity.length) {
        [self geocodeCity:self.fallbackCity];
    } else {
        [self finish:[self placeholderWithCity:@""] error:nil];
    }
}

#pragma mark - 城市名 → 经纬度（open-meteo 地理编码）

- (void)geocodeCity:(NSString *)city {
    NSString *enc = [city stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:
        @"https://geocoding-api.open-meteo.com/v1/search?name=%@&count=1&language=zh&format=json", enc]];
    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithURL:url
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        double lat = 0, lon = 0;
        NSString *name = city;
        @try {
            if (data) {
                NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                NSArray *results = json[@"results"];
                if ([results isKindOfClass:[NSArray class]] && results.count) {
                    NSDictionary *first = results[0];
                    lat = [first[@"latitude"] doubleValue];
                    lon = [first[@"longitude"] doubleValue];
                    if ([first[@"name"] isKindOfClass:[NSString class]]) name = first[@"name"];
                }
            }
        } @catch (NSException *e) { }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (lat == 0 && lon == 0) {
                [self finish:[self placeholderWithCity:city] error:nil];
            } else {
                [self forecastLat:lat lon:lon name:name];
            }
        });
    }];
    [t resume];
}

#pragma mark - 经纬度 → 天气（open-meteo 预报）

- (void)forecastLat:(double)lat lon:(double)lon name:(NSString *)name {
    NSString *url = [NSString stringWithFormat:
        @"https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f"
        @"&current=temperature_2m,apparent_temperature,weather_code,relative_humidity_2m,wind_speed_10m"
        @"&daily=weather_code,temperature_2m_max,temperature_2m_min"
        @"&timezone=auto&forecast_days=3", lat, lon];
    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithURL:[NSURL URLWithString:url]
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        WCCurrentCondition *cond = [self placeholderWithCity:name];
        @try {
            if (data) {
                NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                NSDictionary *cur = json[@"current"];
                NSDictionary *daily = json[@"daily"];
                if ([cur isKindOfClass:[NSDictionary class]]) {
                    cond.tempC      = [self roundNum:cur[@"temperature_2m"]];
                    cond.feelsLikeC = [self roundNum:cur[@"apparent_temperature"]];
                    NSNumber *code = cur[@"weather_code"];
                    if (code) cond.conditionText = [self conditionTextForWMO:code.integerValue];
                }
                if ([daily isKindOfClass:[NSDictionary class]]) {
                    NSArray *times  = daily[@"time"];
                    NSArray *codes  = daily[@"weather_code"];
                    NSArray *highs  = daily[@"temperature_2m_max"];
                    NSArray *lows   = daily[@"temperature_2m_min"];
                    NSMutableArray<WCDayForecast *> *days = [NSMutableArray array];
                    NSInteger n = MIN(MIN(times.count, codes.count), MIN(highs.count, lows.count));
                    for (NSInteger i = 0; i < n && days.count < 3; i++) {
                        WCDayForecast *day = [[WCDayForecast alloc] init];
                        day.weekday = [self weekdayForISODate:times[i]];
                        day.conditionText = [self conditionTextForWMO:[codes[i] integerValue]];
                        day.iconName = [self iconNameForText:day.conditionText];
                        day.highC = [self roundNum:highs[i]];
                        day.lowC  = [self roundNum:lows[i]];
                        [days addObject:day];
                    }
                    cond.forecasts = days;
                    if (days.count) {
                        cond.lowC = days[0].lowC;
                        cond.highC = days[0].highC;
                    }
                    cond.dressTip = [self dressTipForLow:cond.lowC condition:cond.conditionText];
                }
            }
        } @catch (NSException *e) { }
        self.cached = cond;
        self.cachedAt = [[NSDate date] timeIntervalSince1970];
        dispatch_async(dispatch_get_main_queue(), ^{ [self finish:cond error:nil]; });
    }];
    [t resume];
}

#pragma mark - 占位

- (WCCurrentCondition *)placeholderWithCity:(NSString *)city {
    WCCurrentCondition *c = [[WCCurrentCondition alloc] init];
    c.locationName = city ?: @"";
    c.conditionText = @"--";
    c.tempC = 0;
    c.feelsLikeC = 0;
    c.lowC = 0;
    c.highC = 0;
    c.aqi = 0;
    c.aqiLevel = @"--";
    c.windText = @"";
    c.dressTip = @"";
    c.forecasts = @[];
    return c;
}

#pragma mark - 解析与映射

- (NSInteger)roundNum:(id)v {
    if (!v) return 0;
    return (NSInteger)round([v doubleValue]);
}

/// ISO 日期(2026-11-28) → 星期文字(周六)
- (NSString *)weekdayForISODate:(id)dateObj {
    NSString *s = [dateObj isKindOfClass:[NSString class]] ? dateObj : @"";
    NSDateFormatter *in = [[NSDateFormatter alloc] init];
    in.dateFormat = @"yyyy-MM-dd";
    in.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
    NSDate *d = [in dateFromString:s];
    if (!d) return s;
    NSDateFormatter *out = [[NSDateFormatter alloc] init];
    out.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"zh_CN"];
    out.dateFormat = @"EEE";
    return [out stringFromDate:d];
}

- (NSString *)conditionTextForWMO:(NSInteger)code {
    switch (code) {
        case 0:  return @"晴";
        case 1:  return @"晴间多云";
        case 2:  return @"局部多云";
        case 3:  return @"阴";
        case 45: case 48: return @"雾";
        case 51: case 53: case 55: return @"毛毛雨";
        case 56: case 57: return @"冻雨";
        case 61: return @"小雨";
        case 63: return @"中雨";
        case 65: return @"大雨";
        case 71: return @"小雪";
        case 73: return @"中雪";
        case 75: return @"大雪";
        case 77: return @"阵雪";
        case 80: case 81: case 82: return @"阵雨";
        case 85: case 86: return @"阵雪";
        case 95: case 96: case 99: return @"雷阵雨";
        default: return @"--";
    }
}

- (NSString *)iconNameForText:(NSString *)text {
    if ([text containsString:@"雪"])  return @"snow";
    if ([text containsString:@"雷"])  return @"thunder";
    if ([text containsString:@"雨"])  return @"rain";
    if ([text containsString:@"雾"])  return @"fog";
    if ([text containsString:@"阴"])  return @"cloudy";
    if ([text containsString:@"多云"]) return @"partlycloudy";
    return @"sunny";
}

/// 按今日最低温 + 天气现象生成本地穿衣提醒
- (NSString *)dressTipForLow:(NSInteger)low condition:(NSString *)cond {
    NSMutableArray *parts = [NSMutableArray array];
    NSString *main;
    if (low < 0)        main = @"羽绒服配保暖内衣，帽子围巾手套齐备";
    else if (low <= 4)  main = @"厚羽绒服或棉服，注意头颈保暖";
    else if (low <= 11) main = @"厚外套加毛衣/卫衣";
    else if (low <= 19) main = @"长袖外搭薄外套";
    else if (low <= 27) main = @"薄长袖或短袖，早晚添件外衣";
    else                main = @"短袖短裤，注意防晒补水";
    [parts addObject:main];

    if ([cond containsString:@"雨"]) [parts addObject:@"出门带伞"];
    if ([cond containsString:@"雪"]) [parts addObject:@"路滑慢行注意防滑"];
    if ([cond containsString:@"晴"]) [parts addObject:@"注意防晒"];
    return [parts componentsJoinedByString:@"，"];
}

#pragma mark - 收尾

- (void)finish:(WCCurrentCondition *)cond error:(NSError *)error {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.pending) self.pending(cond, error);
    });
}

@end
