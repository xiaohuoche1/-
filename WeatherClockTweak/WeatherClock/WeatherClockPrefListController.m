#import "WeatherClockPrefListController.h"
#import <CoreFoundation/CoreFoundation.h>

/// SpringBoard 那边的 dylib 监听这个名字，收到就重新读偏好并重绘卡片
static NSString *const kWCReloadNotify = @"com.jiboteng.weatherclock.reload";

static void WCPostReloadNotify(void) {
    CFNotificationCenterRef c = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterPostNotification(c, (__bridge CFStringRef)kWCReloadNotify, NULL, NULL, true);
}
#import <spawn.h>

/// 与主 dylib 同一套偏好 suite（不引用主 dylib 里的 WCPPrefs 类，避免 bundle 载入时符号缺失）
static NSString *const kWCSuiteName = @"com.jiboteng.weatherclock";
static NSString *const kWCCityKey   = @"WCCityName";
static NSString *const kWCWeatherCityKey = @"WCWeatherCity";
static NSString *const kWCCardBgKey = @"WCCardBgColor";
static NSString *const kWCCardTextKey = @"WCCardTextColor";
static NSString *const kWCBorderColorKey = @"WCBorderColor";
static NSString *const kWCCustomHolidayNameKey = @"WCCustomHolidayName";
static NSString *const kWCCustomHolidayDateKey = @"WCCustomHolidayDate";

@implementation WeatherClockPrefListController

/// 每个格子改完立刻通知 SpringBoard 重读，滑块/开关不用退出去才生效
- (void)setPreferenceValue:(id)value specifier:(id)specifier {
    @try {
        [super setPreferenceValue:value specifier:specifier];
    } @catch (NSException *e) { }
    WCPostReloadNotify();
}

/// 右上角「生效」：手动兜底触发一次刷新
- (void)applyChangesNow:(id)sender {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d setObject:@([[NSDate date] timeIntervalSince1970]) forKey:@"WCReloadToken"];
    [d synchronize];
    WCPostReloadNotify();

    UIBarButtonItem *item = (UIBarButtonItem *)sender;
    item.title = @"已生效";
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        item.title = @"生效";
    });
}

- (id)specifiers {
    if (_specifiers == nil) {
        _specifiers = [[self loadSpecifiersFromPlistName:@"Root" target:self] retain];
    }
    return _specifiers;
}

/// 城市名称：读取（PSEditTextCell 自动调用）
- (NSString *)WCCityName {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    NSString *s = [d stringForKey:kWCCityKey];
    return s.length ? s : @"";
}

/// 城市名称：写入（PSEditTextCell 自动调用）
- (void)setWCCityName:(NSString *)value {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d setObject:value ?: @"" forKey:kWCCityKey];
}

/// 天气城市：读取
- (NSString *)WCWeatherCity {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    NSString *s = [d stringForKey:kWCWeatherCityKey];
    return s.length ? s : @"";
}

/// 天气城市：写入
- (void)setWCWeatherCity:(NSString *)value {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d setObject:value ?: @"" forKey:kWCWeatherCityKey];
}

/// 卡片背景色：读取
- (NSString *)WCCardBgColor {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    NSString *s = [d stringForKey:kWCCardBgKey];
    return s.length ? s : @"";
}

/// 卡片背景色：写入
- (void)setWCCardBgColor:(NSString *)value {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d setObject:value ?: @"" forKey:kWCCardBgKey];
}

/// 字体颜色：读取
- (NSString *)WCCardTextColor {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    NSString *s = [d stringForKey:kWCCardTextKey];
    return s.length ? s : @"";
}

/// 字体颜色：写入
- (void)setWCCardTextColor:(NSString *)value {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d setObject:value ?: @"" forKey:kWCCardTextKey];
}

/// 边框颜色：读取
- (NSString *)WCBorderColor {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    NSString *s = [d stringForKey:kWCBorderColorKey];
    return s.length ? s : @"";
}

/// 边框颜色：写入
- (void)setWCBorderColor:(NSString *)value {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d setObject:value ?: @"" forKey:kWCBorderColorKey];
}

/// 自定义节日名称：读取
- (NSString *)WCCustomHolidayName {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    NSString *s = [d stringForKey:kWCCustomHolidayNameKey];
    return s.length ? s : @"";
}

/// 自定义节日名称：写入
- (void)setWCCustomHolidayName:(NSString *)value {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d setObject:value ?: @"" forKey:kWCCustomHolidayNameKey];
}

/// 自定义节日日期：读取
- (NSString *)WCCustomHolidayDate {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    NSString *s = [d stringForKey:kWCCustomHolidayDateKey];
    return s.length ? s : @"";
}

/// 自定义节日日期：写入
- (void)setWCCustomHolidayDate:(NSString *)value {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d setObject:value ?: @"" forKey:kWCCustomHolidayDateKey];
}

/// 「复制系统天气诊断」按钮：把 SpringBoard 侧写下的探测日志复制到剪贴板
/// 诊断日志由 dylib 写在 /var/mobile/Library/Caches/com.jiboteng.weatherclock/sysweather.log
- (void)copySystemWeatherLog:(id)spec {
    NSString *path = @"/var/mobile/Library/Caches/com.jiboteng.weatherclock/sysweather.log";
    NSString *log = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    if (log.length == 0) {
        log = @"（暂无诊断记录：先把上面的开关打开，让卡片显示过一次天气，再回到这里复制）";
    }
    if (log.length > 12000) log = [log substringFromIndex:log.length - 12000];
    [[UIPasteboard generalPasteboard] setString:log];

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"已复制"
        message:@"系统天气诊断已复制到剪贴板，可直接粘贴发给我" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

/// 右上角「生效」：先落盘偏好，再重启 SpringBoard，让卡片立刻用新设置
- (void)applyTapped:(id)sender {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d synchronize];

    if ([self wc_restartSpringBoard]) return;

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"未能自动生效"
        message:@"找不到 killall，请手动 respring（或用越狱工具的重启桌面）" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

/// 依次试常见的 killall 位置（无根在 /var/jb、隐根在 /var/roothide），杀掉 SpringBoard
- (BOOL)wc_restartSpringBoard {
    NSArray<NSString *> *cands = @[@"/usr/bin/killall",
                                   @"/var/jb/usr/bin/killall",
                                   @"/var/roothide/usr/bin/killall",
                                   @"/bin/killall",
                                   @"/usr/local/bin/killall"];
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *path in cands) {
        if (![fm isExecutableFileAtPath:path]) continue;
        posix_spawn_file_actions_t actions;
        posix_spawn_file_actions_init(&actions);
        char *argv[] = { (char *)path.UTF8String, (char *)"killall", (char *)"-9", (char *)"SpringBoard", NULL };
        extern char **environ;
        pid_t pid = 0;
        int rc = posix_spawn(&pid, path.UTF8String, &actions, NULL, argv, environ);
        posix_spawn_file_actions_destroy(&actions);
        if (rc == 0 && pid > 0) return YES;
    }
    return NO;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UIBarButtonItem *apply = [[[UIBarButtonItem alloc] initWithTitle:@"生效"
        style:UIBarButtonItemStyleDone target:self action:@selector(applyTapped:)] autorelease];
    self.navigationItem.rightBarButtonItem = apply;
}

@end
