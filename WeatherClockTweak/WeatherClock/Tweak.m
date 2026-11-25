#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static NSMutableString *g_out;

static void diag(void) {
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
            label.font = [UIFont systemFontOfSize:8 weight:UIFontWeightMedium];
            [target addSubview:label];
        }
        label.text = g_out;
    });
}

static UIView *statusBarRootInView:(UIView *)view {
    if (!view) return nil;
    if (view.tag == 987654) return nil;
    for (UIView *sub in view.subviews) {
        UIView *r = statusBarRootInView(sub);
        if (r) return r;
    }
    NSString *cls = NSStringFromClass([view class]);
    if ([cls containsString:@"StatusBar"] && ![cls containsString:@"Legibility"]) {
        CGRect f = view.frame;
        if (f.size.width >= 250 && f.size.height >= 30 && f.size.height <= 64) return view;
    }
    return nil;
}

static UIView *locateStatusBar(UIApplication *app) {
    NSMutableArray *roots = [NSMutableArray array];
    for (UIWindow *w in app.windows) [roots addObject:w];
    for (NSString *k in @[@"statusBar", @"statusBarWindow", @"_statusBar"]) {
        @try { id v = [app valueForKey:k]; if (v) [roots addObject:v]; } @catch (NSException *e) { }
    }
    for (id root in roots) {
        if ([root isKindOfClass:[UIView class]]) {
            UIView *r = statusBarRootInView(root);
            if (r) return r;
        }
    }
    return nil;
}

__attribute__((constructor))
static void wc_probe_enter(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        g_out = [NSMutableString string];
        UIApplication *app = [UIApplication sharedApplication];
        UIView *sb = locateStatusBar(app);
        if (!sb) { [g_out appendString:@"未找到状态栏"]; diag(); return; }

        Class cls = [sb class];
        [g_out appendFormat:@"实例: %@\n", NSStringFromClass(cls)];

        // 沿父类链列出手势/点击/触摸相关方法及类型编码
        Class cur = cls;
        int depth = 0;
        while (cur && depth < 6) {
            NSString *cname = NSStringFromClass(cur);
            if ([cname isEqualToString:@"UIResponder"] || [cname isEqualToString:@"NSObject"]) break;
            unsigned int n = 0;
            Method *ms = class_copyMethodList(cur, &n);
            for (unsigned int i = 0; i < n; i++) {
                SEL sel = method_getName(ms[i]);
                NSString *s = NSStringFromSelector(sel);
                if ([s containsString:@"Gesture"] || [s containsString:@"Tap"] ||
                    [s containsString:@"Press"] || [s containsString:@"Touch"] ||
                    [s containsString:@"statusBar"]) {
                    const char *enc = method_getTypeEncoding(ms[i]);
                    [g_out appendFormat:@"[%@] %@ | %s\n", cname, s, enc ?: "?"];
                }
            }
            free(ms);
            cur = class_getSuperclass(cur);
            depth++;
        }

        // 读取状态栏上挂的手势识别器类名
        @try {
            NSArray *grs = sb.gestureRecognizers;
            [g_out appendFormat:@"\n手势数=%lu\n", (unsigned long)grs.count];
            for (UIGestureRecognizer *g in grs) {
                [g_out appendFormat:@"GR: %@ state=%ld\n",
                    NSStringFromClass([g class]), (long)g.state];
            }
        } @catch (NSException *e) {
            [g_out appendFormat:@"手势读取异常: %@\n", e.reason ?: @""];
        }

        diag();
    });
}
