#import <UIKit/UIKit.h>
#import "WeatherClockView.h"
#import "WeatherManager.h"
#import "WeatherClockPrefs.h"

#pragma mark - 层叠窗口

/// 状态栏之上的透明窗口：只拦截时间区域与卡片区域的触摸，其余位置放行给系统
@interface WCCatcherWindow : UIWindow
@property (nonatomic, weak) UIView *tapRegion;
@property (nonatomic, weak) UIView *panelView;
@property (nonatomic, assign) CGPoint lastPoint;
@property (nonatomic, assign) BOOL lastInTap;
@property (nonatomic, assign) NSInteger hitCount;
@end

@implementation WCCatcherWindow

/// 不抢占键盘焦点
- (BOOL)canBecomeKeyWindow { return NO; }

- (BOOL)wc_pointInside:(UIView *)view point:(CGPoint)point {
    if (!view || view.hidden || view.alpha < 0.01 || !view.superview) return NO;
    CGPoint p = [view convertPoint:point fromView:nil];  // nil = 窗口坐标系
    return CGRectContainsPoint(view.bounds, p);
}

/// 只有落在时间区或卡片上才拦截，其他触摸交给下层窗口
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    BOOL inTap = [self wc_pointInside:self.tapRegion point:point];
    BOOL inPanel = [self wc_pointInside:self.panelView point:point];
    self.lastPoint = point;
    self.lastInTap = inTap;
    self.hitCount++;
    if (!inTap && !inPanel) return nil;
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit == self) return nil;
    return hit;
}

@end

#pragma mark - 控制器

@interface WeatherClockController : NSObject
+ (instancetype)shared;
- (void)startup;
@end

@implementation WeatherClockController {
    WCCatcherWindow *_win;
    UIView *_catcher;
    UITapGestureRecognizer *_tap;
    WeatherClockView *_panel;
    NSTimer *_probeTimer;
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

#pragma mark 临时诊断标记

- (void)diag:(NSString *)msg {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIApplication *app = [UIApplication sharedApplication];
        UIWindow *target = nil;
        for (UIWindow *w in app.windows) {
            if (w != self->_win && w.isKeyWindow) { target = w; break; }
        }
        if (!target) {
            for (UIWindow *w in app.windows) { if (w != self->_win) { target = w; break; } }
        }
        if (!target) return;

        UILabel *label = nil;
        for (UIView *v in target.subviews) {
            if (v.tag == 987654) { label = (UILabel *)v; break; }
        }
        if (!label) {
            label = [[UILabel alloc] initWithFrame:CGRectMake(0, 60, target.bounds.size.width, 120)];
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

#pragma mark 启动

- (void)startup {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        @try { [self setupOverlay]; }
        @catch (NSException *e) {
            [self diag:[NSString stringWithFormat:@"启动异常: %@", e.reason ?: @""]];
        }
    });
}

- (void)setupOverlay {
    if (_win) return;

    // 优先挂到当前活跃的 UIWindowScene，否则退回 initWithFrame
    UIWindowScene *scene = nil;
    for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]]) continue;
        if (s.activationState == UISceneActivationStateForegroundActive) { scene = (UIWindowScene *)s; break; }
        if (!scene) scene = (UIWindowScene *)s;
    }

    if (scene) {
        _win = [[WCCatcherWindow alloc] initWithWindowScene:scene];
        _win.frame = scene.coordinateSpace.bounds;
    } else {
        _win = [[WCCatcherWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    }

    _win.windowLevel = UIWindowLevelStatusBar + 2;
    _win.backgroundColor = [UIColor clearColor];
    _win.rootViewController = [UIViewController new];
    _win.rootViewController.view.backgroundColor = [UIColor clearColor];

    // 时间区域：居中贴合状态栏时间文字（临时红底便于确认位置）
    _catcher = [[UIView alloc] initWithFrame:CGRectMake(12, 4, 100, 38)];
    _catcher.backgroundColor = [UIColor colorWithRed:1 green:0 blue:0 alpha:0.35];
    _catcher.userInteractionEnabled = YES;
    _tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
    _tap.numberOfTapsRequired = 1;
    [_catcher addGestureRecognizer:_tap];
    [_win.rootViewController.view addSubview:_catcher];

    _win.tapRegion = _catcher;
    _win.hidden = NO;

    [self diag:[NSString stringWithFormat:@"窗口就绪 scene=%@ lv=%.0f\n区=%@ hidden=%d",
                scene ? @"有" : @"无", _win.windowLevel,
                NSStringFromCGRect(_catcher.frame), (int)_win.hidden]];

    __weak typeof(self) weakSelf = self;
    _probeTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
        __strong typeof(weakSelf) s = weakSelf;
        if (!s || !s->_win) return;
        [s diag:[NSString stringWithFormat:@"hitTest次数=%ld\n点=(%.0f,%.0f) inTap=%d 区=%@",
                 (long)s->_win.hitCount, s->_win.lastPoint.x, s->_win.lastPoint.y,
                 (int)s->_win.lastInTap, NSStringFromCGRect(s->_catcher.frame)]];
    }];
}

#pragma mark 点击

- (void)handleTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded) return;
    [self diag:@"点击已收到，准备弹出"];
    [self togglePanel];
}

#pragma mark 卡片

- (void)togglePanel {
    if (_panel && !_panel.hidden) [self hidePanel];
    else [self showPanel];
}

- (void)showPanel {
    @try {
        UIView *root = _win.rootViewController.view;

        if (!_panel) {
            _panel = [[WeatherClockView alloc] initWithFrame:CGRectZero];
            _panel.translatesAutoresizingMaskIntoConstraints = NO;
            [root addSubview:_panel];
            [NSLayoutConstraint activateConstraints:@[
                [_panel.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:12],
                [_panel.topAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.topAnchor constant:42],
                [_panel.widthAnchor constraintEqualToConstant:260],
            ]];
            _win.panelView = _panel;
        }
        _panel.hidden = NO;
        [self reloadWeather];
        [_panel refreshPreferences];
        [_panel startTicker];
    } @catch (NSException *e) {
        [self diag:[NSString stringWithFormat:@"弹出异常: %@", e.reason ?: @""]];
    }
}

- (void)hidePanel {
    _panel.hidden = YES;
    [_panel stopTicker];
}

- (void)reloadWeather {
    if (![WCPPrefs boolForKey:kWCShowWeather default:YES]) return;
    __weak typeof(self) weakSelf = self;
    [[WeatherManager shared] requestLocationAndWeather:^(WCCurrentCondition *cond, NSError *err) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf && strongSelf->_panel) [strongSelf->_panel setCurrentCondition:cond];
    }];
}

- (void)preferencesChanged {
    if (_panel) [_panel refreshPreferences];
}

@end

#pragma mark - 入口

__attribute__((constructor))
static void wc_tweak_enter(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[WeatherClockController shared] startup];
    });
}
