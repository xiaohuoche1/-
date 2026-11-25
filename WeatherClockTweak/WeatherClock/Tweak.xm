#import <UIKit/UIKit.h>

// 最小加载探针：仅验证 dylib 是否被 SpringBoard 注入。
// ctor 进入即写三路径标记；hook 类名先对齐参考插件 StatusBarStringView。

static void WCWriteMarker(NSString *content) {
    NSArray *paths = @[
        @"/var/mobile/Documents/wc_inject_marker.txt",
        @"/tmp/wc_inject_marker.txt",
        @"/var/mobile/Library/wc_inject_marker.txt"
    ];
    for (NSString *p in paths) {
        [content writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
}

%hook StatusBarStringView

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    %orig;
}

%end

%ctor {
    @autoreleasepool {
        NSMutableString *probe = [NSMutableString stringWithFormat:@"A enter ctor %@\n", [NSDate date]];
        for (NSString *cls in @[@"StatusBarStringView",
                                @"SBStatusBarTimeItemView",
                                @"SBStatusBarTimeItem",
                                @"UIStatusBarTimeItemView",
                                @"SBStatusBar"]) {
            [probe appendFormat:@"%@=%d ", cls, (NSClassFromString(cls) != nil)];
        }
        [probe appendString:@"\n"];
        WCWriteMarker(probe);
        NSLog(@"[WeatherClock] ctor entered");

        %init;

        WCWriteMarker([NSString stringWithFormat:@"B init ok %@\n", [NSDate date]]);
        NSLog(@"[WeatherClock] dylib injected into SpringBoard, init ok");
    }
}
