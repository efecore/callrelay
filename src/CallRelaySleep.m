#import <UIKit/UIKit.h>
#import <stdlib.h>

static NSString *const kPrefsPath = @"/var/mobile/Library/Preferences/com.callrelay.tweak.plist";

static BOOL crIsTurkish(void) {
    NSString *lang = [NSLocale preferredLanguages].firstObject;
    return [lang isKindOfClass:[NSString class]] && [lang.lowercaseString hasPrefix:@"tr"];
}
#define CRLoc(en, tr) (crIsTurkish() ? (tr) : (en))

@interface CallRelaySleepAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation CallRelaySleepAppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:kPrefsPath];
    BOOL wasDeepSleep = [prefs[@"deepSleep"] boolValue];
    BOOL enteringSleep = !wasDeepSleep;

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = enteringSleep
        ? [UIColor colorWithRed:0.078 green:0.118 blue:0.188 alpha:1.0]
        : [UIColor colorWithRed:0.059 green:0.239 blue:0.243 alpha:1.0];

    UILabel *label = [[UILabel alloc] initWithFrame:CGRectInset(vc.view.bounds, 24, 0)];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 0;
    label.textColor = [UIColor whiteColor];
    label.font = [UIFont systemFontOfSize:26.0 weight:UIFontWeightSemibold];
    label.text = enteringSleep
        ? CRLoc(@"Entering\nDeep Sleep...", @"Derin Uyku\nAciliyor...")
        : CRLoc(@"Normal Mode\nActive \u2713", @"Normal Mod\nAktif \u2713");
    [vc.view addSubview:label];

    self.window.rootViewController = vc;
    [self.window makeKeyAndVisible];

    CFStringRef notif = enteringSleep
        ? CFSTR("com.callrelay.tweak.deepsleep")
        : CFSTR("com.callrelay.tweak.normalmode");
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         notif,
                                         NULL, NULL, true);

    double delay = enteringSleep ? 0.9 : 1.1;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        exit(0);
    });
    return YES;
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([CallRelaySleepAppDelegate class]));
    }
}
