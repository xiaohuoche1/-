#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// 隔离探针：不使用 logos(%hook/%init)，不引用任何 substrate 符号。
// 验证 ELleKit 能否把一个纯系统库 dylib 注入 SpringBoard。
// 留证渠道：
//   渠道1：写三处文件标记（原有路径）。
//   渠道2：主队列在顶层 window 加一个固定文字标签（不依赖文件系统可见性，规避 SB 沙箱文件隔离造成的假阴性）。

extern int _NSGetExecutablePath(char *buf, uint32_t *bufsize);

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

static void wc_show_probe_label(NSString *probeText) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIApplication *app = [UIApplication sharedApplication];
        UIWindow *target = nil;
        for (UIWindow *w in app.windows) {
            if (w.isKeyWindow) { target = w; break; }
        }
        if (!target) target = app.windows.lastObject;
        if (!target) return;

        // 避免重复添加
        for (UIView *v in target.subviews) {
            if (v.tag == 987654) { return; }
        }

        UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(0, 50, target.bounds.size.width, 44)];
        label.tag = 987654;
        label.text = @"WC PROBE 已注入";
        label.font = [UIFont boldSystemFontOfSize:20];
        label.textColor = [UIColor blackColor];
        label.backgroundColor = [UIColor yellowColor];
        label.textAlignment = NSTextAlignmentCenter;
        label.numberOfLines = 0;
        [target addSubview:label];

        // 顺带把探测到的类名写到第二个标记，便于后续核对正确 hook 类名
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

        NSMutableArray *existing = [NSMutableArray array];
        for (NSString *cls in @[@"StatusBarStringView",
                                @"SBStatusBarTimeItemView",
                                @"SBStatusBarTimeItem",
                                @"UIStatusBarTimeItemView",
                                @"SBStatusBar"]) {
            BOOL exists = (NSClassFromString(cls) != nil);
            if (exists) [existing addObject:cls];
            [probe appendFormat:@"%@=%d ", cls, exists];
        }
        [probe appendString:@"\n"];
        [probe appendFormat:@"existing classes: %@\n", existing];

        wc_write_marker(probe);
        wc_show_probe_label(probe);
    }
}
