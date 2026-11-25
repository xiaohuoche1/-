#import "WeatherClockView.h"
#import "WeatherClockPrefs.h"
#import "SpeedMonitor.h"
#import <sys/sysctl.h>

@interface WeatherClockView ()
@property (nonatomic, strong) UIStackView *mainStack;

@property (nonatomic, strong) UILabel *dateLabel;
@property (nonatomic, strong) UILabel *clockLabel;

// 天气区（整体随开关显隐）
@property (nonatomic, strong) UIStackView *weatherStack;
@property (nonatomic, strong) UIView *locRow;
@property (nonatomic, strong) UIImageView *locIcon;
@property (nonatomic, strong) UILabel *locationLabel;
@property (nonatomic, strong) UIView *tempRow;
@property (nonatomic, strong) UIImageView *weatherIcon;
@property (nonatomic, strong) UILabel *currentTempLabel;
@property (nonatomic, strong) UILabel *conditionLabel;
@property (nonatomic, strong) UILabel *highLowLabel;
@property (nonatomic, strong) UIView *aqiRow;
@property (nonatomic, strong) UIView *aqiDot;
@property (nonatomic, strong) UILabel *aqiLabel;

@property (nonatomic, strong) UIStackView *forecastStack;

@property (nonatomic, strong) UILabel *speedLabel;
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
    self.backgroundColor = [UIColor colorWithWhite:0.965 alpha:1];
    self.layer.cornerRadius = 24;
    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOpacity = 0.16;
    self.layer.shadowRadius = 18;
    self.layer.shadowOffset = CGSizeMake(0, 8);
}

- (UILabel *)makeLabel {
    UILabel *l = [[UILabel alloc] init];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    return l;
}

- (UIStackView *)columnStack {
    UIStackView *s = [[UIStackView alloc] init];
    s.axis = UILayoutConstraintAxisVertical;
    s.alignment = UIStackViewAlignmentFill;
    s.translatesAutoresizingMaskIntoConstraints = NO;
    return s;
}

- (void)setupSubviews {
    self.mainStack = [self columnStack];
    self.mainStack.spacing = 12;
    [self addSubview:self.mainStack];

    UILayoutGuide *g = self.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.mainStack.topAnchor constraintEqualToAnchor:g.topAnchor constant:18],
        [self.mainStack.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:20],
        [self.mainStack.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-20],
        [self.mainStack.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-16],
    ]];

    // 日期
    self.dateLabel = [self makeLabel];
    self.dateLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    self.dateLabel.textColor = [UIColor colorWithWhite:0.45 alpha:1];
    [self.mainStack addArrangedSubview:self.dateLabel];

    // 时钟
    self.clockLabel = [self makeLabel];
    self.clockLabel.font = [UIFont systemFontOfSize:44 weight:UIFontWeightHeavy];
    self.clockLabel.textColor = [UIColor colorWithWhite:0.1 alpha:1];
    [self.mainStack addArrangedSubview:self.clockLabel];

    // 天气区（竖排）
    self.weatherStack = [self columnStack];
    self.weatherStack.spacing = 8;
    [self.mainStack addArrangedSubview:self.weatherStack];

    // 定位行
    self.locRow = [UIView new];
    self.locRow.translatesAutoresizingMaskIntoConstraints = NO;
    self.locIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"location.fill"]];
    self.locIcon.translatesAutoresizingMaskIntoConstraints = NO;
    self.locIcon.tintColor = [UIColor colorWithWhite:0.5 alpha:1];
    self.locationLabel = [self makeLabel];
    self.locationLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    self.locationLabel.textColor = [UIColor colorWithWhite:0.4 alpha:1];
    [self.locRow addSubview:self.locIcon];
    [self.locRow addSubview:self.locationLabel];
    [self.weatherStack addArrangedSubview:self.locRow];

    // 温度行
    self.tempRow = [UIView new];
    self.tempRow.translatesAutoresizingMaskIntoConstraints = NO;
    self.weatherIcon = [[UIImageView alloc] init];
    self.weatherIcon.translatesAutoresizingMaskIntoConstraints = NO;
    self.weatherIcon.contentMode = UIViewContentModeScaleAspectFit;
    self.weatherIcon.tintColor = [UIColor colorWithWhite:0.35 alpha:1];
    self.currentTempLabel = [self makeLabel];
    self.currentTempLabel.font = [UIFont systemFontOfSize:30 weight:UIFontWeightSemibold];
    self.currentTempLabel.textColor = [UIColor colorWithWhite:0.12 alpha:1];
    [self.tempRow addSubview:self.weatherIcon];
    [self.tempRow addSubview:self.currentTempLabel];
    [self.weatherStack addArrangedSubview:self.tempRow];

    // 状况（单独一行）
    self.conditionLabel = [self makeLabel];
    self.conditionLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
    self.conditionLabel.textColor = [UIColor colorWithWhite:0.15 alpha:1];
    [self.weatherStack addArrangedSubview:self.conditionLabel];

    // 高低温（单独一行）
    self.highLowLabel = [self makeLabel];
    self.highLowLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    self.highLowLabel.textColor = [UIColor colorWithWhite:0.45 alpha:1];
    [self.weatherStack addArrangedSubview:self.highLowLabel];

    // AQI 行
    self.aqiRow = [UIView new];
    self.aqiRow.translatesAutoresizingMaskIntoConstraints = NO;
    self.aqiDot = [UIView new];
    self.aqiDot.translatesAutoresizingMaskIntoConstraints = NO;
    self.aqiDot.backgroundColor = [UIColor colorWithRed:0.3 green:0.75 blue:0.4 alpha:1];
    self.aqiDot.layer.cornerRadius = 4;
    self.aqiLabel = [self makeLabel];
    self.aqiLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    self.aqiLabel.textColor = [UIColor colorWithWhite:0.4 alpha:1];
    [self.aqiRow addSubview:self.aqiDot];
    [self.aqiRow addSubview:self.aqiLabel];
    [self.weatherStack addArrangedSubview:self.aqiRow];

    // 预报
    self.forecastStack = [self columnStack];
    self.forecastStack.spacing = 10;
    [self.mainStack addArrangedSubview:self.forecastStack];

    // 网速（单独一行）
    self.speedLabel = [self makeLabel];
    self.speedLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.speedLabel.textColor = [UIColor colorWithWhite:0.4 alpha:1];
    [self.mainStack addArrangedSubview:self.speedLabel];

    // 开机时长（单独一行）
    self.uptimeLabel = [self makeLabel];
    self.uptimeLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.uptimeLabel.textColor = [UIColor colorWithWhite:0.4 alpha:1];
    [self.mainStack addArrangedSubview:self.uptimeLabel];

    // 更新时间
    self.updateLabel = [self makeLabel];
    self.updateLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
    self.updateLabel.textColor = [UIColor colorWithWhite:0.55 alpha:1];
    self.updateLabel.textAlignment = NSTextAlignmentRight;
    [self.mainStack addArrangedSubview:self.updateLabel];

    [self applyConstraints];
}

- (void)applyConstraints {
    // 定位行
    [self.locIcon.leadingAnchor constraintEqualToAnchor:self.locRow.leadingAnchor].active = YES;
    [self.locIcon.centerYAnchor constraintEqualToAnchor:self.locRow.centerYAnchor].active = YES;
    [self.locIcon.widthAnchor constraintEqualToConstant:12].active = YES;
    [self.locIcon.heightAnchor constraintEqualToConstant:12].active = YES;
    [self.locationLabel.leadingAnchor constraintEqualToAnchor:self.locIcon.trailingAnchor constant:6].active = YES;
    [self.locationLabel.centerYAnchor constraintEqualToAnchor:self.locRow.centerYAnchor].active = YES;
    [self.locationLabel.trailingAnchor constraintEqualToAnchor:self.locRow.trailingAnchor].active = YES;

    // 温度行
    [self.weatherIcon.leadingAnchor constraintEqualToAnchor:self.tempRow.leadingAnchor].active = YES;
    [self.weatherIcon.centerYAnchor constraintEqualToAnchor:self.tempRow.centerYAnchor].active = YES;
    [self.weatherIcon.widthAnchor constraintEqualToConstant:34].active = YES;
    [self.weatherIcon.heightAnchor constraintEqualToConstant:34].active = YES;
    [self.currentTempLabel.leadingAnchor constraintEqualToAnchor:self.weatherIcon.trailingAnchor constant:10].active = YES;
    [self.currentTempLabel.centerYAnchor constraintEqualToAnchor:self.tempRow.centerYAnchor].active = YES;
    [self.currentTempLabel.trailingAnchor constraintEqualToAnchor:self.tempRow.trailingAnchor].active = YES;

    // AQI 行
    [self.aqiDot.leadingAnchor constraintEqualToAnchor:self.aqiRow.leadingAnchor].active = YES;
    [self.aqiDot.centerYAnchor constraintEqualToAnchor:self.aqiRow.centerYAnchor].active = YES;
    [self.aqiDot.widthAnchor constraintEqualToConstant:8].active = YES;
    [self.aqiDot.heightAnchor constraintEqualToConstant:8].active = YES;
    [self.aqiLabel.leadingAnchor constraintEqualToAnchor:self.aqiDot.trailingAnchor constant:6].active = YES;
    [self.aqiLabel.centerYAnchor constraintEqualToAnchor:self.aqiRow.centerYAnchor].active = YES;
    [self.aqiLabel.trailingAnchor constraintEqualToAnchor:self.aqiRow.trailingAnchor].active = YES;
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

    self.weatherStack.hidden = !showWeather;
    self.forecastStack.hidden = !showForecast;
    self.speedLabel.hidden = !showSpeed;
    self.uptimeLabel.hidden = !showUptime;

    self.uptimeLabel.text = [self uptimeText];

    if (showWeather && _condition) {
        self.locationLabel.text = _condition.locationName ?: @"--";
        self.conditionLabel.text = [self chineseCondition:_condition.conditionText];
        self.currentTempLabel.text = [NSString stringWithFormat:@"%ld°", (long)_condition.tempC];
        self.highLowLabel.text = [NSString stringWithFormat:@"%ld° / %ld°",
                                  (long)_condition.lowC, (long)_condition.highC];
        self.aqiLabel.text = [NSString stringWithFormat:@"空气%@ %ld",
                              _condition.aqiLevel ?: @"--", (long)_condition.aqi];
        self.weatherIcon.image = [UIImage systemImageNamed:[self symbolForIcon:_condition.conditionText]];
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

    UILabel *weekday = [self makeLabel];
    weekday.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    weekday.textColor = [UIColor colorWithWhite:0.45 alpha:1];
    weekday.text = f.weekday;

    UIImageView *icon = [UIImageView new];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.image = [UIImage systemImageNamed:[self symbolForIcon:f.iconName]];
    icon.tintColor = [UIColor colorWithWhite:0.55 alpha:1];

    UILabel *low = [self makeLabel];
    low.font = [UIFont systemFontOfSize:15];
    low.textColor = [UIColor colorWithWhite:0.5 alpha:1];
    low.text = [NSString stringWithFormat:@"%ld°", (long)f.lowC];

    UIView *bar = [UIView new];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    bar.backgroundColor = [UIColor colorWithWhite:0.9 alpha:1];
    bar.layer.cornerRadius = 3;
    UIView *fill = [UIView new];
    fill.translatesAutoresizingMaskIntoConstraints = NO;
    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.colors = @[(id)[UIColor colorWithRed:0.3 green:0.8 blue:0.4 alpha:1].CGColor,
                    (id)[UIColor colorWithRed:0.95 green:0.8 blue:0.2 alpha:1].CGColor];
    grad.startPoint = CGPointMake(0, 0.5);
    grad.endPoint = CGPointMake(1, 0.5);
    grad.cornerRadius = 3;
    [fill.layer addSublayer:grad];

    UILabel *high = [self makeLabel];
    high.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    high.textColor = [UIColor colorWithWhite:0.15 alpha:1];
    high.text = [NSString stringWithFormat:@"%ld°", (long)f.highC];

    [row addSubview:weekday];
    [row addSubview:icon];
    [row addSubview:low];
    [row addSubview:bar];
    [bar addSubview:fill];
    [row addSubview:high];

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
        [fill.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor],
        [fill.topAnchor constraintEqualToAnchor:bar.topAnchor],
        [fill.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor],
        [fill.widthAnchor constraintEqualToAnchor:bar.widthAnchor multiplier:0.6],
    ]];
    return row;
}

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

    NSDateFormatter *uf = [[NSDateFormatter alloc] init];
    uf.dateFormat = @"HH:mm";
    self.updateLabel.text = [NSString stringWithFormat:@"%@ 更新", [uf stringFromDate:[NSDate date]]];
}

- (void)startTicker {
    [self stopTicker];
    __weak typeof(self) weakSelf = self;
    self.ticker = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES
                                                block:^(NSTimer * _Nonnull t) {
        __strong typeof(weakSelf) s = weakSelf;
        if (!s) return;
        [s refreshClockWithSeconds:[WCPPrefs boolForKey:kWCShowSeconds default:YES]];
        s.uptimeLabel.text = [s uptimeText];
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
            weakSelf.speedLabel.text = [NSString stringWithFormat:@"↑%@ ↓%@", up, down];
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
        return @"开机 --";
    }
    NSTimeInterval up = [[NSDate date] timeIntervalSince1970] - boottime.tv_sec;
    if (up < 0) up = 0;
    long days  = (long)(up / 86400);
    long hours = (long)(up / 3600) % 24;
    long mins  = (long)(up / 60) % 60;
    if (days > 0) {
        return [NSString stringWithFormat:@"开机 %ld天%ld时", days, hours];
    }
    return [NSString stringWithFormat:@"开机 %ld时%ld分", hours, mins];
}

- (void)dealloc {
    [self stopTicker];
}

@end
