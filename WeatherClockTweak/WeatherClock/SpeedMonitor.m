#import "SpeedMonitor.h"

@interface SpeedMonitor ()
@property (nonatomic, strong) NSTimer *timer;
@property (nonatomic, assign) long long lastRx;
@property (nonatomic, assign) long long lastTx;
@end

@implementation SpeedMonitor

- (void)start {
    [self stop];
    NSDictionary *bytes = [self currentBytes];
    self.lastRx = [bytes[@"rx"] longLongValue];
    self.lastTx = [bytes[@"tx"] longLongValue];

    self.timer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES
                                                  block:^(NSTimer * _Nonnull t) {
        NSDictionary *now = [self currentBytes];
        long long rx = [now[@"rx"] longLongValue];
        long long tx = [now[@"tx"] longLongValue];
        long long down = rx - self.lastRx;
        long long up   = tx - self.lastTx;
        self.lastRx = rx;
        self.lastTx = tx;
        if (self.onUpdate) {
            self.onUpdate([self formatSpeed:up], [self formatSpeed:down]);
        }
    }];
}

- (void)stop {
    [self.timer invalidate];
    self.timer = nil;
}

/// 读取所有非回环接口的接收 / 发送累计字节
- (NSDictionary<NSString *, NSNumber *> *)currentBytes {
    NSString *content = [NSString stringWithContentsOfFile:@"/proc/net/dev"
                                                  encoding:NSUTF8StringEncoding
                                                     error:nil];
    long long rx = 0, tx = 0;
    NSArray *lines = [content componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    for (NSString *line in lines) {
        if ([line rangeOfString:@":"].location == NSNotFound) continue;
        NSArray *pair = [line componentsSeparatedByString:@":"];
        if (pair.count < 2) continue;
        NSString *iface = [pair[0] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([iface isEqualToString:@"lo"]) continue;

        NSArray *fields = [pair[1] componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSMutableArray *nums = [NSMutableArray array];
        for (NSString *f in fields) {
            if (f.length) [nums addObject:f];
        }
        if (nums.count >= 9) {
            rx += [nums[0] longLongValue];
            tx += [nums[8] longLongValue];
        }
    }
    return @{@"rx": @(rx), @"tx": @(tx)};
}

- (NSString *)formatSpeed:(long long)bytes {
    if (bytes < 0) bytes = 0;
    if (bytes < 1024) return [NSString stringWithFormat:@"%lld B/s", bytes];
    if (bytes < 1024 * 1024) return [NSString stringWithFormat:@"%.1f KB/s", bytes / 1024.0];
    return [NSString stringWithFormat:@"%.1f MB/s", bytes / (1024.0 * 1024.0)];
}

- (void)dealloc {
    [self stop];
}

@end
