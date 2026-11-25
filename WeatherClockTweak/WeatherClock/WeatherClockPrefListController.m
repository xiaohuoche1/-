#import "WeatherClockPrefListController.h"

@implementation WeatherClockPrefListController

- (id)specifiers {
    if (_specifiers == nil) {
        _specifiers = [[self loadSpecifiersFromPlistName:@"Root" target:self] retain];
    }
    return _specifiers;
}

- (void)viewDidLoad {
    [super viewDidLoad];
}

@end
