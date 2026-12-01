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
    PSSpecifier *spec = nil;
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

/// 点一下直接跳微信付款页（收款码里编码的 wxp:// 链接）；微信打不开再退回显示收款码
- (void)showSponsor {
    NSURL *wxp = [NSURL URLWithString:@"wxp://f2f0WnVHiohsVTW9ZYRp63RtucPbTM4RA6mlmzZk3cMfgeM"];
    if (wxp) {
        [[UIApplication sharedApplication] openURL:wxp options:@{} completionHandler:^(BOOL ok) {
            if (!ok) [self presentSponsorQR];
        }];
        return;
    }
    [self presentSponsorQR];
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

/// 收款码兜底显示（微信不在或 scheme 失效时）
- (void)presentSponsorQR {
    NSBundle *b = [NSBundle bundleForClass:[self class]];
    UIImage *qr = [UIImage imageNamed:@"SponsorQR" inBundle:b compatibleWithTraitCollection:nil];
    if (!qr) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"赞助一下"
                                                                  message:@"收款码图片缺失，请重新安装插件。"
                                                           preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }

    UIViewController *vc = [[UIViewController alloc] init];
    vc.title = @"微信扫码赞助";
    vc.view.backgroundColor = [UIColor systemBackgroundColor];

    UIImageView *iv = [[UIImageView alloc] initWithImage:qr];
    iv.contentMode = UIViewContentModeScaleAspectFit;
    iv.translatesAutoresizingMaskIntoConstraints = NO;
    [vc.view addSubview:iv];

    UILabel *tip = [[UILabel alloc] init];
    tip.text = @"感谢支持，赞助完全自愿";
    tip.font = [UIFont systemFontOfSize:13];
    tip.textColor = [UIColor secondaryLabelColor];
    tip.textAlignment = NSTextAlignmentCenter;
    tip.translatesAutoresizingMaskIntoConstraints = NO;
    [vc.view addSubview:tip];

    [vc.view addConstraints:@[
        [NSLayoutConstraint constraintWithItem:iv attribute:NSLayoutAttributeTop relatedBy:NSLayoutRelationEqual toItem:vc.view attribute:NSLayoutAttributeTop multiplier:1 constant:16],
        [NSLayoutConstraint constraintWithItem:iv attribute:NSLayoutAttributeCenterX relatedBy:NSLayoutRelationEqual toItem:vc.view attribute:NSLayoutAttributeCenterX multiplier:1 constant:0],
        [NSLayoutConstraint constraintWithItem:iv attribute:NSLayoutAttributeWidth relatedBy:NSLayoutRelationEqual toItem:vc.view attribute:NSLayoutAttributeWidth multiplier:1 constant:-32],
        [NSLayoutConstraint constraintWithItem:iv attribute:NSLayoutAttributeHeight relatedBy:NSLayoutRelationEqual toItem:vc.view attribute:NSLayoutAttributeHeight multiplier:1 constant:-72],
        [NSLayoutConstraint constraintWithItem:tip attribute:NSLayoutAttributeTop relatedBy:NSLayoutRelationEqual toItem:iv attribute:NSLayoutAttributeBottom multiplier:1 constant:10],
        [NSLayoutConstraint constraintWithItem:tip attribute:NSLayoutAttributeLeft relatedBy:NSLayoutRelationEqual toItem:vc.view attribute:NSLayoutAttributeLeft multiplier:1 constant:16],
        [NSLayoutConstraint constraintWithItem:tip attribute:NSLayoutAttributeRight relatedBy:NSLayoutRelationEqual toItem:vc.view attribute:NSLayoutAttributeRight multiplier:1 constant:-16],
        [NSLayoutConstraint constraintWithItem:tip attribute:NSLayoutAttributeBottom relatedBy:NSLayoutRelationEqual toItem:vc.view attribute:NSLayoutAttributeBottom multiplier:1 constant:-12]
    ]];
    [iv release];
    [tip release];

    UIBarButtonItem *done = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                          target:self
                                                                          action:@selector(dismissSponsor)];
    vc.navigationItem.rightBarButtonItem = done;
    [done release];

    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:nav animated:YES completion:nil];
    [nav release];
    [vc release];
}

- (void)dismissSponsor {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
