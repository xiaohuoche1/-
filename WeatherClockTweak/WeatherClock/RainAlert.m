#import "RainAlert.h"

static NSString *const kRLCity = @"WCRL_City";
static NSString *const kRLLat  = @"WCRL_Lat";
static NSString *const kRLLon  = @"WCRL_Lon";
static NSString *const kRLTime = @"WCRL_Time";

@implementation WCRainAlert

+ (NSURLSession *)wc_session {
    static NSURLSession *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        cfg.timeoutIntervalForRequest = 8.0;
        cfg.timeoutIntervalForResource = 12.0;
        cfg.HTTPShouldUsePipelining = YES;
        s = [NSURLSession sessionWithConfiguration:cfg];
    });
    return s;
}

+ (void)wc_get:(NSString *)urlString completion:(void (^)(id _Nullable json))completion {
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) { completion(nil); return; }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.timeoutInterval = 8.0;
    [req setValue:@"WeatherClock/2.3.6" forHTTPHeaderField:@"User-Agent"];
    NSURLSessionDataTask *t = [[self wc_session] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *err) {
            id json = nil;
            if (data.length) {
                json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
            }
            completion(json);
        }];
    [t resume];
}

+ (void)requestForCity:(NSString *)city completion:(void (^)(NSInteger))completion {
    NSString *name = [city stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (name.length == 0) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(-1); });
        return;
    }
    void (^done)(NSInteger) = ^(NSInteger m) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (completion) completion(m); });
    };

    // 缓存坐标 24 小时，避免每次呼出卡片都做一次地理编码
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    NSString *cachedCity = [d stringForKey:kRLCity];
    double lat = [d doubleForKey:kRLLat];
    double lon = [d doubleForKey:kRLLon];
    NSTimeInterval ts = [d doubleForKey:kRLTime];
    BOOL cacheOK = [cachedCity isEqualToString:name] && lat != 0.0 && lon != 0.0
                   && ([[NSDate date] timeIntervalSince1970] - ts) < 86400.0;

    void (^fetchForecast)(double, double) = ^(double la, double lo) {
        NSString *u = [NSString stringWithFormat:
            @"https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f"
            @"&minutely_15=precipitation&forecast_minutely_15=4&timezone=Asia%%2FShanghai",
            la, lo];
        [self wc_get:u completion:^(id json) {
            if (![json isKindOfClass:[NSDictionary class]]) { done(-1); return; }
            NSDictionary *m15 = json[@"minutely_15"];
            NSArray *arr = [m15 isKindOfClass:[NSDictionary class]] ? m15[@"precipitation"] : nil;
            if (![arr isKindOfClass:[NSArray class]] || arr.count == 0) { done(-1); return; }
            NSInteger found = -1;
            for (NSInteger i = 0; i < (NSInteger)arr.count && i < 4; i++) {
                id v = arr[i];
                double mm = [v isKindOfClass:[NSNumber class]] ? [v doubleValue] : 0.0;
                if (mm > 0.05) { found = i * 15; break; }
            }
            done(found);
        }];
    };

    if (cacheOK) {
        fetchForecast(lat, lon);
        return;
    }

    NSString *enc = [name stringByAddingPercentEncodingWithAllowedCharacters:
                     [NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *geo = [NSString stringWithFormat:
        @"https://geocoding-api.open-meteo.com/v1/search?name=%@&count=1&language=zh&format=json", enc];
    [self wc_get:geo completion:^(id json) {
        NSArray *results = [json isKindOfClass:[NSDictionary class]] ? json[@"results"] : nil;
        NSDictionary *first = ([results isKindOfClass:[NSArray class]] && results.count > 0) ? results[0] : nil;
        if (![first isKindOfClass:[NSDictionary class]]) { done(-1); return; }
        double la = [first[@"latitude"] doubleValue];
        double lo = [first[@"longitude"] doubleValue];
        if (la == 0.0 && lo == 0.0) { done(-1); return; }

        NSUserDefaults *dd = [NSUserDefaults standardUserDefaults];
        [dd setObject:name forKey:kRLCity];
        [dd setDouble:la forKey:kRLLat];
        [dd setDouble:lo forKey:kRLLon];
        [dd setDouble:[[NSDate date] timeIntervalSince1970] forKey:kRLTime];
        [dd synchronize];

        fetchForecast(la, lo);
    }];
}

@end
