#import "WeatherManager.h"
#import "WeatherClockPrefs.h"
#import <math.h>

/// 天气结果缓存有效期（秒）
static const NSTimeInterval WCCacheTTL = 600;

@interface WeatherManager ()
@property (nonatomic, copy)   WCWeatherCompletion pending;
@property (nonatomic, strong, nullable) WCCurrentCondition *cached;
@property (nonatomic, assign) NSTimeInterval cachedAt;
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

    NSString *city = [[WCPPrefs stringForKey:kWCWeatherCity default:@""] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    // 没填天气城市：返回空占位，由视图决定隐藏整块
    if (city.length == 0) {
        WCCurrentCondition *empty = [[WCCurrentCondition alloc] init];
        empty.locationName = @"";
        empty.conditionText = @"--";
        empty.forecasts = @[];
        [self finish:empty error:nil];
        return;
    }

    // 缓存有效期内直接复用
    if (self.cached && ([[NSDate date] timeIntervalSince1970] - self.cachedAt) < WCCacheTTL) {
        [self finish:self.cached error:nil];
        return;
    }

    [self fetchCityCode:city completion:^(NSString * _Nullable code) {
        if (code.length == 0) {
            [self finish:[self placeholderWithCity:city] error:nil];
            return;
        }
        [self fetchWeatherCode:code city:city];
    }];
}

#pragma mark - 城市名 → 天气网城市码

- (void)fetchCityCode:(NSString *)city completion:(void (^)(NSString * _Nullable code))done {
    NSString *enc = [city stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"https://toy1.weather.com.cn/search?cityname=%@", enc]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    [req setValue:@"https://www.weather.com.cn/" forHTTPHeaderField:@"Referer"];
    req.timeoutInterval = 12;

    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSString *code = nil;
        @try {
            if (data) {
                NSString *jsonp = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
                if (jsonp.length) {
                    // JSONP 形如 ([{...}])，剥掉首尾括号再解析
                    NSMutableString *s = [jsonp mutableCopy];
                    [s replaceOccurrencesOfString:@"(" withString:@"" options:0 range:NSMakeRange(0, s.length)];
                    [s replaceOccurrencesOfString:@")" withString:@"" options:0 range:NSMakeRange(0, s.length)];
                    NSArray *arr = [NSJSONSerialization JSONObjectWithData:[s dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
                    if ([arr isKindOfClass:[NSArray class]] && arr.count) {
                        NSString *ref = [arr[0] isKindOfClass:[NSDictionary class]] ? arr[0][@"ref"] : nil;
                        if ([ref isKindOfClass:[NSString class]] && ref.length) {
                            code = [ref componentsSeparatedByString:@"~"].firstObject;
                        }
                    }
                }
            }
        } @catch (NSException *e) { }
        dispatch_async(dispatch_get_main_queue(), ^{ done(code); });
    }];
    [t resume];
}

#pragma mark - 城市码 → 天气

- (void)fetchWeatherCode:(NSString *)code city:(NSString *)city {
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"http://t.weather.itboy.net/api/weather/city/%@", code]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 12;

    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        WCCurrentCondition *cond = [self placeholderWithCity:city];
        @try {
            if (data) {
                NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                NSDictionary *d = json[@"data"];
                if ([d isKindOfClass:[NSDictionary class]]) {
                    // 当前温度
                    NSString *wendu = [d[@"wendu"] description];
                    cond.tempC = [self roundDouble:wendu.doubleValue];
                    cond.aqiLevel = [d[@"quality"] description].length ? d[@"quality"] : @"--";

                    NSArray *forecast = d[@"forecast"];
                    if ([forecast isKindOfClass:[NSArray class]] && forecast.count) {
                        NSDictionary *today = forecast[0];
                        cond.conditionText = [today[@"type"] description];
                        cond.lowC  = [self parseDegree:[today[@"low"] description]];
                        cond.highC = [self parseDegree:[today[@"high"] description]];
                        cond.windText = [NSString stringWithFormat:@"%@ %@",
                                         [today[@"fx"] description], [today[@"fl"] description]];
                        cond.aqi = [today[@"aqi"] integerValue];

                        // 未来两天预报：明天、后天
                        NSMutableArray<WCDayForecast *> *days = [NSMutableArray array];
                        for (NSInteger i = 1; i < forecast.count && days.count < 2; i++) {
                            NSDictionary *f = forecast[i];
                            WCDayForecast *day = [[WCDayForecast alloc] init];
                            day.weekday = [f[@"week"] description];
                            day.conditionText = [f[@"type"] description];
                            day.iconName = [self iconNameForText:day.conditionText];
                            day.lowC  = [self parseDegree:[f[@"low"] description]];
                            day.highC = [self parseDegree:[f[@"high"] description]];
                            [days addObject:day];
                        }
                        cond.forecasts = days;
                        cond.dressTip = [self dressTipForLow:cond.lowC condition:cond.conditionText];
                    }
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
    c.locationName = city;
    c.conditionText = @"--";
    c.tempC = 0;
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

/// 从 "低温 -5℃" 这样的文本里提取整数温度
- (NSInteger)parseDegree:(NSString *)text {
    if (!text.length) return 0;
    NSScanner *sc = [NSScanner scannerWithString:text];
    double v = 0;
    if ([sc scanDouble:&v]) return (NSInteger)round(v);
    return 0;
}

- (NSInteger)roundDouble:(double)v { return (NSInteger)round(v); }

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
