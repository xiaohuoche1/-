#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#pragma mark - 诊断标签（延迟探测状态栏类与私有窗口，正式版移除）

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
            label = [[UILabel alloc] initWithFrame:CGRectMake(0, 60, target.bounds.size.width, 320)];
            label.tag = 987654;
            label.backgroundColor = [UIColor yellowColor];
            label.textColor = [UIColor blackColor];
            label.textAlignment = NSTextAlignmentCenter;
            label.numberOfLines = 0;
            label.font = [UIFont systemFontOfSize:9 weight:UIFontWeightMedium];
            [target addSubview:label];
        }
        label.text = msg;
    });
}

static BOOL wc_isTapSel(NSString *sel) {
    NSArray *keys = @[@"touchesBegan", @"touchesEnded", @"touchesMoved",
                      @"Tap", @"tap", @"Gesture", @"gesture", @"longPress", @"handleTap"];
    for (NSString *k in keys) if ([sel containsString:k]) return YES;
    return NO;
}

static NSArray<NSString *> *WCClasses(void) {
    return @[
        @"SBStatusBarTimeItemView",
        @"SBStatusBarTimeItem",
        @"SBStatusBarTimeItemLabel",
        @"SBStatusBarTimeItemViewController",
        @"StatusBarStringView",
        @"UIStatusBarTimeItemView",
        @"SBStatusBarView",
        @"SBStatusBar",
        @"SBStatusBarLegibilityView",
    ];
}

static id wc_safeKVC(UIApplication *app, NSString *k) {
    @try { return [app valueForKey:k]; } @catch (NSException *e) { return nil; }
}

__attribute__((constructor))
static void wc_tweak_enter(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UIApplication *app = [UIApplication sharedApplication];
        NSMutableArray<NSString *> *out = [NSMutableArray array];

        // 1) 候选类存在性 + 触摸方法
        for (NSString *name in WCClasses()) {
            Class cls = NSClassFromString(name);
            if (!cls) { [out addObject:[NSString stringWithFormat:@"✗ %@", name]]; continue; }
            unsigned int count = 0;
            Method *ms = class_copyMethodList(cls, &count);
            NSMutableArray *tap = [NSMutableArray array];
            for (unsigned int i = 0; i < count; i++) {
                NSString *sel = NSStringFromSelector(method_getName(ms[i]));
                if (wc_isTapSel(sel)) [tap addObject:sel];
            }
            free(ms);
            [out addObject:[NSString stringWithFormat:@"✓ %@ (%u) tap=%@", name, count, tap]];
        }

        // 2) 私有 window KVC（安全取值，异常兜底）
        NSArray<NSString *> *keys = @[@"statusBarWindow", @"_statusBarWindow", @"statusBar", @"_windows"];
        for (NSString *k in keys) {
            id obj = wc_safeKVC(app, k);
            [out addObject:[NSString stringWithFormat:@"KVC %@ = %@", k,
                obj ? NSStringFromClass([obj class]) : @"nil"]];
        }

        wc_diag([out componentsJoinedByString:@"\n"]);
    });
}
