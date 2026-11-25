#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// 类名探测探针：不使用 logos/substrate。
// 注入后把候选状态栏时间类的存在性、命中的点击响应方法，直接显示到桌面标签上
// （文件标记会被 SB 沙箱隔离，故探测结果走 UI 标签读取）。

extern int _NSGetExecutablePath(char *buf, uint32_t *bufsize);

static NSArray<NSString *> *WCProbeClasses(void) {
    return @[
        @"StatusBarStringView",
        @"SBStatusBarTimeItemView",
        @"SBStatusBarTimeItem",
        @"UIStatusBarTimeItemView",
        @"SBStatusBar",
        @"SBStatusBarTimeItemLabel",
    ];
}

static BOOL WCIsTapSelector(NSString *selName) {
    NSArray *keys = @[@"touchesBegan", @"touchesEnded", @"touchesMoved",
                      @"Tap", @"tap", @"Gesture", @"gesture",
                      @"longPress", @"LongPress", @"handleTap", @"onTap"];
    for (NSString *k in keys) {
        if ([selName containsString:k]) return YES;
    }
    return NO;
}

static void wc_write_marker(NSString *content) {
    NSArray *paths = @[
        @"/var/mobile/Documents/wc_inject_marker.txt",
        @"/tmp/wc_inject_marker.txt",
        @"/var/mobile/Library/wc_inject_marker.txt"
    ];
    for (NSString *p in paths) {
        [content writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
}

static void wc_show_probe_label(NSString *probeText, NSArray<NSString *> *labelLines) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIApplication *app = [UIApplication sharedApplication];
        UIWindow *target = nil;
        for (UIWindow *w in app.windows) {
            if (w.isKeyWindow) { target = w; break; }
        }
        if (!target) target = app.windows.lastObject;
        if (!target) return;

        for (UIView *v in target.subviews) {
            if (v.tag == 987654) { return; }
        }

        UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(0, 60, target.bounds.size.width, 120)];
        label.tag = 987654;
        label.text = [labelLines componentsJoinedByString:@"\n"];
        label.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        label.textColor = [UIColor blackColor];
        label.backgroundColor = [UIColor yellowColor];
        label.textAlignment = NSTextAlignmentCenter;
        label.numberOfLines = 0;
        [target addSubview:label];

        wc_write_marker(probeText);
    });
}

__attribute__((constructor))
static void wc_probe_enter(void) {
    @autoreleasepool {
        NSMutableString *probe = [NSMutableString string];
        [probe appendFormat:@"probe ctor entered: %@\n", [NSDate date]];

        const char *pn = getprogname();
        [probe appendFormat:@"progname=%s\n", pn ? pn : "(null)"];

        char exepath[1024];
        uint32_t sz = sizeof(exepath);
        if (_NSGetExecutablePath(exepath, &sz) == 0) {
            [probe appendFormat:@"exepath=%s\n", exepath];
        }

        NSMutableArray *labelLines = [NSMutableArray array];
        [labelLines addObject:@"WC PROBE 已注入"];

        for (NSString *clsName in WCProbeClasses()) {
            Class cls = NSClassFromString(clsName);
            BOOL exists = (cls != nil);
            [probe appendFormat:@"%s=%d ", clsName.UTF8String, exists];

            if (exists) {
                NSMutableArray *tapMethods = [NSMutableArray array];
                unsigned int count = 0;
                Method *methods = class_copyMethodList(cls, &count);
                for (unsigned int i = 0; i < count; i++) {
                    NSString *sel = NSStringFromSelector(method_getName(methods[i]));
                    if (WCIsTapSelector(sel)) [tapMethods addObject:sel];
                }
                free(methods);
                [probe appendFormat:@"tapMethods=%@\n", tapMethods];
                [labelLines addObject:[NSString stringWithFormat:@"✓ %@  %@", clsName, tapMethods]];
            } else {
                [labelLines addObject:[NSString stringWithFormat:@"✗ %@", clsName]];
            }
        }
        [probe appendString:@"\n"];

        wc_show_probe_label(probe, labelLines);
    }
}
