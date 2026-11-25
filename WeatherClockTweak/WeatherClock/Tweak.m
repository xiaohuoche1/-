#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#pragma mark - 诊断标签（定位状态栏根视图，正式版移除）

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

static NSString *wc_viewText(id v) {
    if ([v respondsToSelector:@selector(text)]) {
        NSString *t = [(id)v text];
        if ([t isKindOfClass:[NSString class]] && t.length) return t;
    }
    return nil;
}

/// 递归列出顶部区域(y<60)的视图，以及类名含 StatusBar 的整棵子树
static void wc_walk(UIView *v, NSMutableArray<NSString *> *out, int depth) {
    if (!v) return;
    CGFloat y = v.frame.origin.y;
    NSString *cls = NSStringFromClass([v class]);
    BOOL isStatusBar = [cls containsString:@"StatusBar"];

    if (y < 60 || isStatusBar) {
        NSString *t = wc_viewText(v);
        [out addObject:[NSString stringWithFormat:@"%@%@ (%.0f,%.0f %.0fx%.0f)%@",
            [NSString stringWithFormat:@"%*s", depth * 2, ""],
            cls, v.frame.origin.x, y, v.frame.size.width, v.frame.size.height,
            t ? [NSString stringWithFormat:@" | %@", t] : @""]];
    }
    for (UIView *s in v.subviews) wc_walk(s, out, depth + 1);
}

__attribute__((constructor))
static void wc_tweak_enter(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UIApplication *app = [UIApplication sharedApplication];
        NSMutableArray<NSString *> *out = [NSMutableArray array];

        // 1) 常规 windows
        for (UIWindow *w in app.windows) {
            [out addObject:[NSString stringWithFormat:
                @"WIN %@ | %.0f,%.0f %.0fx%.0f | hidden=%d",
                NSStringFromClass([w class]),
                w.frame.origin.x, w.frame.origin.y, w.frame.size.width, w.frame.size.height,
                w.isHidden]];
            wc_walk(w, out, 0);
        }

        // 2) KVC 找状态栏 window / statusBar
        id sbWin = [app valueForKey:@"statusBarWindow"];
        if (sbWin) {
            [out addObject:@"KVC statusBarWindow:"];
            wc_walk((UIView *)sbWin, out, 0);
        }
        id sb = [app valueForKey:@"statusBar"];
        if (sb) {
            [out addObject:@"KVC statusBar:"];
            wc_walk((UIView *)sb, out, 0);
        }

        wc_diag(out.count ? [out componentsJoinedByString:@"\n"] : @"无命中");
    });
}
