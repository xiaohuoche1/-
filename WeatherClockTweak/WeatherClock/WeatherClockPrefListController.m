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

/// PSButtonCell 点击分发（部分系统版本不会自动调 action，这里手动兜住）
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    id spec = nil;
    @try { spec = [self specifierAtIndexPath:indexPath]; } @catch (NSException *e) { }
    NSString *action = [spec propertyForKey:@"action"];
    if ([action isKindOfClass:[NSString class]] && action.length) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        SEL sel = NSSelectorFromString(action);
        if ([self respondsToSelector:sel]) {
            [self performSelector:sel];
        }
        return;
    }
    [super tableView:tableView didSelectRowAtIndexPath:indexPath];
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

/// 自定义节日 2：名称读写
- (NSString *)WCCustomHolidayName2 {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    NSString *s = [d stringForKey:@"WCCustomHolidayName2"];
    return s.length ? s : @"";
}

- (void)setWCCustomHolidayName2:(NSString *)value {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d setObject:value ?: @"" forKey:@"WCCustomHolidayName2"];
}

/// 自定义节日 2：日期读写
- (NSString *)WCCustomHolidayDate2 {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    NSString *s = [d stringForKey:@"WCCustomHolidayDate2"];
    return s.length ? s : @"";
}

- (void)setWCCustomHolidayDate2:(NSString *)value {
    NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
    [d setObject:value ?: @"" forKey:@"WCCustomHolidayDate2"];
}

- (void)viewDidLoad {
    [super viewDidLoad];
}

#pragma mark - 赞助

/// 点一下直接跳微信付款页；系统拦下时改用 LaunchServices 打开；仍失败则复制链接并打开微信
- (void)showSponsor {
    NSURL *wxp = [NSURL URLWithString:@"wxp://f2f0WnVHiohsVTW9ZYRp63RtucPbTM4RA6mlmzZk3cMfgeM"];
    if (!wxp) return;
    [[UIApplication sharedApplication] openURL:wxp options:@{} completionHandler:^(BOOL ok) {
        if (ok) return;
        if ([self openViaLaunchServices:wxp]) return;
        [self fallbackCopyAndOpenWeChat:wxp];
    }];
}

/// 私有 LSApplicationWorkspace 兜底（Settings 进程里可用，不需要白名单）
- (BOOL)openViaLaunchServices:(NSURL *)url {
    @try {
        Class cls = NSClassFromString(@"LSApplicationWorkspace");
        if (!cls) return NO;
        id ws = [cls performSelector:NSSelectorFromString(@"defaultWorkspace")];
        SEL sel = NSSelectorFromString(@"openSensitiveURL:withOptions:");
        if (!ws || ![ws respondsToSelector:sel]) return NO;
        BOOL (*fn)(id, SEL, NSURL *, NSDictionary *) =
            (BOOL (*)(id, SEL, NSURL *, NSDictionary *))[ws methodForSelector:sel];
        return fn(ws, sel, url, @{});
    } @catch (NSException *e) { return NO; }
}

/// 最后兜底：复制付款链接并打开微信，提示粘贴到聊天框点开
- (void)fallbackCopyAndOpenWeChat:(NSURL *)url {
    [UIPasteboard generalPasteboard].string = url.absoluteString ?: @"";
    NSURL *wx = [NSURL URLWithString:@"weixin://"];
    if (wx) [[UIApplication sharedApplication] openURL:wx options:@{} completionHandler:nil];

    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"打开微信付款"
                                                              message:@"已复制付款链接：进入微信 → 粘贴到聊天框 → 点链接即可付款。"
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

/// 加入 QQ 群：优先 QQ 群名片深链，失败退回网页
- (void)joinQQGroup {
    NSURL *qq = [NSURL URLWithString:@"mqqapi://card/show_pslcard?src_type=internal&version=1&uin=934601686&card_type=group&source=qrcode"];
    if (qq) {
        [[UIApplication sharedApplication] openURL:qq options:@{} completionHandler:^(BOOL ok) {
            if (!ok) {
                NSURL *web = [NSURL URLWithString:@"https://qun.qq.com/"];
                if (web) [[UIApplication sharedApplication] openURL:web options:@{} completionHandler:nil];
            }
        }];
        return;
    }
}

- (void)dismissSponsor {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
