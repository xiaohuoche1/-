#import "WeatherManager.h"
#import "WeatherClockPrefs.h"
#import <CoreLocation/CoreLocation.h>
#import <math.h>

/// 天气结果缓存有效期（秒）
static const NSTimeInterval WCCacheTTL = 600;

@interface WeatherManager () <CLLocationManagerDelegate>
@property (nonatomic, copy)   WCWeatherCompletion pending;
@property (nonatomic, strong, nullable) WCCurrentCondition *cached;
@property (nonatomic, copy)   NSString *cachedCity;
@property (nonatomic, assign) NSTimeInterval cachedAt;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *codeNames;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *codeProvinces;
@property (nonatomic, strong) CLLocationManager *locMgr;
@property (nonatomic, strong) WCCurrentCondition *streetCond;
@property (nonatomic, copy)   void (^streetOnce)(void);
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

    // 缓存有效期内、且对应同一城市才复用；改城市后丢弃旧缓存重新请求
    BOOL cacheHit = self.cached
        && ([[NSDate date] timeIntervalSince1970] - self.cachedAt) < WCCacheTTL
        && [self.cachedCity isEqualToString:city];
    if (cacheHit) {
        [self applyManualStreetIfNeeded:self.cached];
        [self finish:self.cached error:nil];
        [self refineStreetIfNeeded:self.cached];
        return;
    }

    if (city.length == 0) {
        [self finish:[self placeholderWithCity:@""] error:nil];
        return;
    }

    [self fetchCityCodes:city completion:^(NSArray<NSString *> *codes) {
        if (codes.count == 0) {
            [self finish:[self placeholderWithCity:city] error:nil];
            return;
        }
        [self fetchWeatherCodes:codes city:city];
    }];
}

#pragma mark - 城市名 → 天气网城市码候选

/// 去掉行政区划后缀（区/县/市/旗/盟/地区…），保留“州”等地名
- (NSString *)stripAdminSuffix:(NSString *)name {
    NSArray *suffixes = @[@"自治区", @"地区", @"盟", @"区", @"县", @"市", @"旗"];
    for (NSString *suf in suffixes) {
        if (name.length > suf.length && [name hasSuffix:suf]) {
            return [name substringToIndex:name.length - suf.length];
        }
    }
    return name;
}

#pragma mark - 地点名

/// 是否含中文字符（排除 shanxi、Shuozhou 这类拼音/英文名）
- (BOOL)isChineseText:(NSString *)text {
    if (text.length == 0) return NO;
    NSCharacterSet *cjk = [NSCharacterSet characterSetWithRange:NSMakeRange(0x4E00, 0x9FA5)];
    return [text rangeOfCharacterFromSet:cjk].location != NSNotFound;
}

/// 是否是区/县/旗这类区县级名称
- (BOOL)isDistrictLevel:(NSString *)name {
    NSSet *suffix = [NSSet setWithObjects:@"区", @"县", @"旗", @"自治县", @"自治旗", nil];
    for (NSString *suf in suffix) {
        if ([name hasSuffix:suf] && name.length > suf.length) return YES;
    }
    return NO;
}

/// 是否是街道/乡镇这类更细的名称
- (BOOL)isStreetLevel:(NSString *)name {
    NSSet *suffix = [NSSet setWithObjects:@"街道", @"镇", @"乡", @"社区", @"村", nil];
    for (NSString *suf in suffix) {
        if ([name hasSuffix:suf] && name.length > suf.length) return YES;
    }
    return NO;
}

/// 把 toy1 候选码展开：街道/区县码长度大于 9 时，额外取前 9 位地级市码
- (NSArray<NSString *> *)expandCandidates:(NSArray<NSString *> *)codes {
    NSMutableOrderedSet<NSString *> *set = [NSMutableOrderedSet orderedSet];
    for (NSString *code in codes) {
        if (![code isKindOfClass:[NSString class]] || code.length == 0) continue;
        [set addObject:code];
        if (code.length > 9) [set addObject:[code substringToIndex:9]];
    }
    return [set array];
}

/// 先按原名搜；为空再按去后缀名搜，返回去重保序的城市码列表
- (void)fetchCityCodes:(NSString *)city completion:(void (^)(NSArray<NSString *> *codes))done {
    [self queryToy1:city completion:^(NSArray<NSString *> *codes) {
        if (codes.count) { done(codes); return; }
        NSString *stripped = [self stripAdminSuffix:city];
        if (stripped.length && ![stripped isEqualToString:city]) {
            [self queryToy1:stripped completion:done];
        } else {
            done(@[]);
        }
    }];
}

/// 直接请求 toy1 城市搜索，解析 ref 首段城市码
- (void)queryToy1:(NSString *)name completion:(void (^)(NSArray<NSString *> *codes))done {
    NSString *enc = [name stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"https://toy1.weather.com.cn/search?cityname=%@", enc]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    [req setValue:@"https://www.weather.com.cn/" forHTTPHeaderField:@"Referer"];
    req.timeoutInterval = 12;

    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        NSArray<NSString *> *codes = @[];
        @try {
            if (data) {
                NSString *jsonp = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
                if (jsonp.length) {
                    NSMutableString *s = [jsonp mutableCopy];
                    [s replaceOccurrencesOfString:@"(" withString:@"" options:0 range:NSMakeRange(0, s.length)];
                    [s replaceOccurrencesOfString:@")" withString:@"" options:0 range:NSMakeRange(0, s.length)];
                    NSArray *arr = [NSJSONSerialization JSONObjectWithData:[s dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
                    if ([arr isKindOfClass:[NSArray class]] && arr.count) {
                        NSMutableOrderedSet<NSString *> *set = [NSMutableOrderedSet orderedSet];
                        for (id item in arr) {
                            if (![item isKindOfClass:[NSDictionary class]]) continue;
                            NSString *ref = item[@"ref"];
                            if ([ref isKindOfClass:[NSString class]] && ref.length) {
                                NSArray *parts = [ref componentsSeparatedByString:@"~"];
                                NSString *code = parts.count > 0 ? parts[0] : @"";
                                if (code.length) {
                                    [set addObject:code];
                                    // ref 字段顺序：码~省拼音~中文名~拼音~中文名~拼音~区号~邮编~简写~省中文
                                    NSString *nm = @"";
                                    for (NSInteger pi = 2; pi < (NSInteger)parts.count && nm.length == 0; pi++) {
                                        NSString *cand = [parts[pi] description];
                                        if ([self isChineseText:cand]) nm = cand;
                                    }
                                    if (nm.length) {
                                        if (!self.codeNames) self.codeNames = [NSMutableDictionary dictionary];
                                        self.codeNames[code] = nm;
                                    }
                                    NSString *prov = parts.count > 1 ? [parts.lastObject description] : @"";
                                    if ([self isChineseText:prov]) {
                                        if (!self.codeProvinces) self.codeProvinces = [NSMutableDictionary dictionary];
                                        self.codeProvinces[code] = prov;
                                    }
                                }
                            }
                        }
                        codes = [set array];
                    }
                }
            }
        } @catch (NSException *e) { }
        dispatch_async(dispatch_get_main_queue(), ^{ done(codes); });
    }];
    [t resume];
}

#pragma mark - 城市码 → 天气（逐个候选尝试）

- (void)fetchWeatherCodes:(NSArray<NSString *> *)codes city:(NSString *)city {
    NSMutableArray<NSString *> *mut = [NSMutableArray arrayWithArray:[self expandCandidates:codes]];
    [self tryNextCode:mut city:city];
}

- (void)tryNextCode:(NSMutableArray<NSString *> *)codes city:(NSString *)city {
    NSString *code = codes.firstObject;
    if (!code) {
        [self finish:[self placeholderWithCity:city] error:nil];
        return;
    }
    [codes removeObjectAtIndex:0];

    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"http://t.weather.itboy.net/api/weather/city/%@", code]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 12;

    NSURLSessionDataTask *t = [[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
        BOOL ok = NO;
        WCCurrentCondition *cond = nil;
        @try {
            if (data) {
                NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                if ([json[@"status"] integerValue] == 200 && [json[@"data"] isKindOfClass:[NSDictionary class]]) {
                    cond = [self parseWeather:json city:city code:code];
                    ok = (cond.forecasts.count > 0);
                }
            }
        } @catch (NSException *e) { }

        if (ok && cond) {
            [self refineDistrict:cond completion:^(WCCurrentCondition *refined) {
                self.cached = refined;
                self.cachedCity = city;
                self.cachedAt = [[NSDate date] timeIntervalSince1970];
                [self applyManualStreetIfNeeded:refined];
                [self finish:refined error:nil];
                // 街道异步补，不拖慢卡片首屏；补上后发通知刷新卡片
                [self refineStreetIfNeeded:refined];
            }];
        } else {
            dispatch_async(dispatch_get_main_queue(), ^{ [self tryNextCode:codes city:city]; });
        }
    }];
    [t resume];
}

/// 解析 itboy 响应为天气条件；返回 nil 表示数据不完整
- (nullable WCCurrentCondition *)parseWeather:(NSDictionary *)json city:(NSString *)city code:(NSString *)code {
    NSDictionary *d = json[@"data"];
    NSDictionary *cityInfo = json[@"cityInfo"];
    NSString *cityName = [cityInfo isKindOfClass:[NSDictionary class]] ? [[cityInfo[@"city"] description] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : nil;
    NSString *base = [self isChineseText:cityName] ? cityName : city;
    NSString *disp = code.length ? self.codeNames[code] : nil;

    // 地点名优先级：区县级名称 > 接口返回的市名 > 用户填写的城市
    // 拼音/英文（如 shanxi、Shuozhou）一律不显示
    NSString *shown = base ?: @"";
    if ([self isChineseText:disp]) {
        if ([self isDistrictLevel:disp]) {
            shown = disp;                                             // 朔城区 / 应县 / 平鲁区
        } else if (base.length == 0) {
            shown = disp;
        } else if (![base containsString:disp] && ![disp containsString:base]) {
            // “朔州”与“朔州市”互换时保留更完整的那个，其余仍以接口市名为准
            shown = disp.length > base.length ? disp : base;
        }
    }
    if (![self isChineseText:shown]) shown = city ?: @"";

    // 用户明确填了区县/街道级名字时，以填写的为准（朔城区 不应被接口的“朔州市”覆盖）
    NSString *typed = city ?: @"";
    if ([self isChineseText:typed] && ([self isDistrictLevel:typed] || [self isStreetLevel:typed])
        && ![base containsString:typed]) {
        shown = typed;
    }
    WCCurrentCondition *cond = [self placeholderWithCity:shown];
    cond.cityCode = code ?: @"";
    if (![d isKindOfClass:[NSDictionary class]]) return nil;

    double nowTemp = [[self numberFromText:[d[@"wendu"] description]] doubleValue];
    NSInteger humidity = [self extractInt:[d[@"shidu"] description]];
    cond.tempC = (NSInteger)round(nowTemp);
    cond.aqiLevel = [d[@"quality"] description].length ? d[@"quality"] : @"--";

    NSArray *forecast = d[@"forecast"];
    if (!([forecast isKindOfClass:[NSArray class]] && forecast.count)) return nil;

    NSDictionary *today = forecast[0];
    cond.conditionText = [today[@"type"] description];
    cond.lowC  = [self extractInt:[today[@"low"] description]];
    cond.highC = [self extractInt:[today[@"high"] description]];
    NSInteger windLevel = [self extractInt:[today[@"fl"] description]];
    cond.windText = [NSString stringWithFormat:@"%@ %@",
                     [today[@"fx"] description], [today[@"fl"] description]];
    cond.aqi = [today[@"aqi"] integerValue];
    cond.feelsLikeC = [self feelsLikeWithTemp:nowTemp humidity:humidity windLevel:windLevel];

    NSMutableArray<WCDayForecast *> *days = [NSMutableArray array];
    for (NSInteger i = 0; i < forecast.count && days.count < 3; i++) {
        NSDictionary *f = forecast[i];
        WCDayForecast *day = [[WCDayForecast alloc] init];
        day.weekday = [f[@"week"] description];
        day.conditionText = [f[@"type"] description];
        day.iconName = [self iconNameForText:day.conditionText];
        day.lowC  = [self extractInt:[f[@"low"] description]];
        day.highC = [self extractInt:[f[@"high"] description]];
        [days addObject:day];
    }
    cond.forecasts = days;
    cond.dressTip = [self dressTipForLow:cond.lowC condition:cond.conditionText];
    return cond;
}

#pragma mark - 区县补全

/// 地点名只到“市”时，用地理编码把区/县补上（如 朔州市 → 朔州市 朔城区）
/// 最多等 2 秒，地理编码失败或超时都按原样返回，不拖慢卡片
- (void)refineDistrict:(WCCurrentCondition *)cond completion:(void (^)(WCCurrentCondition *))done {
    NSString *loc = cond.locationName ?: @"";
    BOOL hasDistrict = [self isDistrictLevel:loc];
    if (loc.length == 0 || hasDistrict || ![self isChineseText:loc]) { done(cond); return; }

    NSString *province = self.codeProvinces[cond.cityCode] ?: @"";

    __block BOOL finished = NO;
    void (^once)(void) = ^{
        if (finished) return;
        finished = YES;
        done(cond);
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ once(); });

    CLGeocoder *geo = [[CLGeocoder alloc] init];
    NSMutableArray<NSString *> *cands = [NSMutableArray array];
    if (province.length && ![loc containsString:province]) [cands addObject:[province stringByAppendingString:loc]];
    [cands addObject:loc];
    if (!([loc hasSuffix:@"市"] || [loc hasSuffix:@"州"] || [loc hasSuffix:@"盟"] || [loc hasSuffix:@"地区"])) {
        [cands addObject:[loc stringByAppendingString:@"市"]];
    }
    [self geocodeCandidates:cands index:0 geo:geo cond:cond fallbackLoc:loc once:once];
}

- (void)geocodeCandidates:(NSArray<NSString *> *)cands
                    index:(NSUInteger)idx
                      geo:(CLGeocoder *)geo
                     cond:(WCCurrentCondition *)cond
              fallbackLoc:(NSString *)loc
                     once:(void (^)(void))once {
    if (idx >= cands.count) { once(); return; }
    NSString *addr = cands[idx];
    __weak typeof(self) weakSelf = self;
    [geo geocodeAddressString:addr completionHandler:^(NSArray<CLPlacemark *> *marks, NSError *err) {
        __strong typeof(weakSelf) self_ = weakSelf;
        if (!self_) { once(); return; }
        @try {
            CLPlacemark *m = marks.firstObject;
            NSString *sub = m.subLocality;
            if (![self_ isChineseText:sub]) sub = nil;
            if (!sub.length && [self_ isDistrictLevel:m.name ?: @""]) sub = m.name;
            if (sub.length && [self_ isDistrictLevel:sub]) {
                NSString *cityPart = [self_ isChineseText:m.locality] ? m.locality : loc;
                if ([cityPart containsString:sub] || [sub containsString:cityPart]) {
                    cond.locationName = sub;
                } else {
                    cond.locationName = [NSString stringWithFormat:@"%@ %@", cityPart, sub];
                }
                once();
                return;
            }
        } @catch (NSException *e) { }
        [self_ geocodeCandidates:cands index:idx + 1 geo:geo cond:cond fallbackLoc:loc once:once];
    }];
}

#pragma mark - 街道/乡镇（需定位）

static void wcStreetLog(NSString *fmt, ...) {
    if (!fmt) return;
    va_list ap; va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    @try {
        NSString *dir = @"/var/mobile/Library/Caches/com.jiboteng.weatherclock";
        [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *path = [dir stringByAppendingPathComponent:@"street.log"];
        NSString *line = [NSString stringWithFormat:@"%@ %@\n", [NSDate date], msg ?: @""];
        NSData *d = [line dataUsingEncoding:NSUTF8StringEncoding];
        if ([[NSFileManager defaultManager] fileExistsAtPath:path]) {
            NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
            [fh seekToEndOfFile];
            [fh writeData:d];
            [fh closeFile];
        } else {
            [d writeToFile:path atomically:YES];
        }
    } @catch (NSException *e) { }
}

/// 开关打开且手填了街道/乡镇时，显示成“区县 街道”
- (void)applyManualStreetIfNeeded:(WCCurrentCondition *)cond {
    if (!cond) return;
    if (![WCPPrefs boolForKey:kWCShowStreetName default:NO]) return;
    NSString *street = [[WCPPrefs stringForKey:kWCStreetName default:@""]
                        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (![self isChineseText:street]) return;
    NSString *loc = cond.locationName ?: @"";
    if ([loc containsString:street]) { cond.streetFilled = YES; return; }
    cond.locationName = loc.length ? [NSString stringWithFormat:@"%@ %@", loc, street] : street;
    cond.streetFilled = YES;
}

/// 需要时补街道：开关打开、且本次结果还没有街道
- (void)refineStreetIfNeeded:(WCCurrentCondition *)cond {
    if (!cond) return;
    if (![WCPPrefs boolForKey:kWCShowStreetName default:NO]) return;
    if (cond.streetFilled) return;
    [self refineStreet:cond completion:^(WCCurrentCondition *c) {
        if (c.streetFilled) {
            [[NSNotificationCenter defaultCenter] postNotificationName:@"com.jiboteng.weatherclock.weatherupdated" object:nil];
        }
    }];
}

/// 用当前坐标反查街道/乡镇，显示成“区县 街道”
/// 不主动弹权限框：除非 SpringBoard 自带用途说明，否则未授权时静默跳过，避免崩 SpringBoard
- (void)refineStreet:(WCCurrentCondition *)cond completion:(void (^)(WCCurrentCondition *))done {
    if (![WCPPrefs boolForKey:kWCShowStreetName default:NO]) { done(cond); return; }

    CLAuthorizationStatus st = [CLLocationManager authorizationStatus];
    wcStreetLog(@"begin auth=%ld", (long)st);
    if (st == kCLAuthorizationStatusDenied || st == kCLAuthorizationStatusRestricted) {
        wcStreetLog(@"auth denied, skip");
        done(cond);
        return;
    }
    BOOL needAsk = (st == kCLAuthorizationStatusNotDetermined);
    if (needAsk) {
        id desc = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSLocationWhenInUseUsageDescription"];
        if (!desc) desc = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSLocationUsageDescription"];
        if (!desc) {
            wcStreetLog(@"no usage description in SpringBoard, skip");
            done(cond);
            return;
        }
    }
    if (![CLLocationManager locationServicesEnabled]) { wcStreetLog(@"services off"); done(cond); return; }

    if (!self.locMgr) {
        self.locMgr = [[CLLocationManager alloc] init];
        self.locMgr.delegate = self;
        self.locMgr.desiredAccuracy = kCLLocationAccuracyNearestTenMeters;
        self.locMgr.distanceFilter = kCLDistanceFilterNone;
    }

    __block BOOL finished = NO;
    void (^once)(void) = ^{
        if (finished) return;
        finished = YES;
        self.streetCond = nil;
        self.streetOnce = nil;
        done(cond);
    };
    self.streetCond = cond;
    self.streetOnce = once;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        wcStreetLog(@"timeout");
        once();
    });

    if (needAsk) {
        [self.locMgr requestWhenInUseAuthorization];
    } else {
        [self.locMgr requestLocation];
    }
}

- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager {
    CLAuthorizationStatus st = manager.authorizationStatus;
    wcStreetLog(@"auth changed=%ld", (long)st);
    if ((st == kCLAuthorizationStatusAuthorizedWhenInUse || st == kCLAuthorizationStatusAuthorizedAlways)
        && self.streetCond) {
        [manager requestLocation];
    }
}

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    CLLocation *loc = locations.lastObject;
    WCCurrentCondition *cond = self.streetCond;
    void (^once)(void) = self.streetOnce;
    if (!loc || !cond || !once) return;
    self.streetCond = nil;
    self.streetOnce = nil;
    wcStreetLog(@"got location acc=%.0f", loc.horizontalAccuracy);

    __weak typeof(self) weakSelf = self;
    CLGeocoder *geo = [[CLGeocoder alloc] init];
    [geo reverseGeocodeLocation:loc completionHandler:^(NSArray<CLPlacemark *> *marks, NSError *err) {
        @try {
            CLPlacemark *m = marks.firstObject;
            NSString *sub = m.subLocality;
            NSString *street = m.thoroughfare.length ? m.thoroughfare : m.subThoroughfare;
            if (!street.length) street = m.name;
            wcStreetLog(@"place sub=%@ street=%@ name=%@ err=%@", sub, street, m.name, err.localizedDescription);
            if ([weakSelf isChineseText:sub] && [weakSelf isChineseText:street] && street.length) {
                if ([street isEqualToString:sub] || [sub containsString:street] || [street containsString:sub]) {
                    cond.locationName = sub;
                } else {
                    cond.locationName = [NSString stringWithFormat:@"%@ %@", sub, street];
                }
                cond.streetFilled = YES;
            }
        } @catch (NSException *e) { }
        once();
    }];
}

- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
    wcStreetLog(@"loc fail %@", error.localizedDescription);
    void (^once)(void) = self.streetOnce;
    self.streetCond = nil;
    self.streetOnce = nil;
    if (once) once();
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

/// 从中文+数字文本（如 "低温 -5℃"、"36%"）中提取第一个整数
- (NSInteger)extractInt:(NSString *)text {
    NSString *num = [self numberFromText:text];
    return num.length ? [num integerValue] : 0;
}

/// 提取文本中的数字（含负号），返回字符串；无数值返回 nil
- (NSString *)numberFromText:(NSString *)text {
    if (!text.length) return nil;
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"-?\\d+(\\.\\d+)?" options:0 error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    if (!m) return nil;
    return [text substringWithRange:m.range];
}

/// 体感温度（本地粗略估算：偏凉有风加风寒、偏暖高湿加闷热；分段修正避免与实际温度恒等）
- (NSInteger)feelsLikeWithTemp:(double)t humidity:(NSInteger)rh windLevel:(NSInteger)wl {
    double feel = t;
    // 风寒：气温偏凉时，风力越大体感越低；低于 10℃ 修正更明显
    if (t < 20) {
        double factor = t < 10 ? 1.6 : 0.8;
        feel -= wl * 1.0 * factor;
    }
    // 闷热：气温偏暖时，湿度越大体感越高；28℃ 以上修正更明显
    if (t >= 20) {
        double humidity = MAX(0, rh - 50);
        double factor = t >= 28 ? 1.4 : 0.8;
        feel += humidity / 10.0 * factor;
    }
    return (NSInteger)round(feel);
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
    // 防晒仅在天气较暖和时提示；晴冷天/冬天穿厚外套时不再提示防晒
    if ([cond containsString:@"晴"] && low >= 12) [parts addObject:@"注意防晒"];
    return [parts componentsJoinedByString:@"，"];
}

#pragma mark - 收尾

- (void)finish:(WCCurrentCondition *)cond error:(NSError *)error {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.pending) self.pending(cond, error);
    });
}

@end
