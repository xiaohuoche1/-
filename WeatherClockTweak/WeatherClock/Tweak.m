#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#pragma mark - 诊断标签（遍历状态栏视图树用，正式版移除）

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
            label = [[UILabel alloc] initWithFrame:CGRectMake(0, 60, target.bounds.size.width, 260)];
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

#pragma mark - 视图树探针：找状态栏时间相关视图

static void wc_walk(UIView *v, NSMutableArray<NSString *> *out) {
    if (!v) return;
    NSString *cls = NSStringFromClass([v class]);
    BOOL hit = [cls containsString:@"Status"] || [cls containsString:@"Time"] ||
               [cls containsString:@"Date"] || [cls containsString:@"Clock"] ||
               [cls containsString:@"String"] || [cls containsString:@"Item"] ||
               [cls containsString:@"Label"];
    if (hit) {
        NSMutableString *line = [NSMutableString stringWithFormat:@"%@ (%.0f,%.0f %.0fx%.0f)",
            cls, v.frame.origin.x, v.frame.origin.y, v.frame.size.width, v.frame.size.height];
        if (v.gestureRecognizers.count) {
            NSMutableArray *gs = [NSMutableArray array];
            for (UIGestureRecognizer *g in v.gestureRecognizers) [gs addObject:NSStringFromClass([g class])];
            [line appendFormat:@" G=[%@]", [gs componentsJoinedByString:@","]];
        }
        [out addObject:line];
    }
    for (UIView *s in v.subviews) wc_walk(s, out);
}

__attribute__((constructor))
static void wc_tweak_enter(void) {
    // 不 hook 任何系统方法，仅延迟遍历状态栏视图树，定位真正可点击的时间视图
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UIApplication *app = [UIApplication sharedApplication];
        NSMutableArray<NSString *> *out = [NSMutableArray array];
        for (UIWindow *w in app.windows) wc_walk(w, out);
        wc_diag(out.count ? [out componentsJoinedByString:@"\n"] : @"无命中视图");
    });
}
