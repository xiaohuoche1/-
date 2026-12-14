#import "BatteryInfo.h"
#import <UIKit/UIKit.h>
#import <IOKit/ps/IOPowerSources.h>
#import <IOKit/ps/IOPSKeys.h>
#import <IOKit/IOKitLib.h>
#import <math.h>

@interface BatteryInfo ()
@property (nonatomic, copy) NSDictionary *lastSource;
@end

@implementation BatteryInfo

+ (instancetype)shared {
    static BatteryInfo *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

/// 路径一：IOPS 电源字典
- (NSDictionary *)iopsBattery {
    CFTypeRef blob = IOPSCopyPowerSourcesInfo();
    if (!blob) return nil;

    CFArrayRef list = IOPSCopyPowerSourcesList(blob);
    NSDictionary *battery = nil;

    if (list && CFArrayGetCount(list) > 0) {
        for (CFIndex i = 0; i < CFArrayGetCount(list); i++) {
            CFTypeRef ps = CFArrayGetValueAtIndex(list, i);
            CFDictionaryRef info = IOPSGetPowerSourceDescription(blob, ps);
            if (!info) continue;
            NSString *type = (__bridge NSString *)CFDictionaryGetValue(info, CFSTR("Type"));
            if ([type isEqualToString:@"Internal Battery"] || type == nil) {
                battery = (__bridge NSDictionary *)info;
                break;
            }
        }
    }

    if (list) CFRelease(list);
    CFRelease(blob);
    return battery;
}

/// 路径二：直接遍历 IOKit 电源服务注册表读取电池属性
- (NSDictionary *)ioServiceBattery {
    io_iterator_t iter = 0;
    CFMutableDictionaryRef match = IOServiceMatching("IOPMPowerSource");
    if (!match) return nil;

    NSDictionary *found = nil;
    if (IOServiceGetMatchingServices(0, match, &iter) == KERN_SUCCESS) {
        io_service_t svc;
        while ((svc = IOIteratorNext(iter)) != 0) {
            CFMutableDictionaryRef props = NULL;
            if (IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS && props) {
                NSDictionary *d = (__bridge NSDictionary *)props;
                if (d[@"Temperature"] != nil || d[@"Voltage"] != nil || d[@"Amperage"] != nil) {
                    found = d;
                    CFRelease(props);
                    IOObjectRelease(svc);
                    break;
                }
                CFRelease(props);
            }
            IOObjectRelease(svc);
        }
        IOObjectRelease(iter);
    }
    return found;
}

/// 合并两条路径：优先 IOPS，取不到再用 IOKit
- (NSDictionary *)currentBatterySource {
    @try {
        NSDictionary *src = [self iopsBattery];
        if (src && (src[@"Temperature"] != nil || src[@"Voltage"] != nil)) return src;
        return [self ioServiceBattery];
    } @catch (NSException *e) {
        return nil;
    }
}

/// 按候选键名顺序取第一个非空数值
- (NSNumber *)valueForKey:(NSDictionary *)src keys:(NSArray<NSString *> *)keys {
    for (NSString *k in keys) {
        NSNumber *n = src[k];
        if (n) return n;
    }
    return nil;
}

- (NSInteger)batteryPercent {
    @try {
        UIDevice *dev = [UIDevice currentDevice];
        dev.batteryMonitoringEnabled = YES;
        float lv = dev.batteryLevel;
        if (lv >= 0.0f && lv <= 1.0f) return (NSInteger)lround(lv * 100.0);
        NSDictionary *src = [self currentBatterySource];
        NSNumber *cur = src[@"Current Capacity"] ?: src[@"CurrentCapacity"];
        if (cur && cur.doubleValue > 0) {
            double v = cur.doubleValue;
            return (NSInteger)lround(v > 1.0 ? v : v * 100.0);
        }
    } @catch (NSException *e) { }
    return -1;
}

- (NSInteger)minutesToFull {
    @try {
        if (![self isCharging]) return -1;
        double p = [self chargingPowerW];
        if (isnan(p) || p <= 0.05) return -1;

        NSInteger pct = [self batteryPercent];
        if (pct < 0) return -1;
        if (pct >= 100) return 0;

        NSDictionary *src = [self currentBatterySource];
        NSNumber *cap = src[@"AppleRawMaxCapacity"] ?: src[@"NominalChargeCapacity"]
                        ?: src[@"DesignCapacity"] ?: src[@"BatteryCapacity"];
        double mah = cap ? cap.doubleValue : 4400.0;
        if (mah < 1000.0 || mah > 12000.0) mah = 4400.0;   // 过滤掉「百分比」型字段

        NSNumber *volt = [self valueForKey:src keys:@[@"Voltage", @"VoltageNow", @"BatteryVoltage"]];
        double v = volt ? volt.doubleValue / 1000.0 : 3.87;
        if (v < 2.5 || v > 5.5) v = 3.87;

        double needWh = (1.0 - pct / 100.0) * (mah / 1000.0) * v;
        double hours = needWh / (p * 0.85);      // 按 85% 充电效率折算
        double mins = hours * 60.0;
        if (mins < 1.0) return 0;
        if (mins > 300.0) return 300;
        return (NSInteger)lround(mins);
    } @catch (NSException *e) { }
    return -1;
}

- (double)chargingCurrentA {
    @try {
        NSDictionary *src = [self currentBatterySource];
        NSNumber *cur = [self valueForKey:src keys:@[@"Amperage", @"Current", @"AmperageNow", @"CurrentAmperage"]];
        if (!cur) return NAN;
        double a = fabs(cur.doubleValue) / 1000.0;   // mA -> A
        if (a <= 0.0 || a > 20.0) return NAN;
        return a;
    } @catch (NSException *e) { }
    return NAN;
}

- (NSInteger)cycleCount {
    @try {
        NSDictionary *src = [self currentBatterySource];
        NSNumber *c = src[@"CycleCount"] ?: src[@"Cycle Count"];
        if (!c) c = [self ioServiceBattery][@"CycleCount"];
        if (!c) return -1;
        return c.integerValue;
    } @catch (NSException *e) { }
    return -1;
}

- (double)temperatureCelsius {
    @try {
        NSDictionary *src = [self currentBatterySource];

        // 优先 VirtualTemperature：这台机型上它才是电池温度，单位 0.1K；
        // 「Temperature」在部分机型给的是充电芯片/热点附近的值，冷天会明显偏高
        NSNumber *vt = src[@"VirtualTemperature"];
        if (vt) {
            double rv = vt.doubleValue;
            double c = rv / 10.0 - 273.15;          // 0.1K -> °C
            if (c > -30.0 && c < 60.0) return c;
            double c2 = rv / 10.0;                   // 少数机型直接 0.1°C
            if (c2 > -30.0 && c2 < 60.0) return c2;
            double c3 = rv / 100.0;
            if (c3 > -30.0 && c3 < 60.0) return c3;
        }

        NSNumber *temp = src[@"Temperature"] ?: src[@"TemperatureInCelsius"];
        if (!temp) return NAN;
        double raw = temp.doubleValue;
        // 单位可能是 0.1°C、0.01°C，或已经是摄氏度；在合理区间 [-30, 60] 内取第一个成立的换算
        double t1 = raw / 10.0;
        double t2 = raw / 100.0;
        double t = isnan(t1) ? NAN : t1;
        if (t1 >= -30.0 && t1 <= 60.0) t = t1;
        else if (t2 >= -30.0 && t2 <= 60.0) t = t2;
        else if (raw >= -30.0 && raw <= 60.0) t = raw;
        if (t > 60.0 || t < -30.0) return NAN;
        return t;
    } @catch (NSException *e) { }
    return NAN;
}

/// 温度诊断：把各来源的原始键值全列出来，方便对照哪个才是电池温度
- (NSString *)temperatureDiagnostics {
    NSMutableString *out = [NSMutableString string];
    double shown = [self temperatureCelsius];
    [out appendFormat:@"卡片当前显示：%@\n", isnan(shown) ? @"读不到" : [NSString stringWithFormat:@"%.1f°C", shown]];

    NSDictionary *iops = [self iopsBattery];
    [out appendString:@"\n[IOPS 内部电池字典]\n"];
    if (iops) {
        NSArray *keys = @[@"Temperature", @"VirtualTemperature", @"Voltage", @"Amperage",
                          @"Current Capacity", @"IsCharging", @"ExternalConnected"];
        for (NSString *k in keys) {
            id v = iops[k];
            [out appendFormat:@"  %@ = %@\n", k, v ?: @"—"];
        }
        NSNumber *t = iops[@"Temperature"];
        if (t) {
            [out appendFormat:@"  换算: /10 = %.1f  /100 = %.1f\n",
                              t.doubleValue / 10.0, t.doubleValue / 100.0];
        }
        NSNumber *v = iops[@"VirtualTemperature"];
        if (v) {
            [out appendFormat:@"  换算: /10-273.15 = %.1f  /10 = %.1f\n",
                              v.doubleValue / 10.0 - 273.15, v.doubleValue / 10.0];
        }
    } else {
        [out appendString:@"  取不到\n"];
    }

    io_iterator_t iter = 0;
    CFMutableDictionaryRef match = IOServiceMatching("IOPMPowerSource");
    if (match && IOServiceGetMatchingServices(0, match, &iter) == KERN_SUCCESS) {
        io_service_t svc;
        NSInteger idx = 0;
        while ((svc = IOIteratorNext(iter)) != 0) {
            CFMutableDictionaryRef props = NULL;
            if (IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS && props) {
                NSDictionary *d = (__bridge NSDictionary *)props;
                [out appendFormat:@"\n[IORegistry 实例 %ld]\n", (long)idx++];
                NSArray *keys = @[@"Temperature", @"VirtualTemperature", @"Voltage", @"Amperage"];
                for (NSString *k in keys) {
                    id v = d[k];
                    [out appendFormat:@"  %@ = %@\n", k, v ?: @"—"];
                }
                CFRelease(props);
            }
            IOObjectRelease(svc);
        }
        IOObjectRelease(iter);
    }
    return out;
}

/// 当前是否处于充电状态
- (BOOL)isCharging {
    @try {
        // 优先用系统 UIDevice 电池状态，比 IOKit 键名可靠
        UIDevice *dev = [UIDevice currentDevice];
        dev.batteryMonitoringEnabled = YES;
        UIDeviceBatteryState state = dev.batteryState;
        if (state == UIDeviceBatteryStateCharging || state == UIDeviceBatteryStateFull) return YES;
        if (state == UIDeviceBatteryStateUnplugged) return NO;

        // Unknown 时兜底读 IOKit 字典
        NSDictionary *src = [self currentBatterySource];
        if (!src) return NO;
        NSNumber *charging = src[@"IsCharging"] ?: src[@"ExternalChargeCapable"];
        if (charging) return charging.boolValue;
        NSNumber *amperage = [self valueForKey:src keys:@[@"Amperage", @"Current", @"AmperageNow", @"CurrentAmperage"]];
        if (amperage) return fabs(amperage.doubleValue) / 1000.0 > 0.05;
        return NO;
    } @catch (NSException *e) { }
    return NO;
}

- (double)chargingPowerW {
    @try {
        NSDictionary *src = [self currentBatterySource];
        if (!src) return NAN;
        // 未充电时不计算功率，避免自放电噪声显示成小功率
        if (![self isCharging]) return NAN;

        // 优先读取字典里直接给出的功率字段（单位 W）
        NSArray *powerKeys = @[@"Power", @"Wattage", @"ChargingPower", @"PowerW", @"ExternalChargePower"];
        for (NSString *k in powerKeys) {
            NSNumber *p = src[k];
            if (p) {
                double w = p.doubleValue;
                if (w > 0.01) return w;
            }
        }

        // 否则用电池端电压 × 电流估算（补全不同系统版本的候选键名）
        NSNumber *voltage = [self valueForKey:src keys:@[@"Voltage", @"VoltageNow", @"BatteryVoltage"]];
        NSNumber *amperage = [self valueForKey:src keys:@[@"Amperage", @"Current", @"AmperageNow", @"CurrentAmperage"]];
        if (voltage && amperage) {
            double v = voltage.doubleValue / 1000.0;
            double a = fabs(amperage.doubleValue) / 1000.0;
            if (v > 0 && a > 0.001) return v * a;
        }
    } @catch (NSException *e) { }
    return NAN;
}

@end
