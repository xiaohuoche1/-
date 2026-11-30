// WCTap —— 全局轻量「点空白关闭」监听
//
// 主 dylib 只注入 SpringBoard，App 进程里的触摸 SpringBoard 收不到，
// 所以需要这一份全局载入的小 dylib：在 App 进程内观察 UIWindow sendEvent:，
// 判定为「空白轻点」时通过 Darwin 通知让 SpringBoard 收起卡片。
//
// 为了能安全地载入任意进程：只依赖 libobjc + CoreFoundation（不链 UIKit/Foundation），
// 所有 UIKit 类与对象一律用 objc_getClass / objc_msgSend 运行期访问；
// 非 App 进程（没有 UIApplication/UIWindow）与 SpringBoard 自身直接返回。

#import <objc/runtime.h>
#import <objc/message.h>
#import <CoreFoundation/CoreFoundation.h>
#import <dispatch/dispatch.h>

// 与 CGPoint 布局一致（两个 double），避免链接 CoreGraphics
typedef struct { double x, y; } WCPointT;
// 与 CGRect 布局一致（四个 double）
typedef struct { double x, y, w, h; } WCRectT;

static BOOL gCardVisible = NO;      // SpringBoard 广播的卡片可见状态
static IMP gOrigSendEvent = NULL;
static WCPointT gTouchStart = {0, 0};
static BOOL gTracking = NO;

static Class gInteractive[12];
static int gInteractiveCount = 0;

static BOOL wc_str_suffix(CFStringRef s, const char *suffix) {
    if (!s) return NO;
    CFStringRef suf = CFStringCreateWithCString(kCFAllocatorDefault, suffix, kCFStringEncodingUTF8);
    BOOL hit = CFStringHasSuffix(s, suf);
    CFRelease(suf);
    return hit;
}

static void wc_state_cb(CFNotificationCenterRef center, void *observer,
                        CFStringRef name, const void *object, CFDictionaryRef info) {
    if (wc_str_suffix(name, "CardShown")) gCardVisible = YES;
    else if (wc_str_suffix(name, "CardHidden")) gCardVisible = NO;
}

#pragma mark - 判定

static BOOL wc_obj_is_kind(id obj, Class c) {
    if (!obj || !c) return NO;
    return ((BOOL (*)(id, SEL, Class))objc_msgSend)(obj, sel_registerName("isKindOfClass:"), c);
}

/// 命中的视图是否属于「可交互」元素；可交互元素上的点击不关闭卡片
static BOOL wc_is_interactive(id view) {
    if (!view) return NO;
    if (gInteractiveCount == 0) {
        const char *names[] = {"UIControl", "UITableViewCell", "UICollectionViewCell",
                               "UITextView", "WKWebView", "UIWebView",
                               "UISlider", "UISwitch", "UISegmentedControl", NULL};
        for (int i = 0; names[i] && gInteractiveCount < 11; i++) {
            Class c = objc_getClass(names[i]);
            if (c) gInteractive[gInteractiveCount++] = c;
        }
    }
    SEL superviewSel = sel_registerName("superview");
    for (id v = view; v != nil; v = ((id (*)(id, SEL))objc_msgSend)(v, superviewSel)) {
        for (int i = 0; i < gInteractiveCount; i++) {
            if (wc_obj_is_kind(v, gInteractive[i])) return YES;
        }
    }
    return NO;
}

/// 点是否落在灵动岛区域（以窗口 bounds 为准，全屏窗口下与屏幕坐标一致）
static BOOL wc_in_island(id window, WCPointT p) {
    if (!window) return NO;
    WCRectT b = ((WCRectT (*)(id, SEL))objc_msgSend)(window, sel_registerName("bounds"));
    if (b.w <= 0 || b.h <= 0) return NO;
    double iw = 126.0;
    if (b.w * 0.30 < iw) iw = b.w * 0.30;
    double ih = 37.0;
    double ix = b.x + (b.w - iw) / 2.0 - 6.0;
    double iy = b.y + 11.0 - 6.0;
    return (p.x >= ix && p.x <= ix + iw + 12.0 && p.y >= iy && p.y <= iy + ih + 12.0);
}

static void wc_handle_event(id window, id event) {
    if (!event) return;
    id touches = ((id (*)(id, SEL))objc_msgSend)(event, sel_registerName("allTouches"));
    if (!wc_obj_is_kind(touches, objc_getClass("NSArray")) || touches == nil) { gTracking = NO; return; }
    NSUInteger n = ((NSUInteger (*)(id, SEL))objc_msgSend)(touches, sel_registerName("count"));
    if (n != 1) { gTracking = NO; return; }

    id touch = ((id (*)(id, SEL))objc_msgSend)(touches, sel_registerName("firstObject"));
    if (!touch) return;

    // UITouchPhaseBegan = 0, Ended = 3
    long phase = ((long (*)(id, SEL))objc_msgSend)(touch, sel_registerName("phase"));
    WCPointT p = ((WCPointT (*)(id, SEL, id))objc_msgSend)(touch,
                                sel_registerName("locationInView:"), window);

    if (phase == 0) {                       // Began：记起点
        gTouchStart = p;
        gTracking = YES;
        return;
    }
    if (phase != 3) return;                 // 只认 Ended
    BOOL tracked = gTracking;
    gTracking = NO;

    // 位移过大视为滑动
    double dx = p.x - gTouchStart.x, dy = p.y - gTouchStart.y;
    BOOL isTap = (dx * dx + dy * dy <= 12.0 * 12.0);
    long taps = ((long (*)(id, SEL))objc_msgSend)(touch, sel_registerName("tapCount"));

    // 灵动岛：卡片显示与否都要上报，由 SpringBoard 按开关决定呼出/收起
    if (tracked && isTap && taps <= 1 && wc_in_island(window, p)) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            CFSTR("com.doubao.weatherclock.IslandTap"), NULL, NULL, true);
        return;
    }

    if (!gCardVisible) return;
    if (!tracked || !isTap) return;
    if (taps > 1) return;                   // 双击不关闭

    if (!window) return;
    id hit = ((id (*)(id, SEL, WCPointT, id))objc_msgSend)(window,
                            sel_registerName("hitTest:withEvent:"), p, event);
    if (wc_is_interactive(hit)) return;     // 点在按钮 / 单元格 / 输入框等上面

    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.doubao.weatherclock.tapBlank"), NULL, NULL, true);
}

#pragma mark - 挂钩

static void wc_sendEvent(id self, SEL _cmd, id event) {
    if (gOrigSendEvent) ((void (*)(id, SEL, id))gOrigSendEvent)(self, _cmd, event);
    wc_handle_event(self, event);
}

static void wc_install(void *ctx) {
    Class winCls = objc_getClass("UIWindow");
    if (!winCls || gOrigSendEvent) return;
    Method m = class_getInstanceMethod(winCls, sel_registerName("sendEvent:"));
    if (!m) return;
    gOrigSendEvent = method_getImplementation(m);
    method_setImplementation(m, (IMP)wc_sendEvent);
}

__attribute__((constructor))
static void wc_tap_enter(void) {
    // 非 GUI 进程不装：没有 UIApplication / UIWindow 就直接退出
    if (!objc_getClass("UIApplication")) return;
    if (!objc_getClass("UIWindow")) return;

    CFStringRef bid = CFBundleGetIdentifier(CFBundleGetMainBundle());
    if (bid && CFStringCompare(bid, CFSTR("com.apple.springboard"), 0) == kCFCompareEqualTo) return;

    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
        NULL, wc_state_cb, CFSTR("com.doubao.weatherclock.CardShown"), NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
        NULL, wc_state_cb, CFSTR("com.doubao.weatherclock.CardHidden"), NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);

    dispatch_async(dispatch_get_main_queue(), ^{ wc_install(NULL); });
}
