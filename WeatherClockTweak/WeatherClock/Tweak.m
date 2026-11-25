#import <UIKit/UIKit.h>
#import <objc/runtime.h>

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
            label.font = [UIFont systemFontOfSize:9 weight:UIFontWeightMedium];
            [target addSubview:label];
        }
        label.text = msg;
    });
}

__attribute__((constructor))
static void wc_tweak_enter(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        NSMutableArray<NSString *> *out = [NSMutableArray array];

        Class sb = NSClassFromString(@"SpringBoard");
        if (!sb) { wc_diag(@"无 SpringBoard 类"); return; }

        unsigned int count = 0;
        Method *ms = class_copyMethodList(sb, &count);
        NSMutableArray *hit = [NSMutableArray array];
        for (unsigned int i = 0; i < count; i++) {
            NSString *sel = NSStringFromSelector(method_getName(ms[i]));
            if ([sel containsString:@"statusBar"] || [sel containsString:@"StatusBar"] ||
                [sel containsString:@"Tapped"] || [sel containsString:@"tap"]) {
                [hit addObject:sel];
            }
        }
        free(ms);

        [out addObject:[NSString stringWithFormat:@"SpringBoard 方法数=%u", count]];
        [out addObjectsFromArray:hit];

        wc_diag([out componentsJoinedByString:@"\n"]);
    });
}
