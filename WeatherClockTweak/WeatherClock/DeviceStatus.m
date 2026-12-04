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

+ (nullable NSString *)nextAlarmText {
    @try {
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            dlopen("/System/Library/PrivateFrameworks/MobileTimer.framework/MobileTimer", RTLD_LAZY);
        });

        Class mgrClass = NSClassFromString(@"MTAlarmManager");
        if (!mgrClass) return nil;
        id mgr = [[mgrClass alloc] init];
        if (!mgr) return nil;

        id raw = nil;
        @try { raw = [mgr valueForKey:@"alarms"]; } @catch (NSException *e) { raw = nil; }
        NSArray *alarms = nil;
        if ([raw isKindOfClass:[NSSet class]]) alarms = [(NSSet *)raw allObjects];
        else if ([raw isKindOfClass:[NSArray class]]) alarms = raw;
        if (alarms.count == 0) return nil;

        NSCalendar *cal = [NSCalendar currentCalendar];
        NSDateComponents *nowC = [cal components:(NSCalendarUnitHour | NSCalendarUnitMinute) fromDate:[NSDate date]];
        NSInteger nowMin = nowC.hour * 60 + nowC.minute;

        NSInteger bestDelta = -1;
        NSInteger bestHour = 0, bestMin = 0;
        for (id a in alarms) {
            @try {
                BOOL enabled = NO;
                for (NSString *k in @[@"isEnabled", @"enabled"]) {
                    id v = nil;
                    @try { v = [a valueForKey:k]; } @catch (NSException *e) { v = nil; }
                    if (v) { enabled = [v boolValue]; break; }
                }
                if (!enabled) continue;

                NSInteger h = [[a valueForKey:@"hour"] integerValue];
                NSInteger m = [[a valueForKey:@"minute"] integerValue];
                if (h < 0 || h > 23 || m < 0 || m > 59) continue;

                NSInteger delta = (h * 60 + m) - nowMin;
                if (delta <= 0) delta += 1440;
                if (bestDelta < 0 || delta < bestDelta) {
                    bestDelta = delta;
                    bestHour = h;
                    bestMin = m;
                }
            } @catch (NSException *e) { }
        }
        if (bestDelta < 0) return nil;
        return [NSString stringWithFormat:@"闹钟 %02ld:%02ld", (long)bestHour, (long)bestMin];
    } @catch (NSException *e) {
        return nil;
    }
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
