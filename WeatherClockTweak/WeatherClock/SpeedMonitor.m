#import "SpeedMonitor.h"
#include <ifaddrs.h>
#include <net/if.h>
#include <sys/socket.h>
#include <sys/ioctl.h>
#include <unistd.h>
#include <string.h>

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
/// 优先用 socket + ioctl SIOCGIFDATA 取 if_data（iOS 上 ifa_data 常为空），失败再退回 ifa_data
- (NSDictionary<NSString *, NSNumber *> *)currentBytes {
    long long rx = 0, tx = 0;
    struct ifaddrs *ifap = NULL;
    if (getifaddrs(&ifap) != 0 || ifap == NULL) {
        return @{@"rx": @(rx), @"tx": @(tx)};
    }

    int sock = socket(AF_INET, SOCK_DGRAM, 0);

    for (struct ifaddrs *ifa = ifap; ifa != NULL; ifa = ifa->ifa_next) {
        if (ifa->ifa_addr == NULL) continue;
        if (ifa->ifa_flags & IFF_LOOPBACK) continue;
        if (!(ifa->ifa_flags & IFF_UP)) continue;

        struct if_data d;
        memset(&d, 0, sizeof(d));
        BOOL got = NO;

        if (sock >= 0) {
            struct ifreq ifr;
            memset(&ifr, 0, sizeof(ifr));
            strncpy(ifr.ifr_name, ifa->ifa_name, IFNAMSIZ - 1);
            ifr.ifr_data = (caddr_t)&d;
            if (ioctl(sock, SIOCGIFDATA, &ifr) == 0) got = YES;
        }
        if (!got && ifa->ifa_data != NULL) {
            d = *(struct if_data *)ifa->ifa_data;
            got = YES;
        }
        if (!got) continue;

        rx += (long long)d.ifi_ibytes;
        tx += (long long)d.ifi_obytes;
    }

    if (sock >= 0) close(sock);
    freeifaddrs(ifap);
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
