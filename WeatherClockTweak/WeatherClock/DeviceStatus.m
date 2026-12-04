#import "DeviceStatus.h"
#import <mach/mach.h>
#import <mach/mach_host.h>
#import <dlfcn.h>

@implementation WCDeviceStatus

+ (BOOL)isLowPowerMode {
    @try {
        return [NSProcessInfo processInfo].isLowPowerModeEnabled;
    } @catch (NSException *e) { }
    return NO;
}

+ (BOOL)isPersonalHotspotActive {
    @try {
        Class tele = NSClassFromString(@"SBTelephonyManager");
        id mgr = nil;
        SEL shared = NSSelectorFromString(@"sharedTelephonyManager");
        if (tele && [tele respondsToSelector:shared]) {
            mgr = ((id (*)(id, SEL))[tele methodForSelector:shared])(tele, shared);
        }
        NSArray *sels = @[@"isPersonalHotspotActive", @"isTetheringActive",
                          @"isHotspotActive", @"isInternetTetheringActive"];
        for (NSString *name in sels) {
            SEL s = NSSelectorFromString(name);
            if (mgr && [mgr respondsToSelector:s]) {
                BOOL b = ((BOOL (*)(id, SEL))[mgr methodForSelector:s])(mgr, s);
                if (b) return YES;
            }
        }
    } @catch (NSException *e) { }

    // 兜底：读 com.apple.MobileInternetSharing 的 State（1023 = 开启）
    // SCPreferences 在 iOS SDK 里被标 unavailable，这里用 dlsym 动态取
    @try {
        void *h = dlopen("/System/Library/Frameworks/SystemConfiguration.framework/SystemConfiguration", RTLD_LAZY);
        if (h) {
            typedef struct __SCPreferences *WCPrefsRef;
            typedef WCPrefsRef (*WCCreateFn)(CFAllocatorRef, CFStringRef, CFStringRef);
            typedef CFPropertyListRef (*WCGetFn)(WCPrefsRef, CFStringRef);
            WCCreateFn create = (WCCreateFn)dlsym(h, "SCPreferencesCreate");
            WCGetFn get = (WCGetFn)dlsym(h, "SCPreferencesGetValue");
            if (create && get) {
                WCPrefsRef prefs = create(NULL, CFSTR("WeatherClock"), CFSTR("com.apple.MobileInternetSharing"));
                if (prefs) {
                    BOOL on = NO;
                    CFPropertyListRef v = get(prefs, CFSTR("State"));
                    if (v && CFGetTypeID(v) == CFNumberGetTypeID()) {
                        int st = 0;
                        if (CFNumberGetValue((CFNumberRef)v, kCFNumberIntType, &st)) on = (st == 1023);
                    }
                    CFRelease(prefs);
                    if (on) return YES;
                }
            }
        }
    } @catch (NSException *e) { }
    return NO;
}

static BOOL wc_alarmIsOn(id a) {
    if ([a isKindOfClass:[NSDictionary class]]) {
        NSDictionary *d = (NSDictionary *)a;
        id v = d[@"enabled"] ?: d[@"MTAlarmEnabled"];
        if (!v) return YES;
        return [v boolValue];
    }
    @try {
        id v = nil;
        @try { v = [a valueForKey:@"enabled"]; } @catch (NSException *e) { v = nil; }
        if (v) return [v boolValue];
        SEL s = NSSelectorFromString(@"isEnabled");
        if ([a respondsToSelector:s]) {
            return ((BOOL (*)(id, SEL))[a methodForSelector:s])(a, s);
        }
    } @catch (NSException *e) { }
    return YES;
}

/// 返回闹钟的“当天第几分钟”，解析失败返回 -1
static NSInteger wc_alarmMinutes(id a) {
    NSInteger h = -1, m = -1;
    if ([a isKindOfClass:[NSDictionary class]]) {
        NSDictionary *d = (NSDictionary *)a;
        for (NSString *k in @[@"hour", @"MTAlarmHour", @"Hour"]) {
            id v = d[k]; if (v) { h = [v integerValue]; break; }
        }
        for (NSString *k in @[@"minute", @"MTAlarmMinute", @"Minute"]) {
            id v = d[k]; if (v) { m = [v integerValue]; break; }
        }
    } else {
        @try {
            SEL sh = NSSelectorFromString(@"hour");
            SEL sm = NSSelectorFromString(@"minute");
            if ([a respondsToSelector:sh]) h = [[a valueForKey:@"hour"] integerValue];
            if ([a respondsToSelector:sm]) m = [[a valueForKey:@"minute"] integerValue];
        } @catch (NSException *e) { return -1; }
    }
    if (h < 0 || h > 23 || m < 0 || m > 59) return -1;
    return h * 60 + m;
}

static void wc_collectAlarms(id raw, NSMutableArray *out) {
    if ([raw isKindOfClass:[NSSet class]]) raw = [(NSSet *)raw allObjects];
    if (![raw isKindOfClass:[NSArray class]]) return;
    for (id a in (NSArray *)raw) { if (a) [out addObject:a]; }
}

+ (nullable NSString *)nextAlarmText {
    NSMutableArray *alarms = [NSMutableArray array];
    @try {
        // 1) MobileTimer 私有类：正常情况下最准，被沙盒挡时返回空
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            dlopen("/System/Library/PrivateFrameworks/MobileTimer.framework/MobileTimer", RTLD_LAZY);
        });
        Class mgrClass = NSClassFromString(@"MTAlarmManager");
        if (mgrClass) {
            id mgr = [[mgrClass alloc] init];
            for (NSString *name in @[@"alarmsIncludingSleepAlarms", @"alarms"]) {
                SEL s = NSSelectorFromString(name);
                if (mgr && [mgr respondsToSelector:s]) {
                    @try {
                        id v = ((id (*)(id, SEL))[mgr methodForSelector:s])(mgr, s);
                        wc_collectAlarms(v, alarms);
                    } @catch (NSException *e) { }
                }
            }
            if (alarms.count == 0 && mgr) {
                @try { wc_collectAlarms([mgr valueForKey:@"alarms"], alarms); } @catch (NSException *e) { }
            }
        }

        // 2) 时钟 App 的偏好域（越狱下 SpringBoard 通常可读）
        if (alarms.count == 0) {
            CFPropertyListRef v = CFPreferencesCopyAppValue(CFSTR("alarms"),
                                                            CFSTR("com.apple.mobiletimer"));
            if (v) {
                wc_collectAlarms((__bridge id)v, alarms);
                CFRelease(v);
            }
        }

        // 3) 直接读 plist，键名不确定时模糊扫一遍数组
        if (alarms.count == 0) {
            NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:
                               @"/var/mobile/Library/Preferences/com.apple.mobiletimer.plist"];
            if ([d isKindOfClass:[NSDictionary class]]) {
                wc_collectAlarms(d[@"alarms"], alarms);
                wc_collectAlarms(d[@"Alarms"], alarms);
                if (alarms.count == 0) {
                    for (id key in d) {
                        NSArray *arr = d[key];
                        if (![arr isKindOfClass:[NSArray class]] || arr.count == 0) continue;
                        id first = arr[0];
                        if ([first isKindOfClass:[NSDictionary class]] &&
                            (first[@"hour"] || first[@"MTAlarmHour"])) {
                            wc_collectAlarms(arr, alarms);
                            break;
                        }
                    }
                }
            }
        }
    } @catch (NSException *e) { }

    if (alarms.count == 0) return nil;

    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *nowC = [cal components:(NSCalendarUnitHour | NSCalendarUnitMinute)
                                      fromDate:[NSDate date]];
    NSInteger nowMin = nowC.hour * 60 + nowC.minute;

    NSInteger bestDelta = -1, bestMinOfDay = -1;
    for (id a in alarms) {
        @try {
            if (!wc_alarmIsOn(a)) continue;
            NSInteger mins = wc_alarmMinutes(a);
            if (mins < 0) continue;
            NSInteger delta = mins - nowMin;
            if (delta <= 0) delta += 1440;
            if (bestDelta < 0 || delta < bestDelta) {
                bestDelta = delta;
                bestMinOfDay = mins;
            }
        } @catch (NSException *e) { }
    }
    if (bestMinOfDay < 0) return nil;
    return [NSString stringWithFormat:@"闹钟 %02ld:%02ld",
            (long)(bestMinOfDay / 60), (long)(bestMinOfDay % 60)];
}

+ (nullable NSString *)storageText {
    @try {
        NSDictionary *attr = [[NSFileManager defaultManager] attributesOfFileSystemForPath:@"/var" error:nil];
        NSNumber *freeBytes = attr[NSFileSystemFreeSize];
        if (!freeBytes) return nil;
        double gb = freeBytes.doubleValue / 1024.0 / 1024.0 / 1024.0;
        if (gb >= 100.0) return [NSString stringWithFormat:@"存储 %.0fG", gb];
        return [NSString stringWithFormat:@"存储 %.1fG", gb];
    } @catch (NSException *e) {
        return nil;
    }
}

+ (nullable NSString *)memoryText {
    @try {
        vm_statistics64_data_t stat;
        mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
        kern_return_t kr = host_statistics64(mach_host_self(), HOST_VM_INFO64, (host_info64_t)&stat, &count);
        if (kr != KERN_SUCCESS) return nil;
        double pageSize = (double)vm_page_size;
        double freeMB = (stat.free_count + stat.inactive_count) * pageSize / 1024.0 / 1024.0;
        if (freeMB >= 1024.0) return [NSString stringWithFormat:@"内存 %.1fG", freeMB / 1024.0];
        return [NSString stringWithFormat:@"内存 %.0fM", freeMB];
    } @catch (NSException *e) {
        return nil;
    }
}

@end
