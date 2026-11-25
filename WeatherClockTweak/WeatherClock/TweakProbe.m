#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// 隔离探针：不使用 logos(%hook/%init)，不引用任何 substrate 符号。
// 仅验证 ELleKit 能否把一个纯系统库 dylib 注入 SpringBoard。
// ctor 进入即写三处标记，并记录进程名/可执行路径/状态栏类是否存在。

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

        for (NSString *cls in @[@"StatusBarStringView",
                                @"SBStatusBarTimeItemView",
                                @"SBStatusBarTimeItem",
                                @"UIStatusBarTimeItemView",
                                @"SBStatusBar"]) {
            [probe appendFormat:@"%@=%d ", cls, (NSClassFromString(cls) != nil)];
        }
        [probe appendString:@"\n"];

        wc_write_marker(probe);
    }
}
