#import "SystemWeather.h"
#import "WeatherManager.h"
#import "WeatherClockPrefs.h"
#import <math.h>

static NSString *const kWCSysLogDir  = @"/var/mobile/Library/Caches/com.jiboteng.weatherclock";
static NSString *const kWCSysLogPath = @"/var/mobile/Library/Caches/com.jiboteng.weatherclock/sysweather.log";
static const NSUInteger kWCSysLogMaxBytes = 96 * 1024;

static dispatch_queue_t WCSysQueue(void) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ q = dispatch_queue_create("com.jiboteng.weatherclock.sysweather", DISPATCH_QUEUE_SERIAL); });
    return q;
}

/// 追加写日志；超过上限就截掉前半段，避免无限增长
static void WCSysLog(NSString *fmt, ...) {
    @autoreleasepool {
        va_list ap;
        va_start(ap, fmt);
        NSString *line = [[NSString alloc] initWithFormat:fmt arguments:ap];
        va_end(ap);

        NSDateFormatter *f = [[NSDateFormatter alloc] init];
        f.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
        f.dateFormat = @"MM-dd HH:mm:ss";
        NSString *stamp = [f stringFromDate:[NSDate date]];

        NSString *entry = [NSString stringWithFormat:@"[%@] %@\n", stamp, line ?: @""];
        NSFileManager *fm = [NSFileManager defaultManager];
        [fm createDirectoryAtPath:kWCSysLogDir withIntermediateDirectories:YES attributes:nil error:nil];

        NSString *old = [NSString stringWithContentsOfFile:kWCSysLogPath encoding:NSUTF8StringEncoding error:nil] ?: @"";
        NSString *all = [old stringByAppendingString:entry];
        if (all.length > kWCSysLogMaxBytes / 2) {
            NSUInteger cut = all.length / 2;
            all = [@"...(已截断)\n" stringByAppendingString:[all substringFromIndex:cut]];
        }
        [all writeToFile:kWCSysLogPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
}

@implementation WCSystemWeather

#pragma mark - 对外

+ (void)fetchForCity:(NSString *)city completion:(void (^)(WCCurrentCondition *))completion {
    NSString *name = [city copy] ?: @"";
    dispatch_async(WCSysQueue(), ^{
        WCCurrentCondition *cond = nil;
        @try {
            cond = [self probeForCity:name];
        } @catch (NSException *e) {
            WCSysLog(@"探测抛出异常：%@", e.reason);
        }
        if (completion) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(cond); });
        }
    });
}

+ (NSString *)diagnosticLog {
    NSString *s = [NSString stringWithContentsOfFile:kWCSysLogPath encoding:NSUTF8StringEncoding error:nil];
    if (s.length == 0) return @"（暂无诊断记录：安装后先打开开关，等卡片出过一次天气再看）";
    if (s.length > 8000) s = [s substringFromIndex:s.length - 8000];
    return s;
}

#pragma mark - 探测

+ (NSArray<NSString *> *)candidateDirs {
    NSMutableArray<NSString *> *dirs = [NSMutableArray array];
    [dirs addObject:@"/var/mobile/Library/Caches/com.apple.weather"];
    [dirs addObject:@"/var/mobile/Library/Caches/com.apple.weatherd"];
    [dirs addObject:@"/var/mobile/Library/Caches/Weather"];
    [dirs addObject:@"/var/mobile/Library/Weather"];
    [dirs addObject:@"/var/mobile/Library/Caches/com.apple.nsurlsessiond/Downloads/com.apple.weather"];

    // 天气 App 自己的容器：路径随机，用 LSApplicationProxy 拿
    @try {
        Class proxyCls = NSClassFromString(@"LSApplicationProxy");
        SEL sel = NSSelectorFromString(@"applicationProxyForIdentifier:");
        if (proxyCls && [proxyCls respondsToSelector:sel]) {
            IMP imp = [proxyCls methodForSelector:sel];
            id proxy = ((id (*)(id, SEL, id))imp)(proxyCls, sel, @"com.apple.weather");
            NSURL *container = [proxy valueForKey:@"dataContainerURL"];
            if ([container isKindOfClass:[NSURL class]]) {
                NSString *base = container.path;
                WCSysLog(@"天气 App 容器：%@", base.length ? base : @"(空)");
                if (base.length) {
                    [dirs addObject:[base stringByAppendingPathComponent:@"Library/Caches"]];
                    [dirs addObject:[base stringByAppendingPathComponent:@"Library/Weather"]];
                }
            } else {
                WCSysLog(@"拿不到天气 App 容器 URL");
            }
        } else {
            WCSysLog(@"LSApplicationProxy 不可用");
        }
    } @catch (NSException *e) {
        WCSysLog(@"取天气 App 容器异常：%@", e.reason);
    }
    return dirs;
}

+ (WCCurrentCondition *)probeForCity:(NSString *)city {
    WCSysLog(@"--- 开始探测系统天气，城市=%@ 版本=%@", city.length ? city : @"(空)", [self iosVersion]);

    NSArray<NSString *> *dirs = [self candidateDirs];
    NSFileManager *fm = [NSFileManager defaultManager];

    for (NSString *dir in dirs) {
        BOOL isDir = NO;
        if (![fm fileExistsAtPath:dir isDirectory:&isDir] || !isDir) {
            WCSysLog(@"目录不存在：%@", dir);
            continue;
        }
        NSArray *items = [fm contentsOfDirectoryAtPath:dir error:nil] ?: @[];
        NSMutableArray *shown = [NSMutableArray array];
        for (NSUInteger i = 0; i < items.count && i < 8; i++) [shown addObject:[items[i] description]];
        WCSysLog(@"目录存在：%@（%lu 项：%@）", dir, (unsigned long)items.count, [shown componentsJoinedByString:@", "]);

        NSArray<NSString *> *files = [self recentFilesInDir:dir limit:4];
        if (files.count == 0) {
            WCSysLog(@"  无近 72 小时内的 json/plist 数据文件");
            continue;
        }
        for (NSString *path in files) {
            NSDictionary *obj = [self parseFile:path];
            if (!obj) {
                WCSysLog(@"  解析失败：%@", path);
                continue;
            }
            double temp = 0;
            NSString *cond = nil;
            BOOL cityMatch = NO;
            [self scanObject:obj city:city temp:&temp condition:&cond cityMatch:&cityMatch depth:0];
            WCSysLog(@"  文件：%@ 温度=%.1f 现象=%@ 命中城市=%@", path.lastPathComponent, temp, cond ?: @"(无)", cityMatch ? @"是" : @"否");

            BOOL tempOK = (temp >= -60 && temp <= 60 && temp != 0);
            if (!tempOK) continue;
            if (!(cityMatch || cond.length)) {
                WCSysLog(@"  数据不完整（无城市匹配且无天气现象），跳过");
                continue;
            }

            WCCurrentCondition *c = [[WCCurrentCondition alloc] init];
            c.locationName = city.length ? city : @"";
            c.tempC = (NSInteger)lround(temp);
            c.feelsLikeC = c.tempC;
            c.lowC = c.tempC;
            c.highC = c.tempC;
            c.conditionText = cond.length ? cond : @"--";
            c.aqi = 0;
            c.aqiLevel = @"--";
            c.windText = @"";
            c.dressTip = @"";
            c.forecasts = @[];
            WCSysLog(@"  采用系统天气：%@ %ld°", c.conditionText, (long)c.tempC);
            return c;
        }
    }

    WCSysLog(@"未找到可用的系统天气数据，回退网络接口");
    return nil;
}

+ (NSString *)iosVersion {
    return [[NSProcessInfo processInfo] operatingSystemVersionString] ?: @"?";
}

/// 目录内近 72 小时、体积合理的 json/plist，最多 limit 个（按修改时间新→旧）
+ (NSArray<NSString *> *)recentFilesInDir:(NSString *)dir limit:(NSInteger)limit {
    NSMutableArray<NSDictionary *> *found = [NSMutableArray array];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *items = [fm contentsOfDirectoryAtPath:dir error:nil] ?: @[];
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];

    for (NSString *item in items) {
        NSString *path = [dir stringByAppendingPathComponent:item];
        NSDictionary *attr = [fm attributesOfItemAtPath:path error:nil];
        if (!attr) continue;
        NSString *type = attr[NSFileType];
        if (![type isEqualToString:NSFileTypeRegular]) continue;
        NSString *ext = path.pathExtension.lowercaseString;
        if (!([ext isEqualToString:@"json"] || [ext isEqualToString:@"plist"])) continue;
        NSNumber *size = attr[NSFileSize];
        if (size.unsignedLongLongValue > 6 * 1024 * 1024) continue;
        NSDate *mtime = attr[NSFileModificationDate];
        if (mtime && now - mtime.timeIntervalSince1970 > 72 * 3600) continue;
        [found addObject:@{@"p": path, @"t": @(mtime ? mtime.timeIntervalSince1970 : 0)}];
    }

    [found sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"t"] compare:a[@"t"]];
    }];

    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (NSDictionary *d in found) {
        [out addObject:d[@"p"]];
        if ((NSInteger)out.count >= limit) break;
    }
    return out;
}

+ (NSDictionary *)parseFile:(NSString *)path {
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (data.length == 0) return nil;

    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([obj isKindOfClass:[NSDictionary class]]) return obj;

    obj = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:nil];
    if ([obj isKindOfClass:[NSDictionary class]]) return obj;

    return nil;
}

/// 递归扫字典/数组，取第一个合理温度、第一个像样的天气现象，并记录是否出现过城市名
+ (void)scanObject:(id)obj city:(NSString *)city temp:(double *)temp condition:(NSString **)cond cityMatch:(BOOL *)cityMatch depth:(NSInteger)depth {
    if (depth > 6 || !obj) return;

    if ([obj isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)obj) {
            [self scanObject:item city:city temp:temp condition:cond cityMatch:cityMatch depth:depth + 1];
        }
        return;
    }
    if (![obj isKindOfClass:[NSDictionary class]]) return;

    NSDictionary *dict = (NSDictionary *)obj;
    for (id key in dict) {
        if (![key isKindOfClass:[NSString class]]) continue;
        NSString *k = [(NSString *)key lowercaseString];
        id v = dict[key];

        if ([v isKindOfClass:[NSString class]]) {
            NSString *s = (NSString *)v;
            if (city.length && *cityMatch == NO && [s isEqualToString:city]) *cityMatch = YES;
            if (*cond == nil && s.length > 0 && s.length <= 12 && [self isConditionKey:k]) *cond = s;
            continue;
        }

        if ([self isTempKey:k]) {
            double n = 0;
            BOOL ok = NO;
            if ([v isKindOfClass:[NSNumber class]]) { n = [v doubleValue]; ok = YES; }
            else if ([v isKindOfClass:[NSDictionary class]]) {
                id inner = ((NSDictionary *)v)[@"value"] ?: ((NSDictionary *)v)[@"valueCelsius"];
                if ([inner isKindOfClass:[NSNumber class]]) { n = [inner doubleValue]; ok = YES; }
            }
            if (ok && *temp == 0 && n >= -60 && n <= 60) *temp = n;
        }

        if ([v isKindOfClass:[NSDictionary class]] || [v isKindOfClass:[NSArray class]]) {
            [self scanObject:v city:city temp:temp condition:cond cityMatch:cityMatch depth:depth + 1];
        }
    }
}

+ (BOOL)isTempKey:(NSString *)k {
    static NSSet *set;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        set = [NSSet setWithArray:@[@"temperature", @"temp", @"temperaturec", @"temperaturecelsius",
                                    @"currenttemperature", @"apparenttemperature", @"feelslike",
                                    @"feelslikec", @"temperaturecelsiusvalue"]];
    });
    return [set containsObject:k];
}

+ (BOOL)isConditionKey:(NSString *)k {
    static NSSet *set;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        set = [NSSet setWithArray:@[@"condition", @"conditiontext", @"conditionsummary",
                                    @"weather", @"weathertext", @"phrase", @"conditionsummarytext"]];
    });
    return [set containsObject:k];
}

@end
