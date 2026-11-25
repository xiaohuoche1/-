#import "BatteryInfo.h"
#import <IOKit/ps/IOPowerSources.h>
#import <IOKit/ps/IOPSKeys.h>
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

/// 读取当前电池电源字典，找不到返回 nil
- (NSDictionary *)currentBatterySource {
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

- (double)temperatureCelsius {
    @try {
        NSDictionary *src = [self currentBatterySource];
        NSNumber *temp = src[@"Temperature"];
        if (temp) return temp.doubleValue / 10.0;
    } @catch (NSException *e) { }
    return NAN;
}

- (double)chargingPowerW {
    @try {
        NSDictionary *src = [self currentBatterySource];
        NSNumber *voltage = src[@"Voltage"];   // mV
        NSNumber *amperage = src[@"Amperage"]; // mA
        NSNumber *charging = src[@"IsCharging"];
        BOOL isCharging = charging ? charging.boolValue : YES;
        if (voltage && amperage && isCharging) {
            double v = voltage.doubleValue / 1000.0;
            double a = amperage.doubleValue / 1000.0;
            if (a > 0) return v * a;
        }
    } @catch (NSException *e) { }
    return NAN;
}

@end
