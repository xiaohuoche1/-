#import "AirPodsBattery.h"
#import <dlfcn.h>
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>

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

/// 调无参 SEL，异常/不支持返回 nil
static id wc_call0(id obj, NSString *selName) {
    if (!obj) return nil;
    SEL s = NSSelectorFromString(selName);
    if (![obj respondsToSelector:s]) return nil;
    @try { return ((id (*)(id, SEL))[obj methodForSelector:s])(obj, s); } @catch (NSException *e) { return nil; }
}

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

static NSString *wc_cleanName(id name) {
    if (![name isKindOfClass:[NSString class]] || !((NSString *)name).length) return nil;
    NSString *s = name;
    // 去掉「某某的」前缀，只留设备型号
    NSInteger idx = [s rangeOfString:@"的"].location;
    if (idx != NSNotFound && idx + 1 < s.length) s = [s substringFromIndex:idx + 1];
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

/// 安全调用电池相关 getter：按方法返回类型分派，避免把 float/int 返回值当对象用到导致 SpringBoard 崩溃
static id wc_callBatteryGetter(id obj, Method m) {
    if (!obj || !m) return nil;
    IMP imp = method_getImplementation(m);
    SEL sel = method_getName(m);
    const char *rt = method_copyReturnType(m);
    char type = rt ? rt[0] : 'v';
    id result = nil;
    @try {
        switch (type) {
            case '@':
                result = ((id (*)(id, SEL))imp)(obj, sel);
                break;
            case 'f':
                result = @(((float (*)(id, SEL))imp)(obj, sel));
                break;
            case 'd':
                result = @(((double (*)(id, SEL))imp)(obj, sel));
                break;
            case 'i': case 's': case 'c':
                result = @(((int (*)(id, SEL))imp)(obj, sel));
                break;
            case 'I': case 'S': case 'C':
                result = @(((unsigned int (*)(id, SEL))imp)(obj, sel));
                break;
            case 'q': case 'l':
                result = @(((long long (*)(id, SEL))imp)(obj, sel));
                break;
            case 'Q': case 'L':
                result = @(((unsigned long long (*)(id, SEL))imp)(obj, sel));
                break;
            case 'B':
                result = @(((BOOL (*)(id, SEL))imp)(obj, sel));
                break;
            default:
                break;
        }
    } @catch (NSException *e) {
        result = nil;
    }
    if (rt) free((void *)rt);
    return result;
}

/// 从字典/数组里吸收电量字段（键名带 level/case/left/right/battery 且值为数字）
static void wc_absorbBatteryContainer(id obj, NSMutableDictionary *out, NSMutableArray<NSString *> *found, NSInteger depth) {
    if (!obj || depth > 3) return;
    if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *d = obj;
        for (id key in d) {
            NSString *ks = [key isKindOfClass:[NSString class]] ? key : nil;
            if (!ks) continue;
            NSString *lower = ks.lowercaseString;
            id v = d[key];
            if ([v isKindOfClass:[NSNumber class]] &&
                ([lower containsString:@"level"] || [lower containsString:@"case"] ||
                 [lower containsString:@"left"] || [lower containsString:@"right"] ||
                 [lower containsString:@"battery"] || [lower containsString:@"percent"])) {
                if (!out[lower]) {
                    out[lower] = v;
                    [found addObject:[NSString stringWithFormat:@"%@=%@", ks, v]];
                }
            } else if ([v isKindOfClass:[NSDictionary class]] || [v isKindOfClass:[NSArray class]]) {
                wc_absorbBatteryContainer(v, out, found, depth + 1);
            }
        }
    } else if ([obj isKindOfClass:[NSArray class]]) {
        for (id v in (NSArray *)obj) {
            if ([v isKindOfClass:[NSDictionary class]] || [v isKindOfClass:[NSArray class]]) {
                wc_absorbBatteryContainer(v, out, found, depth + 1);
            }
        }
    }
}

/// 扫对象（含 2 层父类）上名字带 battery 的无参 getter，值收集到 out（key 为小写选择器名）
static void wc_scrapeBattery(id obj, NSMutableDictionary *out, NSMutableArray<NSString *> *found, NSInteger depth) {
    if (!obj || depth > 2) return;
    Class cls = object_getClass(obj);
    for (NSInteger level = 0; level < 3 && cls; level++, cls = class_getSuperclass(cls)) {
        unsigned int count = 0;
        Method *methods = class_copyMethodList(cls, &count);
        if (!methods) continue;
        for (unsigned int i = 0; i < count; i++) {
            NSString *selName = NSStringFromSelector(method_getName(methods[i]));
            NSString *lower = selName.lowercaseString;
            if (![lower containsString:@"battery"]) continue;
            if ([lower hasPrefix:@"set"]) continue;
            if (method_getNumberOfArguments(methods[i]) != 2) continue;
            id val = wc_callBatteryGetter(obj, methods[i]);
            if ([val isKindOfClass:[NSNumber class]]) {
                if (!out[lower]) {
                    out[lower] = val;
                    [found addObject:[NSString stringWithFormat:@"%@=%@", selName, val]];
                }
            } else if ([val isKindOfClass:[NSDictionary class]] || [val isKindOfClass:[NSArray class]]) {
                wc_absorbBatteryContainer(val, out, found, depth);
            } else if ([val isKindOfClass:[NSObject class]]) {
                wc_scrapeBattery(val, out, found, depth + 1);
            }
        }
        free(methods);
    }
    // 再扫一层实例变量（有些实现只有 _batteryLevel 这种私有 ivar）
    Class ivcls = object_getClass(obj);
    for (NSInteger level = 0; level < 2 && ivcls; level++, ivcls = class_getSuperclass(ivcls)) {
        unsigned int icount = 0;
        Ivar *ivars = class_copyIvarList(ivcls, &icount);
        if (!ivars) continue;
        for (unsigned int i = 0; i < icount; i++) {
            const char *iname = ivar_getName(ivars[i]);
            if (!iname) continue;
            NSString *lower = [NSString stringWithUTF8String:iname].lowercaseString;
            if (![lower containsString:@"battery"]) continue;
            const char *type = ivar_getTypeEncoding(ivars[i]);
            if (!type) continue;
            ptrdiff_t off = ivar_getOffset(ivars[i]);
            char *base = (char *)(__bridge void *)obj + off;
            id num = nil;
            switch (type[0]) {
                case 'f': num = @(*(float *)base); break;
                case 'd': num = @(*(double *)base); break;
                case 'c': case 'B': num = @(*(char *)base); break;
                case 'i': num = @(*(int *)base); break;
                case 's': num = @(*(short *)base); break;
                case 'q': num = @(*(long long *)base); break;
                case 'I': num = @(*(unsigned int *)base); break;
                default: break;
            }
            if (num && !out[lower]) {
                out[lower] = num;
                [found addObject:[NSString stringWithFormat:@"%@(ivar)=%@", lower, num]];
            }
        }
        free(ivars);
    }
}

static NSString *wc_lastDiag = nil;

@implementation AirPodsBattery

+ (NSString *)debugSummary {
    return wc_lastDiag ?: @"";
}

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
            wc_dbg(@"bt: BluetoothManager 不可用");
            return nil;
        }
        id mgr = ((id (*)(id, SEL))[cls methodForSelector:shared])(cls, shared);
        if (!mgr) return nil;

        NSMutableArray *devices = [NSMutableArray array];
        for (NSString *selName in @[@"connectedDevices", @"pairedDevices", @"devices"]) {
            SEL s = NSSelectorFromString(selName);
            if (![mgr respondsToSelector:s]) continue;
            NSArray *arr = ((NSArray *(*)(id, SEL))[mgr methodForSelector:s])(mgr, s);
            if ([arr isKindOfClass:[NSArray class]]) [devices addObjectsFromArray:arr];
        }
        if (devices.count == 0) {
            wc_lastDiag = @"蓝牙:0 个设备";
            wc_dbg(@"bt: 没有已连接/已配对设备");
            return nil;
        }
        NSMutableString *diag = [NSMutableString stringWithFormat:@"蓝牙 %lu 台:", (unsigned long)devices.count];

        for (id dev in devices) {
            id nameRaw = wc_kvc(dev, @"Name") ?: wc_kvc(dev, @"name") ?: wc_call0(dev, @"name");
            NSString *name = wc_cleanName(nameRaw);
            id product = wc_kvc(dev, @"ProductName") ?: wc_kvc(dev, @"productName") ?: wc_call0(dev, @"productName");
            if ([product isKindOfClass:[NSString class]] && ((NSString *)product).length) name = product;

            wc_dbg([NSString stringWithFormat:@"bt desc %@: %@", name ?: @"?", [[dev debugDescription] substringToIndex:MIN(220u, [dev debugDescription].length)]]);
            NSMutableDictionary *bat = [NSMutableDictionary dictionary];
            NSMutableArray *found = [NSMutableArray array];
            wc_scrapeBattery(dev, bat, found, 0);
            for (NSString *key in @[@"batteryStatus", @"batteryInfo", @"battery", @"BatteryStatus"]) {
                id v = wc_kvc(dev, key);
                if ([v isKindOfClass:[NSDictionary class]] || [v isKindOfClass:[NSArray class]]) {
                    wc_absorbBatteryContainer(v, bat, found, 0);
                }
            }
            // 常见 KVC 名再兜一遍（有的实现只暴露属性不暴露方法）
            for (NSString *key in @[@"BatteryLevel", @"batteryLevel", @"BatteryLevelCase", @"batteryLevelCase",
                                    @"BatteryLevelLeft", @"batteryLevelLeft", @"BatteryLevelRight", @"batteryLevelRight",
                                    @"caseBatteryLevel", @"leftBatteryLevel", @"rightBatteryLevel",
                                    @"batteryLevelCaseBattery", @"batteryStatus"]) {
                id v = wc_kvc(dev, key);
                if ([v isKindOfClass:[NSNumber class]]) bat[key.lowercaseString] = v;
            }

            if (found.count == 0 && bat.count == 0) {
                wc_dbg([NSString stringWithFormat:@"bt dev %@ 无 battery 字段", name ?: @"?"]);
                continue;
            }

            double all = -1, l = -1, r = -1, c = -1, maxRaw = 0;
            NSMutableArray *raws = [NSMutableArray array];
            for (NSString *key in bat.allKeys) {
                id raw = bat[key];
                double d = [raw doubleValue];
                if (d < 0) continue;
                [raws addObject:@(d)];
                if (d > maxRaw) maxRaw = d;
                if ([key containsString:@"case"]) {
                    if (c < 0) c = d;
                } else if ([key containsString:@"left"]) {
                    if (l < 0) l = d;
                } else if ([key containsString:@"right"]) {
                    if (r < 0) r = d;
                } else if (all < 0) all = d;
            }
            BOOL fractional = (maxRaw > 0 && maxRaw <= 1.001);
            all = wc_pct(all < 0 ? nil : @(all), fractional);
            l = wc_pct(l < 0 ? nil : @(l), fractional);
            r = wc_pct(r < 0 ? nil : @(r), fractional);
            c = wc_pct(c < 0 ? nil : @(c), fractional);

            wc_dbg([NSString stringWithFormat:@"bt dev name=%@ 字段[%@] -> all=%.0f l=%.0f r=%.0f case=%.0f",
                    name ?: @"-", [found componentsJoinedByString:@","], all, l, r, c]);

            NSString *clsName = NSStringFromClass([dev class]);
            [diag appendFormat:@" %@(字段%lu)", clsName.length > 22 ? [clsName substringToIndex:22] : clsName, (unsigned long)found.count];
            wc_lastDiag = diag;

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
            if ([[(name ?: @"") lowercaseString] containsString:@"airpods"]) break;
        }
    } @catch (NSException *e) {
        wc_dbg([NSString stringWithFormat:@"bt exception %@", e.reason]);
        return nil;
    }
    return result;
}

@end
