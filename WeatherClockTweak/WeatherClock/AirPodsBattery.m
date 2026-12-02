#import "AirPodsBattery.h"
#import <dlfcn.h>
#import <AVFoundation/AVFoundation.h>

static void wc_dbg(NSString *msg) {
    for (NSString *p in @[@"/var/mobile/Documents/WCDebug.log", @"/tmp/WCDebug.log"]) {
        NSFileHandle *h = [NSFileHandle fileHandleForWritingAtPath:p];
        if (!h) {
            [[NSFileManager defaultManager] createFileAtPath:p contents:nil attributes:nil];
            h = [NSFileHandle fileHandleForWritingAtPath:p];
        }
        if (h) {
            [h seekToEndOfFile];
            [h writeData:[[msg stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding]];
            [h closeFile];
            return;
        }
    }
}

static id wc_kvc(id obj, NSString *key) {
    @try { return [obj valueForKey:key]; } @catch (NSException *e) { return nil; }
}

/// 归一化电量：接口可能给 0~1 小数也可能给 0~100
static double wc_pct(id raw, BOOL fractional) {
    if (![raw respondsToSelector:@selector(doubleValue)]) return -1;
    double v = [raw doubleValue];
    if (v < 0) return -1;
    if (fractional) v *= 100;
    if (v > 100) return -1;
    return v;
}

/// 系统输出音量百分比（0~100），读不到返回 -1
static double wc_volumePercent(void) {
    @try {
        Class avsc = NSClassFromString(@"AVSystemController");
        SEL shared = NSSelectorFromString(@"sharedAVSystemController");
        if (avsc && [avsc respondsToSelector:shared]) {
            id sys = ((id (*)(id, SEL))[avsc methodForSelector:shared])(avsc, shared);
            SEL getVol = NSSelectorFromString(@"getVolume:forCategory:");
            if (sys && [sys respondsToSelector:getVol]) {
                float vol = 0;
                BOOL ok = ((BOOL (*)(id, SEL, float *, NSString *))[sys methodForSelector:getVol])(sys, getVol, &vol, @"Audio/Video");
                if (ok && vol > 0.0001) return vol * 100.0;
            }
        }
    } @catch (NSException *e) { }

    @try {
        AVAudioSession *session = [AVAudioSession sharedInstance];
        float v = session.outputVolume;
        if (v > 0.0001) return v * 100.0;
    } @catch (NSException *e) { }
    return -1;
}

static NSString *wc_cleanName(NSString *name) {
    if (![name isKindOfClass:[NSString class]] || !name.length) return nil;
    // 去掉「某某的」前缀，只留设备型号
    NSInteger idx = [name rangeOfString:@"的"].location;
    if (idx != NSNotFound && idx + 1 < name.length) name = [name substringFromIndex:idx + 1];
    return [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

@implementation AirPodsBattery

+ (NSString *)summaryText {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dlopen("/System/Library/PrivateFrameworks/BluetoothManager.framework/BluetoothManager", RTLD_LAZY);
        dlopen("/System/Library/PrivateFrameworks/MobileBluetooth.framework/MobileBluetooth", RTLD_LAZY);
    });

    NSString *result = nil;
    @try {
        Class cls = NSClassFromString(@"BluetoothManager");
        SEL shared = NSSelectorFromString(@"sharedInstance");
        if (!cls || ![cls respondsToSelector:shared]) {
            wc_dbg(@"bt: no BluetoothManager class");
            return nil;
        }
        id mgr = ((id (*)(id, SEL))[cls methodForSelector:shared])(cls, shared);
        if (!mgr) return nil;

        NSMutableArray *devices = [NSMutableArray array];
        for (NSString *selName in @[@"connectedDevices", @"pairedDevices"]) {
            SEL s = NSSelectorFromString(selName);
            if (![mgr respondsToSelector:s]) continue;
            NSArray *arr = ((NSArray *(*)(id, SEL))[mgr methodForSelector:s])(mgr, s);
            if ([arr isKindOfClass:[NSArray class]]) [devices addObjectsFromArray:arr];
        }
        if (devices.count == 0) return nil;

        for (id dev in devices) {
            // 电池状态可能在 batteryStatus 子对象里，也可能直接挂在设备上
            id status = wc_kvc(dev, @"batteryStatus");
            NSMutableArray *sources = [NSMutableArray array];
            if (status && [status isKindOfClass:[NSObject class]]) [sources addObject:status];
            [sources addObject:dev];

            NSString *name = wc_cleanName(wc_kvc(dev, @"Name"));
            if (!name) name = wc_cleanName(wc_kvc(dev, @"name"));
            NSString *product = wc_kvc(dev, @"ProductName") ?: wc_kvc(dev, @"productName") ?: wc_kvc(dev, @"model");
            if ([product isKindOfClass:[NSString class]] && product.length) name = product;

            double all = -1, l = -1, r = -1, c = -1;
            double maxRaw = 0;
            NSMutableArray *raws = [NSMutableArray array];

            for (id src in sources) {
                for (NSString *key in @[@"BatteryLevel", @"batteryLevel", @"batteryLevelLeft", @"batteryLevelRight", @"batteryLevelCase",
                                        @"BatteryLevelLeft", @"BatteryLevelRight", @"BatteryLevelCase"]) {
                    id v = wc_kvc(src, key);
                    if (!v || ![v respondsToSelector:@selector(doubleValue)]) continue;
                    double d = [v doubleValue];
                    if (d < 0) continue;
                    [raws addObject:@(d)];
                    if (d > maxRaw) maxRaw = d;
                    NSString *lk = key.lowercaseString;
                    if ([lk isEqualToString:@"batterylevel"]) { if (all < 0) all = d; }
                    else if ([lk hasSuffix:@"left"]) { if (l < 0) l = d; }
                    else if ([lk hasSuffix:@"right"]) { if (r < 0) r = d; }
                    else if ([lk hasSuffix:@"case"]) { if (c < 0) c = d; }
                }
            }
            BOOL fractional = (maxRaw > 0 && maxRaw <= 1.001);
            all = wc_pct(all < 0 ? nil : @(all), fractional);
            l = wc_pct(l < 0 ? nil : @(l), fractional);
            r = wc_pct(r < 0 ? nil : @(r), fractional);
            c = wc_pct(c < 0 ? nil : @(c), fractional);

            wc_dbg([NSString stringWithFormat:@"bt dev name=%@ product=%@ raw=%@ -> all=%.0f l=%.0f r=%.0f case=%.0f",
                    name ?: @"-", product ?: @"-", raws, all, l, r, c]);

            if (all < 0 && l < 0 && c < 0) continue;

            NSMutableArray<NSString *> *parts = [NSMutableArray array];
            NSString *ear = nil;
            if (l >= 0 && r >= 0 && fabs(l - r) >= 3) {
                ear = [NSString stringWithFormat:@"左 %.0f%% 右 %.0f%%", l, r];
            } else {
                double single = all >= 0 ? all : (l >= 0 ? l : r);
                if (single >= 0) ear = [NSString stringWithFormat:@"%.0f%%", single];
            }
            NSString *head = name.length ? name : @"耳机";
            if (ear) [parts addObject:[NSString stringWithFormat:@"%@ %@", head, ear]];
            if (c >= 0) [parts addObject:[NSString stringWithFormat:@"盒 %.0f%%", c]];
            if (parts.count == 0) continue;

            NSString *text = [parts componentsJoinedByString:@" · "];
            double vol = wc_volumePercent();
            if (vol >= 0) text = [NSString stringWithFormat:@"%@ · 音量 %.0f%%", text, vol];
            result = text;
            if ([[name lowercaseString] containsString:@"airpods"]) break;   // 优先耳机
        }
    } @catch (NSException *e) {
        wc_dbg([NSString stringWithFormat:@"bt exception %@", e.reason]);
        return nil;
    }
    return result;
}

@end
