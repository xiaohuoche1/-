#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#pragma mark - 诊断标签（遍历状态栏 Modern 子树，正式版移除）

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
            label.textAlignment = NSTextAlignmentLeft;
            label.numberOfLines = 0;
            label.font = [UIFont systemFontOfSize:8 weight:UIFontWeightMedium];
            [target addSubview:label];
        }
        label.text = msg;
    });
}

static BOOL wc_isTapSel(NSString *sel) {
    NSArray *keys = @[@"touchesBegan", @"touchesEnded", @"touchesMoved", @"touchesCancelled",
                      @"Tap", @"tap", @"Gesture", @"gesture", @"longPress", @"handleTap"];
    for (NSString *k in keys) if ([sel containsString:k]) return YES;
    return NO;
}

static NSString *wc_viewText(id v) {
    if ([v respondsToSelector:@selector(text)]) {
        NSString *t = [(id)v text];
        if ([t isKindOfClass:[NSString class]] && t.length) return t;
    }
    return nil;
}

static void wc_walk(UIView *v, NSMutableArray<NSString *> *out, int depth) {
    if (!v) return;
    NSString *cls = NSStringFromClass([v class]);

    unsigned int count = 0;
    Method *ms = class_copyMethodList([v class], &count);
    NSMutableArray *tap = [NSMutableArray array];
    for (unsigned int i = 0; i < count; i++) {
        NSString *sel = NSStringFromSelector(method_getName(ms[i]));
        if (wc_isTapSel(sel)) [tap addObject:sel];
    }
    free(ms);

    NSString *t = wc_viewText(v);
    [out addObject:[NSString stringWithFormat:@"%@%@ (%.0f,%.0f %.0fx%.0f)%@%@",
        [NSString stringWithFormat:@"%*s", depth * 2, ""],
        cls, v.frame.origin.x, v.frame.origin.y, v.frame.size.width, v.frame.size.height,
        tap.count ? [NSString stringWithFormat:@" tap=%@", tap] : @"",
        t ? [NSString stringWithFormat:@" | %@", t] : @""]];

    for (UIView *s in v.subviews) wc_walk(s, out, depth + 1);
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

        id sb = wc_safeKVC(app, @"statusBar");
        if (sb) {
            [out addObject:@"== statusBar =="];
            wc_walk((UIView *)sb, out, 0);
        }
        id sbWin = wc_safeKVC(app, @"statusBarWindow");
        if (sbWin) {
            [out addObject:@"== statusBarWindow =="];
            wc_walk((UIView *)sbWin, out, 0);
        }

        wc_diag(out.count ? [out componentsJoinedByString:@"\n"] : @"无命中");
    });
}
