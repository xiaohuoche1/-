#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#import "WeatherClockView.h"
#import "WeatherManager.h"
#import "WeatherClockPrefs.h"

#pragma mark - 诊断标签（定位崩溃阶段用，正式版移除）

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

#pragma mark - 状态栏时间视图 hook（method_exchangeImplementations，C 函数包装）

typedef void (*WCTouchImp)(id, SEL, NSSet *, UIEvent *);

static NSMapTable<Class, NSValue *> *wc_origImps;

static NSArray<NSString *> *WCStatusBarClasses(void) {
    return @[
        @"StatusBarStringView",
        @"SBStatusBarTimeItemView",
        @"SBStatusBarTimeItem",
        @"UIStatusBarTimeItemView",
    ];
}

static void wc_wrap_touchesBegan(id self, SEL _cmd, NSSet *touches, UIEvent *event) {
    Class cls = object_getClass(self);
    NSValue *v = [wc_origImps objectForKey:cls];
    if (v) {
        WCTouchImp orig = (WCTouchImp)v.pointerValue;
        orig(self, _cmd, touches, event);
    }
    wc_diag(@"3 触摸触发 hook");
    [[WeatherClockController shared] togglePanel];
}

static void WCSwizzleStatusBarClass(Class cls) {
    SEL sel = @selector(touchesBegan:withEvent:);
    Method orig = class_getInstanceMethod(cls, sel);
    if (!orig) return;

    IMP origImp = method_getImplementation(orig);
    [wc_origImps setObject:[NSValue valueWithPointer:origImp] forKey:cls];

    SEL wrapSel = @selector(wc_wrapTouchesBegan:withEvent:);
    if (!class_getInstanceMethod(cls, wrapSel)) {
        class_addMethod(cls, wrapSel, (IMP)wc_wrap_touchesBegan, "v@:@@");
    }
    Method wrap = class_getInstanceMethod(cls, wrapSel);
    method_exchangeImplementations(orig, wrap);
}

__attribute__((constructor))
static void wc_tweak_enter(void) {
    wc_origImps = [NSMapTable mapTableWithKeyOptions:NSPointerFunctionsWeakMemory
                                        valueOptions:NSPointerFunctionsStrongMemory];
    NSMutableArray *hits = [NSMutableArray array];
    for (NSString *name in WCStatusBarClasses()) {
        Class cls = NSClassFromString(name);
        if (cls) {
            [hits addObject:name];
            WCSwizzleStatusBarClass(cls);
        }
    }
    wc_diag([NSString stringWithFormat:@"2 hook 完成: %@", hits]);
}
