#import "WeatherClockView.h"
#import "WeatherClockPrefs.h"
#import "SpeedMonitor.h"
#import <sys/sysctl.h>

@interface WeatherClockView ()
@property (nonatomic, strong) UIStackView *mainStack;

@property (nonatomic, strong) UIView *dateRow;
@property (nonatomic, strong) UILabel *dateLabel;
@property (nonatomic, strong) UILabel *conditionLabel;

@property (nonatomic, strong) UIView *timeRow;
@property (nonatomic, strong) UILabel *clockLabel;
@property (nonatomic, strong) UIView *tempCol;
@property (nonatomic, strong) UILabel *currentTempLabel;
@property (nonatomic, strong) UILabel *highLowLabel;

@property (nonatomic, strong) UIView *locRow;
@property (nonatomic, strong) UILabel *locationLabel;
@property (nonatomic, strong) UILabel *aqiLabel;

@property (nonatomic, strong) UIStackView *forecastStack;

@property (nonatomic, strong) UIView *metaRow;
@property (nonatomic, strong) UILabel *speedUpLabel;
@property (nonatomic, strong) UILabel *speedDownLabel;
@property (nonatomic, strong) UILabel *uptimeLabel;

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
    self.backgroundColor = [UIColor colorWithWhite:0.97 alpha:1];
    self.layer.cornerRadius = 20;
    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOpacity = 0.14;
    self.layer.shadowRadius = 14;
    self.layer.shadowOffset = CGSizeMake(0, 6);
}

- (UILabel *)makeLabel {
    UILabel *l = [[UILabel alloc] init];
    l.translatesAutoresizingMaskIntoConstraints = NO;
    return l;
}

- (void)setupSubviews {
    // 主纵向栈
    self.mainStack = [[UIStackView alloc] init];
    self.mainStack.axis = UILayoutConstraintAxisVertical;
    self.mainStack.spacing = 10;
    self.mainStack.alignment = UIStackViewAlignmentFill;
    self.mainStack.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:self.mainStack];

    UILayoutGuide *g = self.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.mainStack.topAnchor constraintEqualToAnchor:g.topAnchor constant:14],
        [self.mainStack.leadingAnchor constraintEqualToAnchor:g.leadingAnchor constant:16],
        [self.mainStack.trailingAnchor constraintEqualToAnchor:g.trailingAnchor constant:-16],
        [self.mainStack.bottomAnchor constraintEqualToAnchor:g.bottomAnchor constant:-14],
    ]];

    // 行1：日期 + 状况
    self.dateRow = [UIView new];
    self.dateLabel = [self makeLabel];
    self.dateLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    self.dateLabel.textColor = [UIColor colorWithWhite:0.45 alpha:1];
    self.conditionLabel = [self makeLabel];
    self.conditionLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    self.conditionLabel.textColor = [UIColor colorWithWhite:0.15 alpha:1];
    self.conditionLabel.textAlignment = NSTextAlignmentRight;
    [self.dateRow addSubview:self.dateLabel];
    [self.dateRow addSubview:self.conditionLabel];
    [self.mainStack addArrangedSubview:self.dateRow];

    // 行2：时钟 + 温度
    self.timeRow = [UIView new];
    self.clockLabel = [self makeLabel];
    self.clockLabel.font = [UIFont systemFontOfSize:30 weight:UIFontWeightHeavy];
    self.clockLabel.textColor = [UIColor colorWithWhite:0.1 alpha:1];
    self.tempCol = [UIView new];
    self.currentTempLabel = [self makeLabel];
    self.currentTempLabel.font = [UIFont systemFontOfSize:26 weight:UIFontWeightSemibold];
    self.currentTempLabel.textColor = [UIColor colorWithWhite:0.12 alpha:1];
    self.currentTempLabel.textAlignment = NSTextAlignmentRight;
    self.highLowLabel = [self makeLabel];
    self.highLowLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.highLowLabel.textColor = [UIColor colorWithWhite:0.45 alpha:1];
    self.highLowLabel.textAlignment = NSTextAlignmentRight;
    [self.tempCol addSubview:self.currentTempLabel];
    [self.tempCol addSubview:self.highLowLabel];
    [self.timeRow addSubview:self.clockLabel];
    [self.timeRow addSubview:self.tempCol];
    [self.mainStack addArrangedSubview:self.timeRow];

    // 行3：定位 + AQI
    self.locRow = [UIView new];
    self.locationLabel = [self makeLabel];
    self.locationLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.locationLabel.textColor = [UIColor colorWithWhite:0.4 alpha:1];
    self.aqiLabel = [self makeLabel];
    self.aqiLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.aqiLabel.textColor = [UIColor colorWithWhite:0.4 alpha:1];
    self.aqiLabel.textAlignment = NSTextAlignmentRight;
    [self.locRow addSubview:self.locationLabel];
    [self.locRow addSubview:self.aqiLabel];
    [self.mainStack addArrangedSubview:self.locRow];

    // 预报
    self.forecastStack = [[UIStackView alloc] init];
    self.forecastStack.axis = UILayoutConstraintAxisVertical;
    self.forecastStack.spacing = 10;
    [self.mainStack addArrangedSubview:self.forecastStack];

    // 行4：网速 + 开机时长
    self.metaRow = [UIView new];
    self.speedUpLabel = [self makeLabel];
    self.speedUpLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.speedUpLabel.textColor = [UIColor colorWithWhite:0.4 alpha:1];
    self.speedDownLabel = [self makeLabel];
    self.speedDownLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.speedDownLabel.textColor = [UIColor colorWithWhite:0.4 alpha:1];
    self.speedDownLabel.textAlignment = NSTextAlignmentCenter;
    self.uptimeLabel = [self makeLabel];
    self.uptimeLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    self.uptimeLabel.textColor = [UIColor colorWithWhite:0.4 alpha:1];
    self.uptimeLabel.textAlignment = NSTextAlignmentRight;
    [self.metaRow addSubview:self.speedUpLabel];
    [self.metaRow addSubview:self.speedDownLabel];
    [self.metaRow addSubview:self.uptimeLabel];
    [self.mainStack addArrangedSubview:self.metaRow];

    [self applyRowConstraints];
}

- (void)applyRowConstraints {
    // 行1
    [self.dateLabel.leadingAnchor constraintEqualToAnchor:self.dateRow.leadingAnchor].active = YES;
    [self.dateLabel.centerYAnchor constraintEqualToAnchor:self.dateRow.centerYAnchor].active = YES;
    [self.conditionLabel.trailingAnchor constraintEqualToAnchor:self.dateRow.trailingAnchor].active = YES;
    [self.conditionLabel.centerYAnchor constraintEqualToAnchor:self.dateRow.centerYAnchor].active = YES;
    [self.dateLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.conditionLabel.leadingAnchor constant:-12].active = YES;

    // 行2
    [self.clockLabel.leadingAnchor constraintEqualToAnchor:self.timeRow.leadingAnchor].active = YES;
    [self.clockLabel.centerYAnchor constraintEqualToAnchor:self.timeRow.centerYAnchor].active = YES;
    [self.tempCol.trailingAnchor constraintEqualToAnchor:self.timeRow.trailingAnchor].active = YES;
    [self.tempCol.centerYAnchor constraintEqualToAnchor:self.timeRow.centerYAnchor].active = YES;
    [self.currentTempLabel.topAnchor constraintEqualToAnchor:self.tempCol.topAnchor].active = YES;
    [self.currentTempLabel.trailingAnchor constraintEqualToAnchor:self.tempCol.trailingAnchor].active = YES;
    [self.highLowLabel.topAnchor constraintEqualToAnchor:self.currentTempLabel.bottomAnchor constant:2].active = YES;
    [self.highLowLabel.trailingAnchor constraintEqualToAnchor:self.tempCol.trailingAnchor].active = YES;
    [self.clockLabel.trailingAnchor constraintLessThanOrEqualToAnchor:self.tempCol.leadingAnchor constant:-12].active = YES;

    // 行3
    [self.locationLabel.leadingAnchor constraintEqualToAnchor:self.locRow.leadingAnchor].active = YES;
    [self.locationLabel.centerYAnchor constraintEqualToAnchor:self.locRow.centerYAnchor].active = YES;
    [self.aqiLabel.trailingAnchor constraintEqualToAnchor:self.locRow.trailingAnchor].active = YES;
    [self.aqiLabel.centerYAnchor constraintEqualToAnchor:self.locRow.centerYAnchor].active = YES;

    // 行4
    [self.speedUpLabel.leadingAnchor constraintEqualToAnchor:self.metaRow.leadingAnchor].active = YES;
    [self.speedUpLabel.centerYAnchor constraintEqualToAnchor:self.metaRow.centerYAnchor].active = YES;
    [self.speedDownLabel.centerXAnchor constraintEqualToAnchor:self.metaRow.centerXAnchor].active = YES;
    [self.speedDownLabel.centerYAnchor constraintEqualToAnchor:self.metaRow.centerYAnchor].active = YES;
    [self.uptimeLabel.trailingAnchor constraintEqualToAnchor:self.metaRow.trailingAnchor].active = YES;
    [self.uptimeLabel.centerYAnchor constraintEqualToAnchor:self.metaRow.centerYAnchor].active = YES;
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

    self.tempCol.hidden = !showWeather;
    self.locRow.hidden = !showWeather;
    self.conditionLabel.hidden = !showWeather;
    self.forecastStack.hidden = !showForecast;

    self.speedUpLabel.hidden = !showSpeed;
    self.speedDownLabel.hidden = !showSpeed;
    self.uptimeLabel.hidden = !showUptime;
    self.metaRow.hidden = (!showSpeed && !showUptime);

    self.uptimeLabel.text = [self uptimeText];

    if (showWeather && _condition) {
        self.locationLabel.text = _condition.locationName ?: @"--";
        self.conditionLabel.text = [self chineseCondition:_condition.conditionText];
        self.currentTempLabel.text = [NSString stringWithFormat:@"%ld°", (long)_condition.tempC];
        self.highLowLabel.text = [NSString stringWithFormat:@"%ld° / %ld°",
                                  (long)_condition.lowC, (long)_condition.highC];
        self.aqiLabel.text = [NSString stringWithFormat:@"空气%@ %ld",
                              _condition.aqiLevel ?: @"--", (long)_condition.aqi];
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
    [row.heightAnchor constraintEqualToConstant:26].active = YES;

    UILabel *weekday = [self makeLabel];
    weekday.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    weekday.textColor = [UIColor colorWithWhite:0.45 alpha:1];
    weekday.text = f.weekday;

    UIImageView *icon = [UIImageView new];
    icon.translatesAutoresizingMaskIntoConstraints = NO;
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.image = [UIImage systemImageNamed:[self symbolForIcon:f.iconName]];
    icon.tintColor = [UIColor colorWithWhite:0.55 alpha:1];

    UILabel *low = [self makeLabel];
    low.font = [UIFont systemFontOfSize:14];
    low.textColor = [UIColor colorWithWhite:0.5 alpha:1];
    low.text = [NSString stringWithFormat:@"%ld°", (long)f.lowC];

    UILabel *high = [self makeLabel];
    high.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    high.textColor = [UIColor colorWithWhite:0.15 alpha:1];
    high.text = [NSString stringWithFormat:@"%ld°", (long)f.highC];

    [row addSubview:weekday];
    [row addSubview:icon];
    [row addSubview:low];
    [row addSubview:high];

    [NSLayoutConstraint activateConstraints:@[
        [weekday.leadingAnchor constraintEqualToAnchor:row.leadingAnchor],
        [weekday.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [icon.leadingAnchor constraintEqualToAnchor:weekday.trailingAnchor constant:14],
        [icon.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:20],
        [icon.heightAnchor constraintEqualToConstant:20],
        [low.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:14],
        [low.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [high.trailingAnchor constraintEqualToAnchor:row.trailingAnchor],
        [high.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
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
}

- (void)startTicker {
    [self stopTicker];
    self.ticker = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES
                                                block:^(NSTimer * _Nonnull t) {
        [self refreshClockWithSeconds:[WCPPrefs boolForKey:kWCShowSeconds default:YES]];
        self.uptimeLabel.text = [self uptimeText];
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
