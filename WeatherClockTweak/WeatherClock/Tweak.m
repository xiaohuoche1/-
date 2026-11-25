#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "WeatherClockView.h"
#import "WeatherManager.h"
#import "WeatherClockPrefs.h"

/// 面板控制器：管理悬浮卡片窗口、天气加载、偏好刷新、状态栏点击手势挂载
@interface WeatherClockController : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)installTapOnStatusBar;
@end

@implementation WeatherClockController {
    UIWindow *_panelWindow;
    WeatherClockView *_panel;
    UIView *_timeContainer;
    UITapGestureRecognizer *_tap;
    NSTimer *_reinstallTimer;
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

#pragma mark - 诊断黄条（验证通过后移除）

- (void)diag:(NSString *)msg {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIApplication *app = [UIApplication sharedApplication];
        UIWindow *target = nil;
        for (UIWindow *w in app.windows) { if (w.isKeyWindow) { target = w; break; } }
        if (!target) target = app.windows.lastObject;
        if (!target) return;

        UILabel *label = nil;
        for (UIView *v in target.subviews) {
            if (v.tag == 987654) { label = (UILabel *)v; break; }
        }
        if (!label) {
            label = [[UILabel alloc] initWithFrame:CGRectMake(0, 60, target.bounds.size.width, 200)];
            label.tag = 987654;
            label.backgroundColor = [UIColor yellowColor];
            label.textColor = [UIColor blackColor];
            label.textAlignment = NSTextAlignmentCenter;
            label.numberOfLines = 0;
            label.font = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
            [target addSubview:label];
        }
        label.text = msg;
    });
}

#pragma mark - 状态栏视图定位

/// 递归找状态栏本体：类名含 StatusBar、高度较小（约 54），排除可读性遮罩与诊断标签
- (UIView *)statusBarRootInView:(UIView *)view {
    if (!view) return nil;
    if (view.tag == 987654) return nil;
    NSString *cls = NSStringFromClass([view class]);
    if ([cls containsString:@"StatusBar"] && ![cls containsString:@"Legibility"]) {
        CGRect f = view.frame;
        if (f.size.height > 0 && f.size.height <= 64) return view;
    }
    for (UIView *sub in view.subviews) {
        UIView *r = [self statusBarRootInView:sub];
        if (r) return r;
    }
    return nil;
}

/// 仅在状态栏子树内找左上角时间容器：x 靠左、横向较宽、高度较矮
- (UIView *)timeContainerInStatusBar:(UIView *)sb {
    if (!sb) return nil;
    for (UIView *sub in sb.subviews) {
        if (sub.tag == 987654) continue;
        CGRect f = sub.frame;
        if (f.origin.x < 40 && f.size.width >= 100 && f.size.width <= 260 &&
            f.size.height > 0 && f.size.height <= 18) {
            return sub;
        }
    }
    for (UIView *sub in sb.subviews) {
        UIView *r = [self timeContainerInStatusBar:sub];
        if (r) return r;
    }
    return nil;
}

- (UIView *)statusBarRoot {
    UIApplication *app = [UIApplication sharedApplication];
    NSMutableArray *roots = [NSMutableArray array];
    for (UIWindow *w in app.windows) [roots addObject:w];

    // KVC 兜底：状态栏常不在 app.windows 里
    for (NSString *k in @[@"statusBar", @"statusBarWindow", @"_statusBar"]) {
        @try {
            id v = [app valueForKey:k];
            if (v) [roots addObject:v];
        } @catch (NSException *e) { }
    }

    for (id root in roots) {
        if ([root isKindOfClass:[UIView class]]) {
            UIView *sb = [self statusBarRootInView:root];
            if (sb) return sb;
        }
    }
    return nil;
}

- (UIView *)locateTimeContainer {
    UIView *sb = [self statusBarRoot];
    if (!sb) return nil;
    return [self timeContainerInStatusBar:sb];
}

#pragma mark - 挂载点击手势（纯追加，不替换任何系统 IMP）

- (void)startReinstallTimer {
    if (_reinstallTimer) return;
    __weak typeof(self) weakSelf = self;
    _reinstallTimer = [NSTimer scheduledTimerWithTimeInterval:2.0 repeats:YES block:^(NSTimer *t) {
        [weakSelf installTapOnStatusBar];
    }];
}

- (void)installTapOnStatusBar {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            UIView *sb = [self statusBarRoot];
            UIView *c = [self locateTimeContainer];
            if (!sb) { [self diag:@"未找到状态栏本体（重试中）"]; return; }
            if (!c) {
                [self diag:[NSString stringWithFormat:@"状态栏: %@\n未在其内找到时间容器",
                            NSStringFromClass([sb class])]];
                return;
            }

            // 同一容器已挂过则跳过
            if (self->_timeContainer == c && self->_tap != nil) return;

            if (self->_tap) {
                [self->_timeContainer removeGestureRecognizer:self->_tap];
                self->_tap = nil;
            }
            self->_timeContainer = c;

            self->_tap = [[UITapGestureRecognizer alloc] initWithTarget:self
                                                                 action:@selector(handleTap:)];
            self->_tap.numberOfTapsRequired = 1;
            self->_tap.delegate = self;
            c.userInteractionEnabled = YES;
            [c addGestureRecognizer:self->_tap];

            [self diag:[NSString stringWithFormat:@"状态栏: %@\n手势已挂: %@\n%@",
                        NSStringFromClass([sb class]),
                        NSStringFromClass([c class]),
                        NSStringFromCGRect(c.frame)]];
        } @catch (NSException *e) {
            [self diag:[NSString stringWithFormat:@"挂载异常: %@", e.reason ?: @""]];
        }
    });
}

- (void)handleTap:(UITapGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateEnded) {
        [self togglePanel];
    }
}

// 允许与系统手势同时识别，避免互相吞掉
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}

#pragma mark - 卡片面板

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

#pragma mark - 入口

__attribute__((constructor))
static void wc_tweak_enter(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        WeatherClockController *c = [WeatherClockController shared];
        [c installTapOnStatusBar];
        [c startReinstallTimer];
    });
}
