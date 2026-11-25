#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "WeatherClockView.h"
#import "WeatherManager.h"
#import "WeatherClockPrefs.h"

#pragma mark - 诊断标签（定位崩溃阶段用）

static void wc_diag(NSString *msg) {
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
            label = [[UILabel alloc] initWithFrame:CGRectMake(0, 80, target.bounds.size.width, 100)];
            label.tag = 987654;
            label.backgroundColor = [UIColor yellowColor];
            label.textColor = [UIColor blackColor];
            label.textAlignment = NSTextAlignmentCenter;
            label.numberOfLines = 0;
            label.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
            [target addSubview:label];
        }
        label.text = msg;
    });
}

#pragma mark - 面板控制器

/// 管理悬浮卡片窗口、天气加载、偏好刷新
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
    wc_diag(@"4 进入 showPanel，开始建窗");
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
    wc_diag(@"5 卡片已显示");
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

#pragma mark - 状态栏时间视图 swizzle

static NSArray<NSString *> *WCStatusBarClasses(void) {
    // 探测确认：StatusBarStringView 存在并响应 touchesBegan:withEvent:；其余作为兜底
    return @[
        @"StatusBarStringView",
        @"SBStatusBarTimeItemView",
        @"SBStatusBarTimeItem",
        @"UIStatusBarTimeItemView",
    ];
}

static void WCSwizzleStatusBarClass(Class cls) {
    SEL sel = @selector(touchesBegan:withEvent:);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;

    IMP orig = method_getImplementation(m);
    IMP repl = imp_implementationWithBlock(^(__kindof UIView *self, NSSet *touches, UIEvent *event) {
        wc_diag(@"3 触摸触发 swizzle");
        ((void(*)(id, SEL, NSSet *, UIEvent *))orig)(self, sel, touches, event);
        [[WeatherClockController shared] togglePanel];
    });
    method_setImplementation(m, repl);
}

__attribute__((constructor))
static void wc_tweak_enter(void) {
    wc_diag(@"1 ctor 已进入");
    NSMutableArray *hits = [NSMutableArray array];
    for (NSString *name in WCStatusBarClasses()) {
        Class cls = NSClassFromString(name);
        if (cls) {
            [hits addObject:name];
            WCSwizzleStatusBarClass(cls);
        }
    }
    wc_diag([NSString stringWithFormat:@"2 swizzle 完成: %@", hits]);
}
