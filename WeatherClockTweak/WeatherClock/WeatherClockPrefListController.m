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

/// 弹出微信收款码，用户用微信扫一扫付款
- (void)showSponsor {
    UIViewController *vc = [[UIViewController alloc] init];
    vc.modalPresentationStyle = UIModalPresentationOverFullScreen;
    vc.view.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];

    UIControl *backdrop = [[UIControl alloc] initWithFrame:vc.view.bounds];
    backdrop.backgroundColor = [UIColor clearColor];
    [backdrop addTarget:self action:@selector(closeSponsorPanel) forControlEvents:UIControlEventTouchUpInside];
    [vc.view addSubview:backdrop];

    UIView *card = [[UIView alloc] init];
    card.backgroundColor = [UIColor secondarySystemBackgroundColor];
    card.layer.cornerRadius = 16.0;
    card.layer.masksToBounds = YES;
    card.translatesAutoresizingMaskIntoConstraints = NO;
    [vc.view addSubview:card];

    UILabel *title = [[UILabel alloc] init];
    title.text = @"赞助一下（喝杯饮料）";
    title.font = [UIFont boldSystemFontOfSize:17];
    title.textAlignment = NSTextAlignmentCenter;
    title.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:title];

    UIImageView *qr = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"SponsorQR.png" inBundle:[NSBundle bundleForClass:[self class]] compatibleWithTraitCollection:nil]];
    qr.contentMode = UIViewContentModeScaleAspectFit;
    qr.layer.cornerRadius = 8.0;
    qr.layer.masksToBounds = YES;
    qr.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:qr];

    UILabel *hint = [[UILabel alloc] init];
    hint.text = @"微信扫一扫上面的二维码即可赞助，也可以截图后从相册选图付款";
    hint.font = [UIFont systemFontOfSize:13];
    hint.textColor = [UIColor secondaryLabelColor];
    hint.textAlignment = NSTextAlignmentCenter;
    hint.numberOfLines = 0;
    hint.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:hint];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setTitle:@"关闭" forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:15];
    [close addTarget:self action:@selector(closeSponsorPanel) forControlEvents:UIControlEventTouchUpInside];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:close];

    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:vc.view.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:vc.view.centerYAnchor],
        [card.widthAnchor constraintEqualToConstant:300.0],
        [title.topAnchor constraintEqualToAnchor:card.topAnchor constant:16.0],
        [title.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],
        [title.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],
        [qr.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:12.0],
        [qr.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [qr.widthAnchor constraintEqualToConstant:200.0],
        [qr.heightAnchor constraintEqualToConstant:272.0],
        [hint.topAnchor constraintEqualToAnchor:qr.bottomAnchor constant:10.0],
        [hint.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20.0],
        [hint.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-20.0],
        [close.topAnchor constraintEqualToAnchor:hint.bottomAnchor constant:6.0],
        [close.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
        [close.heightAnchor constraintEqualToConstant:40.0],
        [close.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-10.0],
    ]];

    [self presentViewController:vc animated:YES completion:nil];
}

/// 关闭收款码弹层
- (void)closeSponsorPanel {
    [self dismissViewControllerAnimated:YES completion:nil];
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

/// 闹钟探测结果：卡片侧每 30 秒把探测过程写进偏好，这里直接弹出来看
- (void)showAlarmProbe {
    NSString *probe = nil;
    @try {
        CFPropertyListRef v = CFPreferencesCopyAppValue(CFSTR("WCAlarmProbe"),
                                                        CFSTR("com.jiboteng.weatherclock"));
        if (v) {
            probe = [[(__bridge NSString *)v copy] autorelease];
            CFRelease(v);
        }
    } @catch (NSException *e) { }
    if (probe.length == 0) {
        NSUserDefaults *d = [[NSUserDefaults alloc] initWithSuiteName:kWCSuiteName];
        probe = [d stringForKey:@"WCAlarmProbe"];
    }
    if (probe.length == 0) {
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:
                           @"/var/mobile/Library/Preferences/com.jiboteng.weatherclock.plist"];
        id v = [d isKindOfClass:[NSDictionary class]] ? d[@"WCAlarmProbe"] : nil;
        if ([v isKindOfClass:[NSString class]]) probe = v;
    }
    if (probe.length == 0) {
        probe = @"还没有探测结果。先在锁屏呼出一次卡片，再回来点这里。";
    }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"闹钟诊断"
                                                                message:probe
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)dismissSponsor {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
