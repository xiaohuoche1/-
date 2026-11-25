#import <UIKit/UIKit.h>
#import "WeatherClockView.h"
#import "WeatherManager.h"
#import "WeatherClockPrefs.h"

/// 面板控制器：管理悬浮卡片窗口、天气加载、偏好刷新
@interface WeatherClockController : NSObject
+ (instancetype)shared;
- (void)togglePanel;
@end

@implementation WeatherClockController {
    UIWindow *_panelWindow;
    WeatherClockView *_panel;
}

+ (instancetype)shared {
    static WeatherClockController *inst;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[self alloc] init]; });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [[NSNotificationCenter defaultCenter] addObserver:self
                                               selector:@selector(preferencesChanged)
                                                   name:NSUserDefaultsDidChangeNotification
                                                 object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)togglePanel {
    if (_panelWindow && !_panelWindow.hidden) {
        [self hidePanel];
    } else {
        [self showPanel];
    }
}

- (void)showPanel {
    if (!_panelWindow) {
        _panelWindow = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        _panelWindow.windowLevel = UIWindowLevelStatusBar + 1;
        _panelWindow.backgroundColor = [UIColor clearColor];
        _panelWindow.rootViewController = [UIViewController new];

        _panel = [[WeatherClockView alloc] initWithFrame:CGRectZero];
        [_panelWindow addSubview:_panel];
        _panel.translatesAutoresizingMaskIntoConstraints = NO;
        [NSLayoutConstraint activateConstraints:@[
            [_panel.centerXAnchor constraintEqualToAnchor:_panelWindow.centerXAnchor],
            [_panel.topAnchor constraintEqualToAnchor:_panelWindow.safeAreaLayoutGuide.topAnchor constant:60],
            [_panel.widthAnchor constraintEqualToConstant:320],
        ]];
    }
    [self reloadWeather];
    [_panel refreshPreferences];
    [_panel startTicker];
    _panelWindow.hidden = NO;
}

- (void)hidePanel {
    _panelWindow.hidden = YES;
    [_panel stopTicker];
}

- (void)reloadWeather {
    if (![WCPPrefs boolForKey:kWCShowWeather default:YES]) return;
    __weak typeof(self) weakSelf = self;
    [[WeatherManager shared] requestLocationAndWeather:^(WCCurrentCondition *cond, NSError *err) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf) [strongSelf->_panel setCurrentCondition:cond];
    }];
}

- (void)preferencesChanged {
    if (_panel) [_panel refreshPreferences];
}

@end

#pragma mark - 状态栏时间点击

// 说明：状态栏时间视图的类名随系统版本变化。
// 常见为 SBStatusBarTimeItemView（iOS 13+）；若你的版本类名不同，
// 可在 SpringBoard 头文件/运行时里确认后替换下面的 hook 类名。
%hook SBStatusBarTimeItemView

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    %orig;
    [[WeatherClockController shared] togglePanel];
}

%end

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

%ctor {
    @autoreleasepool {
        // A：ctor 刚进入即落盘。若 respring 后本标记仍不存在，说明 dylib 根本没被注入；
        // 若存在，则证明 dylib 已加载执行。
        NSMutableString *probe = [NSMutableString stringWithFormat:@"A enter ctor %@\n", [NSDate date]];
        for (NSString *cls in @[@"SBStatusBarTimeItemView",
                                @"SBStatusBarTimeItem",
                                @"UIStatusBarTimeItemView",
                                @"SBStatusBar"]) {
            [probe appendFormat:@"%@=%d ", cls, (NSClassFromString(cls) != nil)];
        }
        [probe appendString:@"\n"];
        WCWriteMarker(probe);
        NSLog(@"[WeatherClock] ctor entered");

        @try {
            %init;
        } @catch (NSException *e) {
            NSString *b = [NSString stringWithFormat:@"B init exception: %@\n", e.reason ?: @""];
            WCWriteMarker(b);
            NSLog(@"[WeatherClock] init exception: %@", e.reason);
            return;
        }

        WCWriteMarker([NSString stringWithFormat:@"B init ok %@\n", [NSDate date]]);
        NSLog(@"[WeatherClock] dylib injected into SpringBoard, init ok");
    }
}
