#import "WeatherClockView.h"
#import "WeatherClockPrefs.h"
#import "SpeedMonitor.h"
#import <sys/sysctl.h>

@interface WeatherClockView ()
@property (nonatomic, strong) UILabel *dateLabel;
@property (nonatomic, strong) UILabel *clockLabel;
@property (nonatomic, strong) UIView *weatherHeaderRow;
@property (nonatomic, strong) UILabel *locationLabel;
@property (nonatomic, strong) UILabel *conditionLabel;
@property (nonatomic, strong) UIView *currentRow;
@property (nonatomic, strong) UIImageView *currentIcon;
@property (nonatomic, strong) UILabel *currentTempLabel;
@property (nonatomic, strong) UILabel *highLowLabel;
@property (nonatomic, strong) UIView *aqiRow;
@property (nonatomic, strong) UILabel *aqiLabel;
@property (nonatomic, strong) UIStackView *forecastStack;
@property (nonatomic, strong) UIView *speedRow;
@property (nonatomic, strong) UILabel *speedUpLabel;
@property (nonatomic, strong) UILabel *speedDownLabel;
@property (nonatomic, strong) UIView *uptimeRow;
@property (nonatomic, strong) UILabel *uptimeLabel;
@property (nonatomic, strong) UILabel *updateLabel;

@property (nonatomic, strong) SpeedMonitor *speedMonitor;
@property (nonatomic, strong) NSTimer *ticker;
@property (nonatomic, strong, nullable) WCCurrentCondition *condition;
@end

@implementation WeatherClockView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        [self setupCard];
        [self setupSubviews];
    }
    return self;
}

- (void)setupCard {
    self.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.94];
    self.layer.cornerRadius = 24;
    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOpacity = 0.18;
    self.layer.shadowRadius = 16;
    self.layer.shadowOffset = CGSizeMake(0, 8);
}

- (void)setupSubviews {
    // 日期
    self.dateLabel = [UILabel new];
    self.dateLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.dateLabel.textColor = [UIColor colorWithWhite:0.55 alpha:1];
    self.dateLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:self.dateLabel];

    // 大时钟
    self.clockLabel = [UILabel new];
    self.clockLabel.font = [UIFont systemFontOfSize:44 weight:UIFontWeightHeavy];
    self.clockLabel.textColor = [UIColor colorWithWhite:0.08 alpha:1];
    self.clockLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:self.clockLabel];

    // 天气头部：定位 + 状况
    self.weatherHeaderRow = [UIView new];
    self.locationLabel = [UILabel new];
    self.locationLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
    self.locationLabel.textColor = [UIColor colorWithWhite:0.25 alpha:1];
    self.conditionLabel = [UILabel new];
    self.conditionLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
    self.conditionLabel.textColor = [UIColor colorWithWhite:0.1 alpha:1];
    self.conditionLabel.textAlignment = NSTextAlignmentRight;
    [self.weatherHeaderRow addSubview:self.locationLabel];
    [self.weatherHeaderRow addSubview:self.conditionLabel];
    [self addSubview:self.weatherHeaderRow];

    // 当前温度行
    self.currentRow = [UIView new];
    self.currentIcon = [UIImageView new];
    self.currentIcon.contentMode = UIViewContentModeScaleAspectFit;
    self.currentTempLabel = [UILabel new];
    self.currentTempLabel.font = [UIFont systemFontOfSize:40 weight:UIFontWeightHeavy];
    self.currentTempLabel.textColor = [UIColor colorWithWhite:0.1 alpha:1];
    self.highLowLabel = [UILabel new];
    self.highLowLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    self.highLowLabel.textColor = [UIColor colorWithWhite:0.45 alpha:1];
    self.highLowLabel.textAlignment = NSTextAlignmentRight;
    [self.currentRow addSubview:self.currentIcon];
    [self.currentRow addSubview:self.currentTempLabel];
    [self.currentRow addSubview:self.highLowLabel];
    [self addSubview:self.currentRow];

    // AQI 行
    self.aqiRow = [UIView new];
    self.aqiLabel = [UILabel new];
    self.aqiLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.aqiLabel.textColor = [UIColor colorWithWhite:0.3 alpha:1];
    [self.aqiRow addSubview:self.aqiLabel];
    [self addSubview:self.aqiRow];

    // 预报列表
    self.forecastStack = [[UIStackView alloc] init];
    self.forecastStack.axis = UILayoutConstraintAxisVertical;
    self.forecastStack.spacing = 12;
    [self addSubview:self.forecastStack];

    // 网速行：上行 / 下行
    self.speedRow = [UIView new];
    self.speedUpLabel = [UILabel new];
    self.speedUpLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    self.speedUpLabel.textColor = [UIColor colorWithWhite:0.4 alpha:1];
    self.speedDownLabel = [UILabel new];
    self.speedDownLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    self.speedDownLabel.textColor = [UIColor colorWithWhite:0.4 alpha:1];
    self.speedDownLabel.textAlignment = NSTextAlignmentRight;
    [self.speedRow addSubview:self.speedUpLabel];
    [self.speedRow addSubview:self.speedDownLabel];
    [self addSubview:self.speedRow];

    // 开机时长行
    self.uptimeRow = [UIView new];
    self.uptimeLabel = [UILabel new];
    self.uptimeLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    self.uptimeLabel.textColor = [UIColor colorWithWhite:0.4 alpha:1];
    [self.uptimeRow addSubview:self.uptimeLabel];
    [self addSubview:self.uptimeRow];

    // 更新时间
    self.updateLabel = [UILabel new];
    self.updateLabel.font = [UIFont systemFontOfSize:12];
    self.updateLabel.textColor = [UIColor colorWithWhite:0.6 alpha:1];
    self.updateLabel.textAlignment = NSTextAlignmentRight;
    [self addSubview:self.updateLabel];

    [self applyConstraints];
}

- (void)applyConstraints {
    NSArray *views = @[self.dateLabel, self.clockLabel, self.weatherHeaderRow,
                       self.currentRow, self.aqiRow, self.forecastStack,
                       self.speedRow, self.uptimeRow, self.updateLabel];
    for (UIView *v in views) v.translatesAutoresizingMaskIntoConstraints = NO;

    UILayoutGuide *g = self.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.dateLabel.topAnchor constraintEqualToAnchor:g.topAnchor constant:16],
        [self.dateLabel.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [self.dateLabel.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],

        [self.clockLabel.topAnchor constraintEqualToAnchor:self.dateLabel.bottomAnchor constant:6],
        [self.clockLabel.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [self.clockLabel.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],

        [self.weatherHeaderRow.topAnchor constraintEqualToAnchor:self.clockLabel.bottomAnchor constant:18],
        [self.weatherHeaderRow.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [self.weatherHeaderRow.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],

        [self.currentRow.topAnchor constraintEqualToAnchor:self.weatherHeaderRow.bottomAnchor constant:12],
        [self.currentRow.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [self.currentRow.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
        [self.currentRow.heightAnchor constraintEqualToConstant:56],

        [self.aqiRow.topAnchor constraintEqualToAnchor:self.currentRow.bottomAnchor constant:8],
        [self.aqiRow.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [self.aqiRow.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],

        [self.forecastStack.topAnchor constraintEqualToAnchor:self.aqiRow.bottomAnchor constant:18],
        [self.forecastStack.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [self.forecastStack.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],

        [self.speedRow.topAnchor constraintEqualToAnchor:self.forecastStack.bottomAnchor constant:14],
        [self.speedRow.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [self.speedRow.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],

        [self.uptimeRow.topAnchor constraintEqualToAnchor:self.speedRow.bottomAnchor constant:8],
        [self.uptimeRow.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [self.uptimeRow.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],

        [self.updateLabel.topAnchor constraintEqualToAnchor:self.uptimeRow.bottomAnchor constant:12],
        [self.updateLabel.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
        [self.updateLabel.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-16],
    ]];

    // 头部行内部
    self.locationLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.conditionLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [self.locationLabel.leadingAnchor constraintEqualToAnchor:self.weatherHeaderRow.leadingAnchor],
        [self.locationLabel.centerYAnchor constraintEqualToAnchor:self.weatherHeaderRow.centerYAnchor],
        [self.conditionLabel.trailingAnchor constraintEqualToAnchor:self.weatherHeaderRow.trailingAnchor],
        [self.conditionLabel.centerYAnchor constraintEqualToAnchor:self.weatherHeaderRow.centerYAnchor],
    ]];

    // 当前温度行内部
    self.currentIcon.translatesAutoresizingMaskIntoConstraints = NO;
    self.currentTempLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.highLowLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [self.currentIcon.leadingAnchor constraintEqualToAnchor:self.currentRow.leadingAnchor],
        [self.currentIcon.centerYAnchor constraintEqualToAnchor:self.currentRow.centerYAnchor],
        [self.currentIcon.widthAnchor constraintEqualToConstant:36],
        [self.currentIcon.heightAnchor constraintEqualToConstant:36],
        [self.currentTempLabel.leadingAnchor constraintEqualToAnchor:self.currentIcon.trailingAnchor constant:10],
        [self.currentTempLabel.centerYAnchor constraintEqualToAnchor:self.currentRow.centerYAnchor],
        [self.highLowLabel.trailingAnchor constraintEqualToAnchor:self.currentRow.trailingAnchor],
        [self.highLowLabel.centerYAnchor constraintEqualToAnchor:self.currentRow.centerYAnchor],
    ]];

    // AQI 行内部
    self.aqiLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [self.aqiLabel.leadingAnchor constraintEqualToAnchor:self.aqiRow.leadingAnchor],
        [self.aqiLabel.centerYAnchor constraintEqualToAnchor:self.aqiRow.centerYAnchor],
    ]];

    // 网速行内部
    self.speedUpLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.speedDownLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [self.speedUpLabel.leadingAnchor constraintEqualToAnchor:self.speedRow.leadingAnchor],
        [self.speedUpLabel.centerYAnchor constraintEqualToAnchor:self.speedRow.centerYAnchor],
        [self.speedDownLabel.trailingAnchor constraintEqualToAnchor:self.speedRow.trailingAnchor],
        [self.speedDownLabel.centerYAnchor constraintEqualToAnchor:self.speedRow.centerYAnchor],
    ]];

    // 开机时长行内部
    self.uptimeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [self.uptimeLabel.leadingAnchor constraintEqualToAnchor:self.uptimeRow.leadingAnchor],
        [self.uptimeLabel.centerYAnchor constraintEqualToAnchor:self.uptimeRow.centerYAnchor],
    ]];
}

#pragma mark - 数据刷新

- (void)setCurrentCondition:(WCCurrentCondition *)condition {
    _condition = condition;
    [self refreshPreferences];
}

- (void)refreshPreferences {
    BOOL showSeconds = [WCPPrefs boolForKey:kWCShowSeconds default:YES];
    BOOL showWeather = [WCPPrefs boolForKey:kWCShowWeather default:YES];
    BOOL showForecast = [WCPPrefs boolForKey:kWCShowForecast default:YES];
    BOOL showSpeed = [WCPPrefs boolForKey:kWCShowSpeed default:YES];
    BOOL showUptime = [WCPPrefs boolForKey:kWCShowUptime default:YES];

    [self refreshClockWithSeconds:showSeconds];

    self.weatherHeaderRow.hidden = !showWeather;
    self.currentRow.hidden = !showWeather;
    self.aqiRow.hidden = !showWeather;
    self.forecastStack.hidden = !showForecast;
    self.speedRow.hidden = !showSpeed;
    self.uptimeRow.hidden = !showUptime;

    self.uptimeLabel.text = [self uptimeText];

    if (showWeather && _condition) {
        self.locationLabel.text = _condition.locationName ?: @"--";
        self.conditionLabel.text = [self chineseCondition:_condition.conditionText];
        self.currentTempLabel.text = [NSString stringWithFormat:@"%ld°", (long)_condition.tempC];
        self.highLowLabel.text = [NSString stringWithFormat:@"%ld° / %ld°",
                                  (long)_condition.lowC, (long)_condition.highC];
        self.aqiLabel.text = [NSString stringWithFormat:@"● 空气%@ %ld",
                              _condition.aqiLevel ?: @"--", (long)_condition.aqi];
        self.currentIcon.image = [UIImage imageNamed:@"partlycloudy"] ?:
            [UIImage systemImageNamed:@"cloud.sun.fill"];
    }

    if (showForecast) {
        NSInteger days = [WCPPrefs integerForKey:kWCForecastDays default:3];
        [self renderForecastDays:days];
    }
    [self setNeedsLayout];
}

- (void)renderForecastDays:(NSInteger)days {
    [self.forecastStack.arrangedSubviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    NSArray *list = _condition.forecasts ?: @[];
    NSInteger count = MIN(days, (NSInteger)list.count);
    for (NSInteger i = 0; i < count; i++) {
        WCDayForecast *f = list[i];
        [self.forecastStack addArrangedSubview:[self forecastRow:f]];
    }
}

- (UIView *)forecastRow:(WCDayForecast *)f {
    UIView *row = [UIView new];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [row.heightAnchor constraintEqualToConstant:28].active = YES;

    UILabel *weekday = [UILabel new];
    weekday.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    weekday.textColor = [UIColor colorWithWhite:0.45 alpha:1];
    weekday.text = f.weekday;

    UIImageView *icon = [UIImageView new];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.image = [UIImage systemImageNamed:[self symbolForIcon:f.iconName]];
    icon.tintColor = [UIColor colorWithWhite:0.55 alpha:1];

    UILabel *low = [UILabel new];
    low.font = [UIFont systemFontOfSize:15];
    low.textColor = [UIColor colorWithWhite:0.5 alpha:1];
    low.text = [NSString stringWithFormat:@"%ld°", (long)f.lowC];

    UIView *bar = [UIView new];
    bar.backgroundColor = [UIColor colorWithWhite:0.9 alpha:1];
    bar.layer.cornerRadius = 3;
    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.colors = @[(id)[UIColor colorWithRed:0.3 green:0.8 blue:0.4 alpha:1].CGColor,
                    (id)[UIColor colorWithRed:0.95 green:0.8 blue:0.2 alpha:1].CGColor];
    grad.startPoint = CGPointMake(0, 0.5);
    grad.endPoint = CGPointMake(1, 0.5);
    grad.cornerRadius = 3;
    // 渐变前景条（按高低温区间定位，这里做整段示意）
    UIView *fill = [UIView new];
    fill.layer.cornerRadius = 3;
    [fill.layer addSublayer:grad];

    UILabel *high = [UILabel new];
    high.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    high.textColor = [UIColor colorWithWhite:0.15 alpha:1];
    high.text = [NSString stringWithFormat:@"%ld°", (long)f.highC];

    [row addSubview:weekday];
    [row addSubview:icon];
    [row addSubview:low];
    [row addSubview:bar];
    [row addSubview:high];
    for (UIView *v in @[weekday, icon, low, bar, high]) v.translatesAutoresizingMaskIntoConstraints = NO;

    [NSLayoutConstraint activateConstraints:@[
        [weekday.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
        [weekday.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [icon.leadingAnchor constraintEqualToAnchor:weekday.trailingAnchor constant:14],
        [icon.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:22],
        [icon.heightAnchor constraintEqualToConstant:22],
        [low.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:14],
        [low.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [bar.leadingAnchor constraintEqualToAnchor:low.trailingAnchor constant:12],
        [bar.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [bar.heightAnchor constraintEqualToConstant:6],
        [high.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        [high.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [bar.trailingAnchor constraintEqualToAnchor:high.leadingAnchor constant:-12],
    ]];

    // 渐变填充约束
    fill.translatesAutoresizingMaskIntoConstraints = NO;
    [bar addSubview:fill];
    [NSLayoutConstraint activateConstraints:@[
        [fill.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor],
        [fill.topAnchor constraintEqualToAnchor:bar.topAnchor],
        [fill.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor],
        [fill.widthAnchor constraintEqualToAnchor:bar.widthAnchor multiplier:0.6],
    ]];

    return row;
}

/// 天气状况英文词兜底转中文；无法识别时原样返回
- (NSString *)chineseCondition:(NSString *)raw {
    if (!raw.length) return @"--";
    NSString *lower = raw.lowercaseString;
    if ([lower containsString:@"sunny"] || [lower containsString:@"clear"]) return @"晴";
    if ([lower containsString:@"partly"]) return @"局部多云";
    if ([lower containsString:@"cloud"]) return @"多云";
    if ([lower containsString:@"thunder"]) return @"雷阵雨";
    if ([lower containsString:@"rain"]) return @"雨";
    if ([lower containsString:@"snow"]) return @"雪";
    if ([lower containsString:@"fog"] || [lower containsString:@"haze"]) return @"雾霾";
    return raw;
}

- (NSString *)symbolForIcon:(NSString *)iconName {
    if ([iconName isEqualToString:@"sunny"]) return @"sun.max.fill";
    if ([iconName isEqualToString:@"cloudy"]) return @"cloud.fill";
    return @"cloud.sun.fill";
}

#pragma mark - 时钟

- (void)refreshClockWithSeconds:(BOOL)showSeconds {
    NSDateFormatter *f = [[NSDateFormatter alloc] init];
    f.dateFormat = showSeconds ? @"HH:mm:ss" : @"HH:mm";
    self.clockLabel.text = [f stringFromDate:[NSDate date]];

    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"zh_CN"];
    df.dateFormat = @"yyyy年M月d日 EEEE";
    self.dateLabel.text = [df stringFromDate:[NSDate date]];
}

- (void)startTicker {
    [self stopTicker];
    self.ticker = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES
                                                block:^(NSTimer * _Nonnull t) {
        [self refreshClockWithSeconds:[WCPPrefs boolForKey:kWCShowSeconds default:YES]];
        [self uptimeLabel].text = [self uptimeText];
    }];
    [self refreshClockWithSeconds:[WCPPrefs boolForKey:kWCShowSeconds default:YES]];
    [self startSpeedMonitor];
}

- (void)stopTicker {
    [self.ticker invalidate];
    self.ticker = nil;
    [self stopSpeedMonitor];
}

#pragma mark - 网速监控

- (void)startSpeedMonitor {
    if (![WCPPrefs boolForKey:kWCShowSpeed default:YES]) return;
    if (!self.speedMonitor) {
        self.speedMonitor = [[SpeedMonitor alloc] init];
        __weak typeof(self) weakSelf = self;
        self.speedMonitor.onUpdate = ^(NSString *up, NSString *down) {
            weakSelf.speedUpLabel.text = [NSString stringWithFormat:@"↑ %@", up];
            weakSelf.speedDownLabel.text = [NSString stringWithFormat:@"↓ %@", down];
        };
    }
    [self.speedMonitor start];
}

- (void)stopSpeedMonitor {
    [self.speedMonitor stop];
}

#pragma mark - 开机时长

- (NSString *)uptimeText {
    struct timeval boottime;
    size_t len = sizeof(boottime);
    int mib[2] = {CTL_KERN, KERN_BOOTTIME};
    if (sysctl(mib, 2, &boottime, &len, NULL, 0) != 0) {
        return @"开机时长 --";
    }
    NSTimeInterval up = [[NSDate date] timeIntervalSince1970] - boottime.tv_sec;
    if (up < 0) up = 0;
    long days  = (long)(up / 86400);
    long hours = (long)(up / 3600) % 24;
    long mins  = (long)(up / 60) % 60;
    if (days > 0) {
        return [NSString stringWithFormat:@"开机时长 %ld天 %ld时 %ld分", days, hours, mins];
    }
    return [NSString stringWithFormat:@"开机时长 %ld时 %ld分", hours, mins];
}

- (void)dealloc {
    [self stopTicker];
}

@end
