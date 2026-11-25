#import "WeatherManager.h"
#import "WeatherClockPrefs.h"
#import <math.h>

@interface WeatherManager ()
@property (nonatomic, copy) WCWeatherCompletion pending;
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

    NSString *city = [WCPPrefs stringForKey:kWCCityName default:@""];
    WCCurrentCondition *base = [[WCCurrentCondition alloc] init];
    base.locationName = city.length ? city : @"定位中";
    base.conditionText = @"--";
    base.tempC = 0;
    base.lowC = 0;
    base.highC = 0;
    base.aqi = 0;
    base.aqiLevel = @"--";
    base.forecasts = @[];

    if (!city.length) {
        [self finish:base error:nil];
        return;
    }

    [self geocodeCity:city completion:^(NSNumber *lat, NSNumber *lon, NSString *resolved) {
        if (!lat || !lon) {
            [self finish:base error:[NSError errorWithDomain:@"WeatherClock" code:1 userInfo:nil]];
            return;
        }
        base.locationName = resolved.length ? resolved : city;
        [self fetchWeatherLat:lat.doubleValue lon:lon.doubleValue into:base];
        [self fetchAQILat:lat.doubleValue lon:lon.doubleValue into:base];
    }];
}

#pragma mark - 地理编码

- (void)geocodeCity:(NSString *)city completion:(void (^)(NSNumber *lat, NSNumber *lon, NSString *name))done {
    NSString *enc = [city stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *url = [NSString stringWithFormat:@"https://geocoding-api.open-meteo.com/v1/search?name=%@&count=1&language=zh&format=json", enc];
    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithURL:[NSURL URLWithString:url]
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSNumber *lat = nil, *lon = nil;
        NSString *name = nil;
        @try {
            if (data) {
                NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                NSArray *results = json[@"results"];
                if ([results isKindOfClass:[NSArray class]] && results.count) {
                    NSDictionary *first = results[0];
                    lat = first[@"latitude"];
                    lon = first[@"longitude"];
                    name = first[@"name"];
                }
            }
        } @catch (NSException *e) { }
        dispatch_async(dispatch_get_main_queue(), ^{ done(lat, lon, name); });
    }];
    [t resume];
}

#pragma mark - 实时天气

- (void)fetchWeatherLat:(double)lat lon:(double)lon into:(WCCurrentCondition *)cond {
    NSString *url = [NSString stringWithFormat:
        @"https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f&current=temperature_2m,weather_code&daily=temperature_2m_max,temperature_2m_min&timezone=auto",
        lat, lon];
    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithURL:[NSURL URLWithString:url]
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        @try {
            if (data) {
                NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                NSDictionary *current = json[@"current"];
                NSDictionary *daily = json[@"daily"];
                if (current[@"temperature_2m"]) cond.tempC = round([current[@"temperature_2m"] doubleValue]);
                NSNumber *code = current[@"weather_code"];
                if (code) cond.conditionText = [self conditionTextForWMO:code.integerValue];
                if (daily[@"temperature_2m_max"]) cond.highC = round([daily[@"temperature_2m_max"][0] doubleValue]);
                if (daily[@"temperature_2m_min"]) cond.lowC = round([daily[@"temperature_2m_min"][0] doubleValue]);
            }
        } @catch (NSException *e) { }
        dispatch_async(dispatch_get_main_queue(), ^{ [self finish:cond error:nil]; });
    }];
    [t resume];
}

#pragma mark - 空气质量

- (void)fetchAQILat:(double)lat lon:(double)lon into:(WCCurrentCondition *)cond {
    NSString *url = [NSString stringWithFormat:
        @"https://air-quality-api.open-meteo.com/v1/air-quality?latitude=%.4f&longitude=%.4f&current=us_aqi",
        lat, lon];
    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithURL:[NSURL URLWithString:url]
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        @try {
            if (data) {
                NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                NSDictionary *current = json[@"current"];
                NSNumber *aqi = current[@"us_aqi"];
                if (aqi) {
                    cond.aqi = aqi.integerValue;
                    cond.aqiLevel = [self aqiLevelForUS:cond.aqi];
                }
            }
        } @catch (NSException *e) { }
        dispatch_async(dispatch_get_main_queue(), ^{ [self finish:cond error:nil]; });
    }];
    [t resume];
}

#pragma mark - 映射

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

- (NSString *)aqiLevelForUS:(NSInteger)aqi {
    if (aqi <= 50)  return @"优";
    if (aqi <= 100) return @"良";
    if (aqi <= 150) return @"轻度";
    if (aqi <= 200) return @"中度";
    if (aqi <= 300) return @"重度";
    return @"严重";
}

#pragma mark - 收尾

- (void)finish:(WCCurrentCondition *)cond error:(NSError *)error {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.pending) self.pending(cond, error);
    });
}

@end
