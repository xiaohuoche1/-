#import "AirPodsBattery.h"
#import <dlfcn.h>

/// 归一化电量：接口既可能给 0~1 小数，也可能给 0~100 整数
static double wc_normalize(double v, BOOL fractional) {
    if (v < 0) return -1;
    if (fractional) v *= 100;
    if (v < 0 || v > 100) return -1;
    return v;
}

static id wc_kvc(id obj, NSString *key) {
    @try {
        return [obj valueForKey:key];
    } @catch (NSException *e) {
        return nil;
    }
}

@implementation AirPodsBattery

+ (NSString *)summaryText {
    // BluetoothManager 是私有框架，先确保加载再取类
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dlopen("/System/Library/PrivateFrameworks/BluetoothManager.framework/BluetoothManager", RTLD_LAZY);
        dlopen("/System/Library/PrivateFrameworks/MobileBluetooth.framework/MobileBluetooth", RTLD_LAZY);
    });

    @try {
        Class cls = NSClassFromString(@"BluetoothManager");
        if (!cls) return nil;
        SEL sh = NSSelectorFromString(@"sharedInstance");
        if (![cls respondsToSelector:sh]) return nil;
        id (*sharedFn)(id, SEL) = (id (*)(id, SEL))[cls methodForSelector:sh];
        id mgr = sharedFn(cls, sh);
        if (!mgr) return nil;
        SEL cd = NSSelectorFromString(@"connectedDevices");
        if (![mgr respondsToSelector:cd]) return nil;
        NSArray *devices = ((NSArray *(*)(id, SEL))[mgr methodForSelector:cd])(mgr, cd);
        if (![devices isKindOfClass:[NSArray class]] || devices.count == 0) return nil;

        for (id dev in devices) {
            NSString *name = wc_kvc(dev, @"Name");
            if (![name isKindOfClass:[NSString class]]) name = @"";
            BOOL isAirPods = [name.lowercaseString containsString:@"airpods"];

            id rawAll = wc_kvc(dev, @"BatteryLevel");
            id rawCase = wc_kvc(dev, @"BatteryLevelCase");
            id rawL = wc_kvc(dev, @"BatteryLevelLeft");
            id rawR = wc_kvc(dev, @"BatteryLevelRight");
            if (!rawAll && !rawCase && !rawL && !rawR) continue;
            if (!isAirPods && !rawCase) continue;   // 非耳机且无仓体电量，跳过

            // 判断这批数值是小数额度还是百分制
            double maxRaw = 0;
            for (id v in @[rawAll ?: @0, rawCase ?: @0, rawL ?: @0, rawR ?: @0]) {
                if ([v respondsToSelector:@selector(doubleValue)]) {
                    double d = [v doubleValue];
                    if (d > maxRaw) maxRaw = d;
                }
            }
            BOOL fractional = (maxRaw <= 1.001 && maxRaw > 0);

            NSMutableArray<NSString *> *parts = [NSMutableArray array];
            NSString *earText = nil;
            double l = rawL ? wc_normalize([rawL doubleValue], fractional) : -1;
            double r = rawR ? wc_normalize([rawR doubleValue], fractional) : -1;
            if (l >= 0 && r >= 0 && fabs(l - r) >= 3) {
                earText = [NSString stringWithFormat:@"左 %.0f%% 右 %.0f%%", l, r];
            } else {
                double all = rawAll ? wc_normalize([rawAll doubleValue], fractional) : -1;
                if (all < 0) all = (l >= 0) ? l : r;
                if (all >= 0) earText = [NSString stringWithFormat:@"%@ %.0f%%", isAirPods ? @"AirPods" : name, all];
            }
            if (earText) [parts addObject:earText];

            double c = rawCase ? wc_normalize([rawCase doubleValue], fractional) : -1;
            if (c >= 0) [parts addObject:[NSString stringWithFormat:@"盒 %.0f%%", c]];

            if (parts.count) return [parts componentsJoinedByString:@" · "];
        }
    } @catch (NSException *e) {
        return nil;
    }
    return nil;
}

@end
