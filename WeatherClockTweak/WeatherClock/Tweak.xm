// WCProbe 最小探针：仅验证 dylib 是否被 ELleKit 注入、constructor 是否执行。
// 不含任何 %hook、业务视图、私有框架引用。
#import <UIKit/UIKit.h>

%ctor {
    @autoreleasepool {
        NSString *line = [NSString stringWithFormat:@"PROBE-OK %@\n", [NSDate date]];
        NSArray *paths = @[
            @"/var/mobile/Documents/wc_inject_marker.txt",
            @"/tmp/wc_inject_marker.txt",
            @"/var/mobile/Library/wc_inject_marker.txt"
        ];
        for (NSString *p in paths) {
            [line writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
        }
        NSLog(@"[WCProbe] constructor entered");
    }
}
