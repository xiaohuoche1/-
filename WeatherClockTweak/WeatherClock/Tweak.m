#import <UIKit/UIKit.h>
#import <objc/runtime.h>

#pragma mark - 诊断标签（定位时间视图，正式版移除）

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
            label = [[UILabel alloc] initWithFrame:CGRectMake(0, 60, target.bounds.size.width, 300)];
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

#pragma mark - 遍历：找文字为 HH:mm 的时间标签

static NSRegularExpression *wc_timeRe(void) {
    static NSRegularExpression *re;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        re = [NSRegularExpression regularExpressionWithPattern:@"\\d{1,2}:\\d{2}" options:0 error:nil];
    });
    return re;
}

static void wc_walk(UIView *v, NSMutableArray<NSString *> *out) {
    if (!v) return;

    NSString *text = nil;
    if ([v respondsToSelector:@selector(text)]) text = [(id)v text];

    if (text.length) {
        NSRange r = [wc_timeRe() firstMatchInString:text options:0 range:NSMakeRange(0, text.length)].range;
        if (r.location != NSNotFound) {
            UIView *sup = v.superview;
            [out addObject:[NSString stringWithFormat:
                @"VIEW %@ | SUPER %@ | %.0f,%.0f %.0fx%.0f | %@",
                NSStringFromClass([v class]),
                NSStringFromClass([sup class]),
                v.frame.origin.x, v.frame.origin.y, v.frame.size.width, v.frame.size.height,
                text]];
        }
    }

    for (UIView *s in v.subviews) wc_walk(s, out);
}

__attribute__((constructor))
static void wc_tweak_enter(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UIApplication *app = [UIApplication sharedApplication];
        NSMutableArray<NSString *> *out = [NSMutableArray array];

        for (UIWindow *w in app.windows) {
            [out addObject:[NSString stringWithFormat:
                @"WIN %@ | %.0f,%.0f %.0fx%.0f | hidden=%d",
                NSStringFromClass([w class]),
                w.frame.origin.x, w.frame.origin.y, w.frame.size.width, w.frame.size.height,
                w.isHidden]];
            wc_walk(w, out);
        }
        wc_diag(out.count ? [out componentsJoinedByString:@"\n"] : @"无命中");
    });
}
