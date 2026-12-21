#import <UIKit/UIKit.h>
#import <CoreImage/CoreImage.h>
#import <sys/sysctl.h>
#import <sys/stat.h>
#import <stdlib.h>
#import <signal.h>
#import <unistd.h>

@interface PSSpecifier : NSObject
@property (nonatomic, assign) SEL buttonAction;
+ (instancetype)preferenceSpecifierNamed:(NSString *)title
                                  target:(id)target
                                     set:(SEL)set
                                     get:(SEL)get
                                  detail:(Class)detail
                                    cell:(NSInteger)cell
                                    edit:(Class)edit;
+ (instancetype)groupSpecifierWithName:(NSString *)name;
- (void)setProperty:(id)property forKey:(NSString *)key;
@end

@interface PSListController : UIViewController {
    NSArray *_specifiers;
}
- (NSArray *)specifiers;
- (void)reloadSpecifiers;
@end

static NSString *const kPrefsPath  = @"/var/mobile/Library/Preferences/com.callrelay.tweak.plist";
static NSString *const kStatusPath = @"/var/mobile/Library/Preferences/com.callrelay.tweak.status.plist";
static NSString *const kLogPath    = @"/var/mobile/Library/Preferences/com.callrelay.tweak.log";
static NSString *const kTopicPath  = @"/var/mobile/Library/Preferences/com.callrelay.topic.txt";

static BOOL crIsTurkish(void) {
    NSString *lang = [NSLocale preferredLanguages].firstObject;
    return [lang isKindOfClass:[NSString class]] && [lang.lowercaseString hasPrefix:@"tr"];
}
#define CRLoc(en, tr) (crIsTurkish() ? (tr) : (en))

static NSDictionary *crLoadPrefs(void) {
    return [NSDictionary dictionaryWithContentsOfFile:kPrefsPath] ?: @{};
}

static void crWritePrefs(NSMutableDictionary *prefs) {
    [prefs writeToFile:kPrefsPath atomically:YES];
    chmod(kPrefsPath.UTF8String, 0600);
}

static NSString *crCurrentTopicURL(void) {
    NSString *raw = [NSString stringWithContentsOfFile:kTopicPath encoding:NSUTF8StringEncoding error:nil];
    if (!raw.length) return nil;
    raw = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSURL *url = raw.length ? [NSURL URLWithString:raw] : nil;
    if (url && [url.scheme.lowercaseString isEqualToString:@"https"] && url.host.length > 0) {
        return raw;
    }
    return nil;
}

static NSString *crTopicShareValue(NSString *raw) {
    if (!raw.length) return nil;
    NSURL *url = [NSURL URLWithString:raw];
    if (url && [url.host.lowercaseString isEqualToString:@"ntfy.sh"] && url.path.length > 1) {
        return [url.path substringFromIndex:1];
    }
    return raw;
}

static BOOL crSaveTopicURL(NSString *raw) {
    NSString *trimmed = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSURL *url = trimmed.length ? [NSURL URLWithString:trimmed] : nil;
    if (!url || ![url.scheme.lowercaseString isEqualToString:@"https"] || url.host.length == 0) {
        return NO;
    }
    NSError *err = nil;
    NSString *content = [trimmed stringByAppendingString:@"\n"];
    if (![content writeToFile:kTopicPath atomically:YES encoding:NSUTF8StringEncoding error:&err]) {
        NSLog(@"[CallRelayPrefs] Failed to write topic: %@", err.localizedDescription);
        return NO;
    }
    chmod(kTopicPath.UTF8String, 0600);
    return YES;
}

static NSString *crGenerateRandomTopicURL(void) {
    uint8_t bytes[16];
    arc4random_buf(bytes, sizeof(bytes));
    NSMutableString *hex = [NSMutableString stringWithCapacity:32];
    for (size_t i = 0; i < sizeof(bytes); i++) {
        [hex appendFormat:@"%02x", bytes[i]];
    }
    return [NSString stringWithFormat:@"https://ntfy.sh/callrelay-%@", hex];
}

static UIImage *crGenerateQRCode(NSString *text) {
    if (!text.length) return nil;
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    CIFilter *filter = [CIFilter filterWithName:@"CIQRCodeGenerator"];
    if (!filter) return nil;
    [filter setValue:data forKey:@"inputMessage"];
    [filter setValue:@"M" forKey:@"inputCorrectionLevel"];
    CIImage *ciImg = filter.outputImage;
    if (!ciImg) return nil;
    CIImage *scaled = [ciImg imageByApplyingTransform:CGAffineTransformMakeScale(8.0, 8.0)];
    CIContext *ctx = [CIContext contextWithOptions:nil];
    CGImageRef cgImg = [ctx createCGImage:scaled fromRect:scaled.extent];
    if (!cgImg) return nil;
    UIImage *img = [UIImage imageWithCGImage:cgImg];
    CGImageRelease(cgImg);
    return img;
}

static BOOL crIsDaemonLive(NSDictionary *st) {
    NSNumber *pidNum = st[@"pid"];
    NSDate *loadedAt = st[@"loadedAt"];
    if (!pidNum || pidNum.intValue <= 1 || ![loadedAt isKindOfClass:[NSDate class]]) return NO;

    struct timeval boottime;
    size_t len = sizeof(boottime);
    int mib[2] = { CTL_KERN, KERN_BOOTTIME };
    if (sysctl(mib, 2, &boottime, &len, NULL, 0) == 0) {
        NSDate *bootDate = [NSDate dateWithTimeIntervalSince1970:boottime.tv_sec];
        if ([loadedAt compare:bootDate] == NSOrderedAscending) return NO;
    }
    return (kill(pidNum.intValue, 0) == 0 || errno == EPERM);
}

static UIColor *crAccentBlue(void) {
    return [UIColor colorWithRed:0.0 green:0.478 blue:1.0 alpha:1.0];
}

static UIColor *crSuccessGreen(void) {
    return [UIColor colorWithRed:0.133 green:0.659 blue:0.325 alpha:1.0];
}

static UIColor *crErrorRed(void) {
    return [UIColor colorWithRed:0.878 green:0.204 blue:0.204 alpha:1.0];
}

static UIColor *crSurfaceBg(void) {
    return [UIColor colorWithRed:0.953 green:0.957 blue:0.973 alpha:1.0];
}

static UIColor *crSecondaryText(void) {
    return [UIColor colorWithRed:0.369 green:0.388 blue:0.431 alpha:1.0];
}

#pragma mark - Detailed Log Viewer

@interface CallRelayLogViewController : UIViewController
@property (nonatomic, strong) UITextView *textView;
@end

@implementation CallRelayLogViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = CRLoc(@"Detailed Logs", @"Detayli Loglar");
    self.view.backgroundColor = [UIColor whiteColor];

    self.textView = [[UITextView alloc] initWithFrame:self.view.bounds];
    self.textView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.textView.editable = NO;
    self.textView.selectable = YES;
    self.textView.backgroundColor = [UIColor whiteColor];
    self.textView.textColor = [UIColor blackColor];
    self.textView.font = [UIFont fontWithName:@"Menlo-Regular" size:11.0] ?: [UIFont systemFontOfSize:11.0];
    self.textView.alwaysBounceVertical = YES;
    [self.view addSubview:self.textView];

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:CRLoc(@"Close", @"Kapat")
                                                                             style:UIBarButtonItemStyleDone
                                                                            target:self
                                                                            action:@selector(closeTapped)];
    UIBarButtonItem *copyItem = [[UIBarButtonItem alloc] initWithTitle:CRLoc(@"Copy", @"Kopyala")
                                                                 style:UIBarButtonItemStylePlain
                                                                target:self
                                                                action:@selector(copyTapped)];
    UIBarButtonItem *clearItem = [[UIBarButtonItem alloc] initWithTitle:CRLoc(@"Clear", @"Temizle")
                                                                  style:UIBarButtonItemStylePlain
                                                                 target:self
                                                                 action:@selector(clearTapped)];
    self.navigationItem.rightBarButtonItems = @[copyItem, clearItem];

    [self loadLogs];
}

- (void)loadLogs {
    NSString *text = [NSString stringWithContentsOfFile:kLogPath encoding:NSUTF8StringEncoding error:nil];
    self.textView.text = text.length > 0
        ? text
        : CRLoc(@"No logs yet.\nEnable 'Detailed Logging' in CallRelay Settings to capture events.\n",
                @"Henuz log kaydi yok.\nOlaylari toplamak icin AramaBildir Ayarlar > Detayli Log Kaydi secenegini acin.\n");
    dispatch_async(dispatch_get_main_queue(), ^{
        NSUInteger len = self.textView.text.length;
        if (len > 0) {
            [self.textView scrollRangeToVisible:NSMakeRange(len - 1, 0)];
        }
    });
}

- (void)copyTapped {
    [UIPasteboard generalPasteboard].string = self.textView.text ?: @"";
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:CRLoc(@"Copied", @"Kopyalandi")
                                                                message:CRLoc(@"Logs copied to clipboard.", @"Loglar panoya kopyalandi.")
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:CRLoc(@"OK", @"Tamam") style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)clearTapped {
    unlink(kLogPath.UTF8String);
    [self loadLogs];
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

#pragma mark - Apple-HIG 3-Step Setup Wizard

@interface CallRelaySetupViewController : UIViewController
@property (nonatomic, assign) NSInteger step;
@property (nonatomic, strong) UILabel *stepBadge;
@property (nonatomic, strong) UIView *contentContainer;
@property (nonatomic, weak) UIView *currentCard;
@property (nonatomic, strong) UIButton *backButton;
@property (nonatomic, strong) UIButton *nextButton;
@property (nonatomic, strong) UILabel *testResultLabel;
@property (nonatomic, assign) BOOL waitingForTest;
@property (nonatomic, assign) BOOL observerRegistered;
@property (nonatomic, copy) void (^onDismiss)(void);
- (void)refreshTestResult;
@end

static void onSetupStatusUpdated(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    CallRelaySetupViewController *vc = (__bridge CallRelaySetupViewController *)observer;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (vc.waitingForTest && vc.step == 2 && vc.viewIfLoaded.window) {
            [vc refreshTestResult];
        }
    });
}

@implementation CallRelaySetupViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = crSurfaceBg();
    self.step = 0;

    // Translucent top header bar (iOS 12 safe UIBlurEffectStyleLight)
    UIVisualEffectView *header = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleLight]];
    header.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:header];

    UIView *headerDivider = [[UIView alloc] init];
    headerDivider.translatesAutoresizingMaskIntoConstraints = NO;
    headerDivider.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.08];
    [header.contentView addSubview:headerDivider];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    closeBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [closeBtn setTitle:CRLoc(@"Close", @"Kapat") forState:UIControlStateNormal];
    closeBtn.titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightRegular];
    [closeBtn addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [header.contentView addSubview:closeBtn];

    self.stepBadge = [[UILabel alloc] init];
    self.stepBadge.translatesAutoresizingMaskIntoConstraints = NO;
    self.stepBadge.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    self.stepBadge.textColor = crSecondaryText();
    self.stepBadge.textAlignment = NSTextAlignmentCenter;
    [header.contentView addSubview:self.stepBadge];

    UILabel *brandTitle = [[UILabel alloc] init];
    brandTitle.translatesAutoresizingMaskIntoConstraints = NO;
    brandTitle.text = CRLoc(@"CallRelay", @"AramaBildir");
    brandTitle.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold];
    brandTitle.textColor = [UIColor blackColor];
    [header.contentView addSubview:brandTitle];

    // Step card container
    self.contentContainer = [[UIView alloc] init];
    self.contentContainer.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.contentContainer];

    // Translucent bottom bar
    UIVisualEffectView *footer = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleLight]];
    footer.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:footer];

    UIView *footerDivider = [[UIView alloc] init];
    footerDivider.translatesAutoresizingMaskIntoConstraints = NO;
    footerDivider.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.08];
    [footer.contentView addSubview:footerDivider];

    self.backButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.backButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.backButton setTitle:CRLoc(@"Back", @"Geri") forState:UIControlStateNormal];
    self.backButton.titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightMedium];
    [self.backButton addTarget:self action:@selector(backTapped) forControlEvents:UIControlEventTouchUpInside];
    [footer.contentView addSubview:self.backButton];

    self.nextButton = [self makePrimaryButton:CRLoc(@"Continue", @"Ileri") color:crAccentBlue()];
    [self.nextButton addTarget:self action:@selector(nextTapped) forControlEvents:UIControlEventTouchUpInside];
    [footer.contentView addSubview:self.nextButton];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [header.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [header.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [header.bottomAnchor constraintEqualToAnchor:safe.topAnchor constant:52.0],

        [headerDivider.leadingAnchor constraintEqualToAnchor:header.contentView.leadingAnchor],
        [headerDivider.trailingAnchor constraintEqualToAnchor:header.contentView.trailingAnchor],
        [headerDivider.bottomAnchor constraintEqualToAnchor:header.contentView.bottomAnchor],
        [headerDivider.heightAnchor constraintEqualToConstant:0.5],

        [closeBtn.leadingAnchor constraintEqualToAnchor:header.contentView.leadingAnchor constant:16.0],
        [closeBtn.bottomAnchor constraintEqualToAnchor:header.contentView.bottomAnchor constant:-10.0],

        [brandTitle.centerXAnchor constraintEqualToAnchor:header.contentView.centerXAnchor],
        [brandTitle.centerYAnchor constraintEqualToAnchor:closeBtn.centerYAnchor],

        [self.stepBadge.trailingAnchor constraintEqualToAnchor:header.contentView.trailingAnchor constant:-16.0],
        [self.stepBadge.centerYAnchor constraintEqualToAnchor:closeBtn.centerYAnchor],

        [self.contentContainer.topAnchor constraintEqualToAnchor:header.bottomAnchor],
        [self.contentContainer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.contentContainer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.contentContainer.bottomAnchor constraintEqualToAnchor:footer.topAnchor],

        [footer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [footer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [footer.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [footer.topAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-76.0],

        [footerDivider.leadingAnchor constraintEqualToAnchor:footer.contentView.leadingAnchor],
        [footerDivider.trailingAnchor constraintEqualToAnchor:footer.contentView.trailingAnchor],
        [footerDivider.topAnchor constraintEqualToAnchor:footer.contentView.topAnchor],
        [footerDivider.heightAnchor constraintEqualToConstant:0.5],

        [self.backButton.leadingAnchor constraintEqualToAnchor:footer.contentView.leadingAnchor constant:20.0],
        [self.backButton.topAnchor constraintEqualToAnchor:footer.contentView.topAnchor constant:14.0],
        [self.backButton.heightAnchor constraintEqualToConstant:48.0],

        [self.nextButton.trailingAnchor constraintEqualToAnchor:footer.contentView.trailingAnchor constant:-20.0],
        [self.nextButton.topAnchor constraintEqualToAnchor:footer.contentView.topAnchor constant:14.0],
        [self.nextButton.heightAnchor constraintEqualToConstant:48.0],
        [self.nextButton.widthAnchor constraintGreaterThanOrEqualToConstant:136.0]
    ]];

    [self renderStep:0 direction:0];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!self.observerRegistered) {
        self.observerRegistered = YES;
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        (__bridge const void *)self,
                                        onSetupStatusUpdated,
                                        CFSTR("com.callrelay.tweak.statusupdated"),
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (self.observerRegistered) {
        self.observerRegistered = NO;
        CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                           (__bridge const void *)self,
                                           CFSTR("com.callrelay.tweak.statusupdated"),
                                           NULL);
    }
}

- (void)dealloc {
    if (self.observerRegistered) {
        CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                           (__bridge const void *)self,
                                           CFSTR("com.callrelay.tweak.statusupdated"),
                                           NULL);
    }
}

- (UIButton *)makePrimaryButton:(NSString *)title color:(UIColor *)color {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    b.backgroundColor = color;
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold];
    b.layer.cornerRadius = 12.0;
    b.contentEdgeInsets = UIEdgeInsetsMake(12.0, 20.0, 12.0, 20.0);
    return b;
}

- (UIButton *)makeSecondaryButton:(NSString *)title {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.translatesAutoresizingMaskIntoConstraints = NO;
    b.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.05];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:crAccentBlue() forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium];
    b.layer.cornerRadius = 12.0;
    b.contentEdgeInsets = UIEdgeInsetsMake(12.0, 16.0, 12.0, 16.0);
    return b;
}

- (UIView *)buildCardForStep:(NSInteger)step {
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor whiteColor];
    card.layer.cornerRadius = 18.0;
    card.layer.shadowColor = [UIColor blackColor].CGColor;
    card.layer.shadowOpacity = 0.06f;
    card.layer.shadowRadius = 14.0;
    card.layer.shadowOffset = CGSizeMake(0, 6);

    UIStackView *stack = [[UIStackView alloc] init];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 12.0;
    stack.alignment = UIStackViewAlignmentFill;
    [card addSubview:stack];

    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:24.0],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:20.0],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-20.0],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-24.0]
    ]];

    UILabel *kicker = [[UILabel alloc] init];
    kicker.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
    kicker.textColor = crAccentBlue();

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.font = [UIFont systemFontOfSize:24.0 weight:UIFontWeightBold];
    titleLbl.textColor = [UIColor blackColor];
    titleLbl.numberOfLines = 0;

    UILabel *bodyLbl = [[UILabel alloc] init];
    bodyLbl.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightRegular];
    bodyLbl.textColor = crSecondaryText();
    bodyLbl.numberOfLines = 0;

    [stack addArrangedSubview:kicker];
    [stack addArrangedSubview:titleLbl];
    [stack addArrangedSubview:bodyLbl];
    [stack setCustomSpacing:4.0 afterView:kicker];
    [stack setCustomSpacing:8.0 afterView:titleLbl];
    [stack setCustomSpacing:18.0 afterView:bodyLbl];

    if (step == 0) {
        kicker.text = CRLoc(@"STEP 1 OF 3", @"ADIM 1 / 3");
        titleLbl.text = CRLoc(@"Create Private Channel", @"Gizli Kanal Olustur");
        bodyLbl.text = CRLoc(@"Generate a 128-bit random HTTPS ntfy topic. Stored locally with chmod 0600 — never shared.",
                             @"128-bit rastgele HTTPS ntfy konusu olustur. Cihazda chmod 0600 ile saklanir, disari sizmaz.");

        NSString *cur = crCurrentTopicURL();
        UILabel *statusPill = [[UILabel alloc] init];
        statusPill.textAlignment = NSTextAlignmentCenter;
        statusPill.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
        statusPill.layer.cornerRadius = 10.0;
        statusPill.layer.masksToBounds = YES;
        [statusPill.heightAnchor constraintEqualToConstant:34.0].active = YES;
        if (cur) {
            statusPill.text = CRLoc(@"  HTTPS Topic Ready  ", @"  HTTPS Topic Hazir  ");
            statusPill.textColor = crSuccessGreen();
            statusPill.backgroundColor = [UIColor colorWithRed:0.133 green:0.659 blue:0.325 alpha:0.12];
        } else {
            statusPill.text = CRLoc(@"  No Topic Yet  ", @"  Henuz Topic Yok  ");
            statusPill.textColor = crErrorRed();
            statusPill.backgroundColor = [UIColor colorWithRed:0.878 green:0.204 blue:0.204 alpha:0.10];
        }
        [stack addArrangedSubview:statusPill];

        UIButton *genBtn = [self makePrimaryButton:CRLoc(@"Generate 128-bit Topic", @"128-bit Rastgele Topic Olustur") color:crAccentBlue()];
        [genBtn.heightAnchor constraintEqualToConstant:46.0].active = YES;
        [genBtn addTarget:self action:@selector(generateTopicTapped) forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:genBtn];

        UIButton *customBtn = [self makeSecondaryButton:CRLoc(@"Enter Custom HTTPS URL", @"Ozel HTTPS URL Gir")];
        [customBtn.heightAnchor constraintEqualToConstant:44.0].active = YES;
        [customBtn addTarget:self action:@selector(customURLTapped) forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:customBtn];

        UIButton *tokenBtn = [self makeSecondaryButton:CRLoc(@"Set Bearer Token (Optional)", @"Bearer Token Ekle (Istege Bagli)")];
        [tokenBtn.heightAnchor constraintEqualToConstant:44.0].active = YES;
        [tokenBtn addTarget:self action:@selector(tokenTapped) forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:tokenBtn];
    } else if (step == 1) {
        kicker.text = CRLoc(@"STEP 2 OF 3", @"ADIM 2 / 3");
        titleLbl.text = CRLoc(@"Connect Receiver", @"Diger Cihazi Bagla");
        bodyLbl.text = CRLoc(@"Scan this QR to copy the topic name (won't open Safari) or use AirDrop, then paste it into ntfy '+' on your main phone.",
                             @"Bu QR kodu okutup topic adini kopyala (Safari acilmaz) veya AirDrop ile gonder; ardindan ana telefonundaki ntfy '+' ekranina yapistir.");

        NSString *cur = crCurrentTopicURL();
        NSString *shareVal = crTopicShareValue(cur);
        UIImage *qr = crGenerateQRCode(shareVal);
        if (qr && shareVal.length > 0) {
            UIImageView *iv = [[UIImageView alloc] initWithImage:qr];
            iv.contentMode = UIViewContentModeScaleAspectFit;
            iv.layer.magnificationFilter = kCAFilterNearest;
            iv.translatesAutoresizingMaskIntoConstraints = NO;
            [iv.heightAnchor constraintEqualToConstant:164.0].active = YES;
            [stack addArrangedSubview:iv];

            UILabel *topicLbl = [[UILabel alloc] init];
            topicLbl.text = shareVal;
            topicLbl.font = [UIFont fontWithName:@"Menlo-Regular" size:10.5] ?: [UIFont systemFontOfSize:10.5];
            topicLbl.textColor = crSecondaryText();
            topicLbl.textAlignment = NSTextAlignmentCenter;
            topicLbl.numberOfLines = 2;
            topicLbl.lineBreakMode = NSLineBreakByCharWrapping;
            [stack addArrangedSubview:topicLbl];

            UIButton *copyBtn = [self makePrimaryButton:CRLoc(@"Copy Topic Name", @"Topic Adini Kopyala") color:crAccentBlue()];
            [copyBtn.heightAnchor constraintEqualToConstant:44.0].active = YES;
            [copyBtn addTarget:self action:@selector(copyTopicTapped) forControlEvents:UIControlEventTouchUpInside];
            [stack addArrangedSubview:copyBtn];

            UIButton *shareBtn = [self makeSecondaryButton:CRLoc(@"Share / AirDrop", @"Paylas / AirDrop")];
            [shareBtn.heightAnchor constraintEqualToConstant:42.0].active = YES;
            [shareBtn addTarget:self action:@selector(shareTopicTapped) forControlEvents:UIControlEventTouchUpInside];
            [stack addArrangedSubview:shareBtn];
        } else {
            UILabel *warn = [[UILabel alloc] init];
            warn.text = CRLoc(@"Go back to Step 1 and create a topic first.", @"Once Adim 1'e donup bir topic olustur.");
            warn.textColor = crErrorRed();
            warn.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium];
            warn.textAlignment = NSTextAlignmentCenter;
            warn.numberOfLines = 0;
            [stack addArrangedSubview:warn];
        }
    } else {
        kicker.text = CRLoc(@"STEP 3 OF 3", @"ADIM 3 / 3");
        titleLbl.text = CRLoc(@"Live Verification", @"Canli Test");
        bodyLbl.text = CRLoc(@"Send a real notification through SpringBoard to verify TLS, permissions, and instant delivery.",
                             @"TLS, izinler ve anlik iletimi dogrulamak icin SpringBoard uzerinden gercek bir test bildirimi gonder.");

        UIButton *testBtn = [self makePrimaryButton:CRLoc(@"Send Test Notification", @"Test Bildirimi Gonder") color:crSuccessGreen()];
        [testBtn.heightAnchor constraintEqualToConstant:48.0].active = YES;
        [testBtn addTarget:self action:@selector(sendWizardTestTapped) forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:testBtn];

        self.testResultLabel = [[UILabel alloc] init];
        self.testResultLabel.numberOfLines = 0;
        self.testResultLabel.textAlignment = NSTextAlignmentCenter;
        self.testResultLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium];
        self.testResultLabel.textColor = crSecondaryText();
        self.testResultLabel.text = CRLoc(@"Waiting for test...", @"Test bekleniyor...");
        [stack addArrangedSubview:self.testResultLabel];
    }

    return card;
}

- (void)renderStep:(NSInteger)newStep direction:(NSInteger)dir {
    self.step = newStep;
    self.stepBadge.text = [NSString stringWithFormat:@"%ld / 3", (long)(newStep + 1)];
    self.backButton.hidden = (newStep == 0);
    [self.nextButton setTitle:(newStep == 2 ? CRLoc(@"Done", @"Bitti") : CRLoc(@"Continue", @"Ileri"))
                     forState:UIControlStateNormal];

    UIView *oldCard = self.currentCard;
    for (UIView *sub in self.contentContainer.subviews) {
        if (sub != oldCard) [sub removeFromSuperview];
    }
    UIView *newCard = [self buildCardForStep:newStep];
    self.currentCard = newCard;
    [self.contentContainer addSubview:newCard];

    [NSLayoutConstraint activateConstraints:@[
        [newCard.centerYAnchor constraintEqualToAnchor:self.contentContainer.centerYAnchor],
        [newCard.leadingAnchor constraintEqualToAnchor:self.contentContainer.leadingAnchor constant:20.0],
        [newCard.trailingAnchor constraintEqualToAnchor:self.contentContainer.trailingAnchor constant:-20.0],
        [newCard.topAnchor constraintGreaterThanOrEqualToAnchor:self.contentContainer.topAnchor constant:16.0],
        [newCard.bottomAnchor constraintLessThanOrEqualToAnchor:self.contentContainer.bottomAnchor constant:-16.0]
    ]];

    if (!oldCard) return;

    BOOL reduceMotion = UIAccessibilityIsReduceMotionEnabled();
    if (reduceMotion) {
        newCard.alpha = 0.0;
        [UIView animateWithDuration:0.20 animations:^{
            newCard.alpha = 1.0;
            oldCard.alpha = 0.0;
        } completion:^(BOOL finished) {
            [oldCard removeFromSuperview];
        }];
    } else {
        CGFloat offset = (dir >= 0 ? 48.0 : -48.0);
        newCard.transform = CGAffineTransformMakeTranslation(offset, 0);
        newCard.alpha = 0.0;
        [UIView animateWithDuration:0.35
                              delay:0.0
             usingSpringWithDamping:1.0
              initialSpringVelocity:0.0
                            options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                         animations:^{
            newCard.transform = CGAffineTransformIdentity;
            newCard.alpha = 1.0;
            oldCard.transform = CGAffineTransformMakeTranslation(-offset, 0);
            oldCard.alpha = 0.0;
        } completion:^(BOOL finished) {
            [oldCard removeFromSuperview];
        }];
    }
}

- (void)generateTopicTapped {
    NSString *url = crGenerateRandomTopicURL();
    if (crSaveTopicURL(url)) {
        [UIPasteboard generalPasteboard].string = crTopicShareValue(url) ?: url;
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
        [self renderStep:0 direction:0];
    } else {
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
    }
}

- (void)customURLTapped {
    UIAlertController *input = [UIAlertController alertControllerWithTitle:CRLoc(@"HTTPS Topic URL", @"HTTPS Topic URL")
                                                                   message:CRLoc(@"Must start with https://", @"https:// ile baslamali")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [input addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = crCurrentTopicURL() ?: @"https://ntfy.sh/";
        tf.keyboardType = UIKeyboardTypeURL;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    __weak UIAlertController *weakInput = input;
    __weak typeof(self) weakSelf = self;
    [input addAction:[UIAlertAction actionWithTitle:CRLoc(@"Cancel", @"Iptal") style:UIAlertActionStyleCancel handler:nil]];
    [input addAction:[UIAlertAction actionWithTitle:CRLoc(@"Save", @"Kaydet") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *val = weakInput.textFields.firstObject.text ?: @"";
        if (crSaveTopicURL(val)) {
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
            [weakSelf renderStep:0 direction:0];
        } else {
            [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
        }
    }]];
    [self presentViewController:input animated:YES completion:nil];
}

- (void)tokenTapped {
    UIAlertController *input = [UIAlertController alertControllerWithTitle:CRLoc(@"ntfy Bearer Token", @"ntfy Bearer Token")
                                                                   message:CRLoc(@"Optional access token (leave empty to clear).", @"Istege bagli erisim tokeni (silmek icin bos birak).")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [input addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = crLoadPrefs()[@"ntfyToken"] ?: @"";
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.secureTextEntry = YES;
    }];
    __weak UIAlertController *weakInput = input;
    [input addAction:[UIAlertAction actionWithTitle:CRLoc(@"Cancel", @"Iptal") style:UIAlertActionStyleCancel handler:nil]];
    [input addAction:[UIAlertAction actionWithTitle:CRLoc(@"Save", @"Kaydet") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *val = [weakInput.textFields.firstObject.text ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSMutableDictionary *prefs = [crLoadPrefs() mutableCopy];
        if (val.length > 0) {
            prefs[@"ntfyToken"] = val;
        } else {
            [prefs removeObjectForKey:@"ntfyToken"];
        }
        crWritePrefs(prefs);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("com.callrelay.tweak.prefschanged"),
                                             NULL, NULL, true);
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    }]];
    [self presentViewController:input animated:YES completion:nil];
}

- (void)copyTopicTapped {
    NSString *shareVal = crTopicShareValue(crCurrentTopicURL());
    if (shareVal.length > 0) {
        [UIPasteboard generalPasteboard].string = shareVal;
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:CRLoc(@"Copied", @"Kopyalandi")
                                                                    message:[NSString stringWithFormat:CRLoc(@"Paste this into ntfy '+':\n\n%@", @"ntfy '+' ekranina yapistir:\n\n%@"), shareVal]
                                                             preferredStyle:UIAlertControllerStyleAlert];
        [ac addAction:[UIAlertAction actionWithTitle:CRLoc(@"OK", @"Tamam") style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:ac animated:YES completion:nil];
    }
}

- (void)shareTopicTapped {
    NSString *shareVal = crTopicShareValue(crCurrentTopicURL());
    if (!shareVal.length) return;
    UIActivityViewController *avc = [[UIActivityViewController alloc] initWithActivityItems:@[shareVal] applicationActivities:nil];
    if (avc.popoverPresentationController) {
        avc.popoverPresentationController.sourceView = self.view;
        avc.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
        avc.popoverPresentationController.permittedArrowDirections = 0;
    }
    [self presentViewController:avc animated:YES completion:nil];
}

- (void)sendWizardTestTapped {
    NSDictionary *st = [NSDictionary dictionaryWithContentsOfFile:kStatusPath] ?: @{};
    if (!crIsDaemonLive(st)) {
        self.testResultLabel.textColor = crErrorRed();
        self.testResultLabel.text = CRLoc(@"SpringBoard tweak is not active. Please Respring first.", @"Tweak SpringBoard'da aktif degil. Once Respring yapin.");
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
        return;
    }
    if (!crCurrentTopicURL()) {
        self.testResultLabel.textColor = crErrorRed();
        self.testResultLabel.text = CRLoc(@"No valid HTTPS topic found. Go back to Step 1.", @"Gecerli HTTPS topic yok. Adim 1'e donun.");
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
        return;
    }
    self.waitingForTest = YES;
    self.testResultLabel.textColor = crAccentBlue();
    self.testResultLabel.text = CRLoc(@"Sending test notification...", @"Test bildirimi gonderiliyor...");
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.callrelay.tweak.test"),
                                         NULL, NULL, true);
}

- (void)refreshTestResult {
    NSDictionary *st = [NSDictionary dictionaryWithContentsOfFile:kStatusPath] ?: @{};
    NSInteger code = [st[@"lastHTTPStatus"] integerValue];
    NSInteger latency = [st[@"lastLatencyMs"] integerValue];
    NSString *err = st[@"lastError"];
    self.waitingForTest = NO;

    if (code >= 200 && code < 300) {
        self.testResultLabel.textColor = crSuccessGreen();
        if (latency > 0) {
            self.testResultLabel.text = [NSString stringWithFormat:CRLoc(@"Success! HTTP %ld (%ld ms)", @"Basarili! HTTP %ld (%ld ms)"), (long)code, (long)latency];
        } else {
            self.testResultLabel.text = [NSString stringWithFormat:CRLoc(@"Success! HTTP %ld", @"Basarili! HTTP %ld"), (long)code];
        }
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    } else {
        self.testResultLabel.textColor = crErrorRed();
        self.testResultLabel.text = [NSString stringWithFormat:CRLoc(@"Failed: %@", @"Hata: %@"), err.length ? err : @"Unknown"];
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeError];
    }
}

- (void)backTapped {
    if (self.step > 0) {
        [self renderStep:self.step - 1 direction:-1];
    }
}

- (void)nextTapped {
    if (self.step < 2) {
        [self renderStep:self.step + 1 direction:1];
    } else {
        [self closeTapped];
    }
}

- (void)closeTapped {
    void (^cb)(void) = self.onDismiss;
    [self dismissViewControllerAnimated:YES completion:^{
        if (cb) cb();
    }];
}

@end

#pragma mark - Settings Root Controller

@interface CallRelayPrefsController : PSListController
@property (nonatomic, assign) BOOL observerRegistered;
@end

static void onStatusUpdated(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    CallRelayPrefsController *ctrl = (__bridge CallRelayPrefsController *)observer;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (ctrl.viewIfLoaded.window) {
            [ctrl reloadSpecifiers];
        }
    });
}

@implementation CallRelayPrefsController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = CRLoc(@"CallRelay", @"AramaBildir");
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!self.observerRegistered) {
        self.observerRegistered = YES;
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        (__bridge const void *)self,
                                        onStatusUpdated,
                                        CFSTR("com.callrelay.tweak.statusupdated"),
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
    }
    [self reloadSpecifiers];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (self.observerRegistered) {
        self.observerRegistered = NO;
        CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                           (__bridge const void *)self,
                                           CFSTR("com.callrelay.tweak.statusupdated"),
                                           NULL);
    }
}

- (void)dealloc {
    if (self.observerRegistered) {
        CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                           (__bridge const void *)self,
                                           CFSTR("com.callrelay.tweak.statusupdated"),
                                           NULL);
    }
}

- (NSDictionary *)statusDict {
    return [NSDictionary dictionaryWithContentsOfFile:kStatusPath] ?: @{};
}

- (void)showAlert:(NSString *)title message:(NSString *)message {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title
                                                                message:message
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:CRLoc(@"OK", @"Tamam") style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (NSString *)formatDate:(NSDate *)date {
    if (![date isKindOfClass:[NSDate class]]) return @"-";
    static NSDateFormatter *fmt = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        fmt = [[NSDateFormatter alloc] init];
        fmt.dateFormat = @"dd.MM HH:mm:ss";
    });
    return [fmt stringFromDate:date];
}

- (id)getEnabled:(PSSpecifier *)spec {
    id val = crLoadPrefs()[@"enabled"];
    return val ? val : @YES;
}

- (void)setEnabled:(id)value specifier:(PSSpecifier *)spec {
    BOOL on = [value boolValue];
    NSMutableDictionary *prefs = [crLoadPrefs() mutableCopy];
    BOOL wasDeepSleep = [prefs[@"deepSleep"] boolValue];
    if (on && wasDeepSleep && crIsDaemonLive([self statusDict])) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("com.callrelay.tweak.normalmode"),
                                             NULL, NULL, true);
        [self reloadSpecifiers];
        return;
    }
    prefs[@"enabled"] = @(on);
    if (on) {
        prefs[@"deepSleep"] = @NO;
    }
    crWritePrefs(prefs);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.callrelay.tweak.prefschanged"),
                                         NULL, NULL, true);
    [self reloadSpecifiers];
}

- (id)getDebugLog:(PSSpecifier *)spec {
    id val = crLoadPrefs()[@"debugLog"];
    return val ? val : @NO;
}

- (void)setDebugLog:(id)value specifier:(PSSpecifier *)spec {
    BOOL on = [value boolValue];
    NSMutableDictionary *prefs = [crLoadPrefs() mutableCopy];
    prefs[@"debugLog"] = @(on);
    crWritePrefs(prefs);
    if (!on) {
        unlink(kLogPath.UTF8String);
    }
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.callrelay.tweak.prefschanged"),
                                         NULL, NULL, true);
    [self reloadSpecifiers];
}

- (id)getKeepHotspot:(PSSpecifier *)spec {
    id val = crLoadPrefs()[@"keepHotspot"];
    return val ? val : @NO;
}

- (void)setKeepHotspot:(id)value specifier:(PSSpecifier *)spec {
    BOOL on = [value boolValue];
    NSMutableDictionary *prefs = [crLoadPrefs() mutableCopy];
    prefs[@"keepHotspot"] = @(on);
    crWritePrefs(prefs);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.callrelay.tweak.prefschanged"),
                                         NULL, NULL, true);
    [self reloadSpecifiers];
}

- (id)getHotspotStatus:(PSSpecifier *)spec {
    NSDictionary *st = [self statusDict];
    if (!crIsDaemonLive(st)) return CRLoc(@"Inactive", @"Pasif");
    NSDictionary *prefs = crLoadPrefs();
    if ([prefs[@"deepSleep"] boolValue]) return CRLoc(@"Paused (Deep Sleep)", @"Duraklatildi (Derin Uyku)");
    if (![prefs[@"keepHotspot"] boolValue]) return CRLoc(@"Off", @"Kapali");
    NSNumber *misNum = st[@"hotspotMIS"];
    if (![misNum isKindOfClass:[NSNumber class]]) return CRLoc(@"Active (Checking...)", @"Aktif (Kontrol ediliyor...)");
    if (misNum.intValue < 0) return CRLoc(@"Unavailable", @"Desteklenmiyor");
    if (misNum.intValue != 0) return CRLoc(@"Broadcasting (45s)", @"Yayinda (45s)");
    return CRLoc(@"Off in iOS Settings", @"iOS Ayarlarindan Kapali");
}

- (void)rearmHotspotTapped:(PSSpecifier *)spec {
    if (!crIsDaemonLive([self statusDict])) {
        [self showAlert:CRLoc(@"Tweak Not Active", @"Tweak Aktif Degil")
                message:CRLoc(@"CallRelay is not loaded in SpringBoard yet. Please Respring first.", @"AramaBildir SpringBoard'da yuklu gorunmuyor. Once Respring yapin.")];
        return;
    }
    if ([crLoadPrefs()[@"deepSleep"] boolValue]) {
        [self showAlert:CRLoc(@"Deep Sleep Active", @"Derin Uyku Aktif")
                message:CRLoc(@"Wake to Normal Mode before re-arming Personal Hotspot.", @"Erisim Noktasini tazelemek icin once Normal Moda donun.")];
        return;
    }
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.callrelay.tweak.hotspotcheck"),
                                         NULL, NULL, true);
    [self showAlert:CRLoc(@"Hotspot Checked", @"Erisim Noktasi Kontrol Edildi")
            message:CRLoc(@"If Personal Hotspot is enabled in iOS Settings, its 90-second timer has been reset. Live status updates in a moment.", @"Kisisel Erisim Noktasi iOS Ayarlarinda aciksa 90 saniyelik sayaci sifirlandi. Durum birazdan guncellenir.")];
}

- (id)getLiveStatus:(PSSpecifier *)spec {
    NSDictionary *st = [self statusDict];
    if (!crIsDaemonLive(st)) return CRLoc(@"Inactive (Respring required)", @"Pasif (Respring gerekli)");
    if ([crLoadPrefs()[@"deepSleep"] boolValue]) return CRLoc(@"Deep Sleep", @"Derin Uyku");
    BOOL enabled = [[self getEnabled:nil] boolValue];
    if (!enabled) return CRLoc(@"Disabled", @"Kapali");
    return [NSString stringWithFormat:CRLoc(@"Active (v%@)", @"Aktif (v%@)"), st[@"version"] ?: @"1.1.2"];
}

- (id)getLoadedAt:(PSSpecifier *)spec {
    return [self formatDate:[self statusDict][@"loadedAt"]];
}

- (id)getTopicStatus:(PSSpecifier *)spec {
    return crCurrentTopicURL()
        ? CRLoc(@"Ready (HTTPS)", @"Hazir (HTTPS)")
        : CRLoc(@"Missing / Invalid", @"Eksik / Gecersiz");
}

- (id)getDeviceNameDisplay:(PSSpecifier *)spec {
    NSString *custom = crLoadPrefs()[@"deviceName"];
    if ([custom isKindOfClass:[NSString class]] && custom.length > 0) {
        return custom;
    }
    return [UIDevice currentDevice].name ?: CRLoc(@"iOS Device", @"iOS Aygiti");
}

- (id)getLastCaller:(PSSpecifier *)spec {
    NSString *c = [self statusDict][@"lastCaller"];
    return c.length ? c : CRLoc(@"None yet", @"Henuz yok");
}

- (id)getLastResult:(PSSpecifier *)spec {
    NSDictionary *st = [self statusDict];
    NSDate *t = st[@"lastTime"];
    if (![t isKindOfClass:[NSDate class]]) return @"-";
    NSInteger code = [st[@"lastHTTPStatus"] integerValue];
    NSString *ts = [self formatDate:t];
    if (code >= 200 && code < 300) {
        return [NSString stringWithFormat:@"OK (%ld) — %@", (long)code, ts];
    }
    return [NSString stringWithFormat:CRLoc(@"Error — %@", @"Hata — %@"), ts];
}

- (void)openSetupWizardTapped:(PSSpecifier *)spec {
    CallRelaySetupViewController *wiz = [[CallRelaySetupViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    wiz.onDismiss = ^{
        [weakSelf reloadSpecifiers];
    };
    [self presentViewController:wiz animated:YES completion:nil];
}

- (void)deepSleepTapped:(PSSpecifier *)spec {
    if (!crIsDaemonLive([self statusDict])) {
        [self showAlert:CRLoc(@"Tweak Not Active", @"Tweak Aktif Degil")
                message:CRLoc(@"CallRelay is not loaded in SpringBoard yet. Please Respring first.", @"AramaBildir SpringBoard'da yuklu gorunmuyor. Once Respring yapin.")];
        return;
    }
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.callrelay.tweak.deepsleep"),
                                         NULL, NULL, true);
}

- (void)normalModeTapped:(PSSpecifier *)spec {
    if (!crIsDaemonLive([self statusDict])) {
        [self showAlert:CRLoc(@"Tweak Not Active", @"Tweak Aktif Degil")
                message:CRLoc(@"CallRelay is not loaded in SpringBoard yet. Please Respring first.", @"AramaBildir SpringBoard'da yuklu gorunmuyor. Once Respring yapin.")];
        return;
    }
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.callrelay.tweak.normalmode"),
                                         NULL, NULL, true);
    [self showAlert:CRLoc(@"Normal Mode Active", @"Normal Mod Aktif")
            message:CRLoc(@"Airplane Mode and Low Power Mode turned off; Wi-Fi and CallRelay enabled.", @"Ucak Modu ve Dusuk Guc Modu kapatildi; Wi-Fi ve AramaBildir acildi.")];
}

- (void)lockScreenTapped:(PSSpecifier *)spec {
    if (!crIsDaemonLive([self statusDict])) {
        [self showAlert:CRLoc(@"Tweak Not Active", @"Tweak Aktif Degil")
                message:CRLoc(@"CallRelay is not loaded in SpringBoard yet. Please Respring first.", @"AramaBildir SpringBoard'da yuklu gorunmuyor. Once Respring yapin.")];
        return;
    }
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.callrelay.tweak.lockscreen"),
                                         NULL, NULL, true);
}

- (void)topicMenuTapped:(PSSpecifier *)spec {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:CRLoc(@"ntfy Configuration", @"ntfy Yapilandirmasi")
                                                                   message:CRLoc(@"Manage your private HTTPS topic and optional Bearer token", @"Gizli HTTPS topic ve istege bagli Bearer token yonetimi")
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;

    [sheet addAction:[UIAlertAction actionWithTitle:CRLoc(@"Generate 128-bit Random Topic", @"Yeni 128-bit Rastgele Topic Olustur")
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        NSString *newURL = crGenerateRandomTopicURL();
        if (crSaveTopicURL(newURL)) {
            NSString *shareVal = crTopicShareValue(newURL) ?: newURL;
            [UIPasteboard generalPasteboard].string = shareVal;
            [weakSelf reloadSpecifiers];
            [weakSelf showAlert:CRLoc(@"Topic Generated", @"Yeni Topic Olusturuldu")
                        message:[NSString stringWithFormat:CRLoc(@"Copied to clipboard:\n\n%@", @"Panoya kopyalandi:\n\n%@"), shareVal]];
        } else {
            [weakSelf showAlert:CRLoc(@"Error", @"Hata") message:CRLoc(@"Failed to save topic file.", @"Topic dosyasi kaydedilemedi.")];
        }
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:CRLoc(@"Copy Current Topic", @"Mevcut Topic'i Kopyala")
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        NSString *shareVal = crTopicShareValue(crCurrentTopicURL());
        if (shareVal.length > 0) {
            [UIPasteboard generalPasteboard].string = shareVal;
            [weakSelf showAlert:CRLoc(@"Copied", @"Kopyalandi") message:shareVal];
        } else {
            [weakSelf showAlert:CRLoc(@"Missing Topic", @"Topic Eksik") message:CRLoc(@"No valid HTTPS topic URL is saved yet.", @"Kayitli gecerli bir HTTPS topic URL bulunamadi.")];
        }
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:CRLoc(@"Enter Custom HTTPS URL", @"Elle HTTPS URL Gir")
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        UIAlertController *input = [UIAlertController alertControllerWithTitle:CRLoc(@"HTTPS Topic URL", @"HTTPS Topic URL")
                                                                       message:CRLoc(@"Enter your ntfy topic URL (must start with https://).", @"ntfy topic URL adresini girin (https:// ile baslamali).")
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [input addTextFieldWithConfigurationHandler:^(UITextField *tf) {
            tf.text = crCurrentTopicURL() ?: @"https://ntfy.sh/";
            tf.keyboardType = UIKeyboardTypeURL;
            tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
            tf.autocorrectionType = UITextAutocorrectionTypeNo;
            tf.clearButtonMode = UITextFieldViewModeWhileEditing;
        }];
        __weak UIAlertController *weakInput = input;
        [input addAction:[UIAlertAction actionWithTitle:CRLoc(@"Cancel", @"Iptal") style:UIAlertActionStyleCancel handler:nil]];
        [input addAction:[UIAlertAction actionWithTitle:CRLoc(@"Save", @"Kaydet") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            if (crSaveTopicURL(weakInput.textFields.firstObject.text ?: @"")) {
                [weakSelf reloadSpecifiers];
                [weakSelf showAlert:CRLoc(@"Saved", @"Kaydedildi") message:CRLoc(@"Topic URL updated (chmod 600).", @"Topic URL guncellendi (chmod 600).")];
            } else {
                [weakSelf showAlert:CRLoc(@"Invalid URL", @"Gecersiz URL") message:CRLoc(@"Please enter a valid URL starting with https://.", @"Lutfen https:// ile baslayan gecerli bir URL girin.")];
            }
        }]];
        [weakSelf presentViewController:input animated:YES completion:nil];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:CRLoc(@"Set Bearer Token (Optional)", @"Bearer Token Ayarla (Istege Bagli)")
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        UIAlertController *input = [UIAlertController alertControllerWithTitle:CRLoc(@"ntfy Bearer Token", @"ntfy Bearer Token")
                                                                       message:CRLoc(@"Optional access token (leave empty to clear).", @"Istege bagli erisim tokeni (silmek icin bos birakin).")
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [input addTextFieldWithConfigurationHandler:^(UITextField *tf) {
            tf.text = crLoadPrefs()[@"ntfyToken"] ?: @"";
            tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
            tf.autocorrectionType = UITextAutocorrectionTypeNo;
            tf.secureTextEntry = YES;
            tf.clearButtonMode = UITextFieldViewModeWhileEditing;
        }];
        __weak UIAlertController *weakInput = input;
        [input addAction:[UIAlertAction actionWithTitle:CRLoc(@"Cancel", @"Iptal") style:UIAlertActionStyleCancel handler:nil]];
        [input addAction:[UIAlertAction actionWithTitle:CRLoc(@"Save", @"Kaydet") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            NSString *val = [weakInput.textFields.firstObject.text ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            NSMutableDictionary *prefs = [crLoadPrefs() mutableCopy];
            if (val.length > 0) {
                prefs[@"ntfyToken"] = val;
            } else {
                [prefs removeObjectForKey:@"ntfyToken"];
            }
            crWritePrefs(prefs);
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                                 CFSTR("com.callrelay.tweak.prefschanged"),
                                                 NULL, NULL, true);
            [weakSelf showAlert:CRLoc(@"Saved", @"Kaydedildi")
                        message:val.length > 0 ? CRLoc(@"Bearer token saved (chmod 600).", @"Bearer token kaydedildi (chmod 600).") : CRLoc(@"Bearer token cleared.", @"Bearer token temizlendi.")];
        }]];
        [weakSelf presentViewController:input animated:YES completion:nil];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:CRLoc(@"Cancel", @"Iptal") style:UIAlertActionStyleCancel handler:nil]];

    if (sheet.popoverPresentationController) {
        sheet.popoverPresentationController.sourceView = self.view;
        sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
        sheet.popoverPresentationController.permittedArrowDirections = 0;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)editDeviceNameTapped:(PSSpecifier *)spec {
    UIAlertController *input = [UIAlertController alertControllerWithTitle:CRLoc(@"Device Name", @"Cihaz Adi")
                                                                   message:CRLoc(@"Shown in notification titles (leave empty to use system device name).", @"Bildirim basliginda gorunur (varsayilan sistem adi icin bos birakin).")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [input addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = crLoadPrefs()[@"deviceName"] ?: @"";
        tf.placeholder = [UIDevice currentDevice].name ?: CRLoc(@"iOS Device", @"iOS Aygiti");
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    __weak UIAlertController *weakInput = input;
    __weak typeof(self) weakSelf = self;
    [input addAction:[UIAlertAction actionWithTitle:CRLoc(@"Cancel", @"Iptal") style:UIAlertActionStyleCancel handler:nil]];
    [input addAction:[UIAlertAction actionWithTitle:CRLoc(@"Save", @"Kaydet") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *val = [weakInput.textFields.firstObject.text ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSMutableDictionary *prefs = [crLoadPrefs() mutableCopy];
        if (val.length > 0) {
            prefs[@"deviceName"] = val;
        } else {
            [prefs removeObjectForKey:@"deviceName"];
        }
        crWritePrefs(prefs);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFSTR("com.callrelay.tweak.prefschanged"),
                                             NULL, NULL, true);
        [weakSelf reloadSpecifiers];
    }]];
    [self presentViewController:input animated:YES completion:nil];
}

- (void)sendTestTapped:(PSSpecifier *)spec {
    if (!crIsDaemonLive([self statusDict])) {
        [self showAlert:CRLoc(@"Tweak Not Active", @"Tweak Aktif Degil")
                message:CRLoc(@"CallRelay is not loaded in SpringBoard yet. Please Respring first.", @"AramaBildir SpringBoard'da yuklu gorunmuyor. Once Respring yapin.")];
        return;
    }
    if (!crCurrentTopicURL()) {
        [self showAlert:CRLoc(@"Missing Topic", @"Topic Eksik")
                message:CRLoc(@"No valid HTTPS ntfy topic found. Open Setup Wizard to generate one.", @"Gecerli HTTPS ntfy topic bulunamadi. Kurulum Sihirbazini acarak olusturun.")];
        return;
    }
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.callrelay.tweak.test"),
                                         NULL, NULL, true);
    [self showAlert:CRLoc(@"Test Sent", @"Test Gonderildi")
            message:CRLoc(@"Test notification dispatched. Result will appear below in 1-2 seconds.", @"Test bildirimi gonderildi. Sonuc 1-2 saniye icinde asagida gorunur.")];
}

- (void)purgeTapped:(PSSpecifier *)spec {
    unlink(kLogPath.UTF8String);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.callrelay.tweak.purge"),
                                         NULL, NULL, true);
    [self reloadSpecifiers];
    [self showAlert:CRLoc(@"Purged", @"Temizlendi")
            message:CRLoc(@"RAM dedup cache and on-disk logs/history have been cleared.", @"RAM onbellegi ve diskteki log / gecmis arama verileri silindi.")];
}

- (void)refreshTapped:(PSSpecifier *)spec {
    [self reloadSpecifiers];
}

- (void)viewLogsTapped:(PSSpecifier *)spec {
    CallRelayLogViewController *vc = [[CallRelayLogViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    [self presentViewController:nav animated:YES completion:nil];
}

- (NSArray *)specifiers {
    if (!_specifiers) {
        NSMutableArray *list = [NSMutableArray array];

        PSSpecifier *gQuick = [PSSpecifier groupSpecifierWithName:CRLoc(@"Quick Setup", @"Hizli Kurulum")];
        if (!crCurrentTopicURL()) {
            [gQuick setProperty:CRLoc(@"No topic configured yet. Launch the Setup Wizard to generate a private key, scan QR code, and test delivery.", @"Henuz topic ayarlanmamis. Gizli anahtar olusturmak, QR kodu taramak ve test etmek icin Kurulum Sihirbazini baslatin.") forKey:@"footerText"];
        }
        [list addObject:gQuick];

        PSSpecifier *wizBtn = [PSSpecifier preferenceSpecifierNamed:CRLoc(@"Setup Wizard (QR & Test)", @"Kurulum Sihirbazi (QR & Test)") target:self set:NULL get:NULL detail:Nil cell:13 edit:Nil];
        wizBtn.buttonAction = @selector(openSetupWizardTapped:);
        [list addObject:wizBtn];

        PSSpecifier *g1 = [PSSpecifier groupSpecifierWithName:CRLoc(@"Live Status", @"Anlik Durum")];
        [list addObject:g1];

        [list addObject:[PSSpecifier preferenceSpecifierNamed:CRLoc(@"Status", @"Durum") target:self set:NULL get:@selector(getLiveStatus:) detail:Nil cell:4 edit:Nil]];
        [list addObject:[PSSpecifier preferenceSpecifierNamed:CRLoc(@"Loaded At", @"Son Baslatma") target:self set:NULL get:@selector(getLoadedAt:) detail:Nil cell:4 edit:Nil]];
        [list addObject:[PSSpecifier preferenceSpecifierNamed:@"ntfy Topic" target:self set:NULL get:@selector(getTopicStatus:) detail:Nil cell:4 edit:Nil]];
        [list addObject:[PSSpecifier preferenceSpecifierNamed:CRLoc(@"Device Name", @"Cihaz Adi") target:self set:NULL get:@selector(getDeviceNameDisplay:) detail:Nil cell:4 edit:Nil]];

        PSSpecifier *gPower = [PSSpecifier groupSpecifierWithName:CRLoc(@"Deep Sleep & Power", @"Derin Uyku & Guc")];
        [gPower setProperty:CRLoc(@"Deep Sleep enables Airplane Mode + Low Power Mode, disables Wi-Fi/Bluetooth/CallRelay/Hotspot, and locks the screen without breaking your jailbreak.", @"Derin Uyku: Ucak Modu + Dusuk Guc Modu acar, Wi-Fi/Bluetooth/AramaBildir/Erisim Noktasini kapatir ve jailbreak'i bozmadan ekrani kilitler.") forKey:@"footerText"];
        [list addObject:gPower];

        PSSpecifier *sleepBtn = [PSSpecifier preferenceSpecifierNamed:CRLoc(@"Enter Deep Sleep", @"Derin Uyku Ac") target:self set:NULL get:NULL detail:Nil cell:13 edit:Nil];
        sleepBtn.buttonAction = @selector(deepSleepTapped:);
        [list addObject:sleepBtn];

        PSSpecifier *normalBtn = [PSSpecifier preferenceSpecifierNamed:CRLoc(@"Wake to Normal Mode", @"Normal Moda Don") target:self set:NULL get:NULL detail:Nil cell:13 edit:Nil];
        normalBtn.buttonAction = @selector(normalModeTapped:);
        [list addObject:normalBtn];

        PSSpecifier *lockBtn = [PSSpecifier preferenceSpecifierNamed:CRLoc(@"Lock Screen Only", @"Sadece Ekrani Kilitle") target:self set:NULL get:NULL detail:Nil cell:13 edit:Nil];
        lockBtn.buttonAction = @selector(lockScreenTapped:);
        [list addObject:lockBtn];

        PSSpecifier *gHotspot = [PSSpecifier groupSpecifierWithName:CRLoc(@"Personal Hotspot", @"Kisisel Erisim Noktasi")];
        [gHotspot setProperty:CRLoc(@"Re-arms wifid discovery every 45s only when Personal Hotspot is enabled in iOS Settings (never forces it on when disabled). Automatically pauses during Deep Sleep.", @"Yalnizca iOS Ayarlarindan Kisisel Erisim Noktasi aciksa 45 sn'de bir wifid sayacini sifirlar (kapaliyken zorla acmaz). Derin Uyku'da otomatik durur.") forKey:@"footerText"];
        [list addObject:gHotspot];

        [list addObject:[PSSpecifier preferenceSpecifierNamed:CRLoc(@"Keep Hotspot Alive", @"Erisim Noktasini Acik Tut") target:self set:@selector(setKeepHotspot:specifier:) get:@selector(getKeepHotspot:) detail:Nil cell:6 edit:Nil]];
        [list addObject:[PSSpecifier preferenceSpecifierNamed:CRLoc(@"Hotspot Status", @"Erisim Noktasi Durumu") target:self set:NULL get:@selector(getHotspotStatus:) detail:Nil cell:4 edit:Nil]];

        PSSpecifier *rearmBtn = [PSSpecifier preferenceSpecifierNamed:CRLoc(@"Re-arm Hotspot Now", @"Erisim Noktasini Simdi Tazele") target:self set:NULL get:NULL detail:Nil cell:13 edit:Nil];
        rearmBtn.buttonAction = @selector(rearmHotspotTapped:);
        [list addObject:rearmBtn];

        PSSpecifier *g2 = [PSSpecifier groupSpecifierWithName:CRLoc(@"Controls", @"Kontrol")];
        [list addObject:g2];

        [list addObject:[PSSpecifier preferenceSpecifierNamed:CRLoc(@"Enable CallRelay", @"AramaBildir Aktif") target:self set:@selector(setEnabled:specifier:) get:@selector(getEnabled:) detail:Nil cell:6 edit:Nil]];
        [list addObject:[PSSpecifier preferenceSpecifierNamed:CRLoc(@"Detailed Logging", @"Detayli Log Kaydi") target:self set:@selector(setDebugLog:specifier:) get:@selector(getDebugLog:) detail:Nil cell:6 edit:Nil]];

        PSSpecifier *topicBtn = [PSSpecifier preferenceSpecifierNamed:CRLoc(@"Topic & Token Settings", @"Topic & Token Ayarlari") target:self set:NULL get:NULL detail:Nil cell:13 edit:Nil];
        topicBtn.buttonAction = @selector(topicMenuTapped:);
        [list addObject:topicBtn];

        PSSpecifier *nameBtn = [PSSpecifier preferenceSpecifierNamed:CRLoc(@"Set Device Name", @"Cihaz Adi Ayarla") target:self set:NULL get:NULL detail:Nil cell:13 edit:Nil];
        nameBtn.buttonAction = @selector(editDeviceNameTapped:);
        [list addObject:nameBtn];

        PSSpecifier *testBtn = [PSSpecifier preferenceSpecifierNamed:CRLoc(@"Send Test Notification", @"Test Bildirimi Gonder") target:self set:NULL get:NULL detail:Nil cell:13 edit:Nil];
        testBtn.buttonAction = @selector(sendTestTapped:);
        [list addObject:testBtn];

        PSSpecifier *purgeBtn = [PSSpecifier preferenceSpecifierNamed:CRLoc(@"Purge RAM & NAND Data", @"RAM & NAND Verilerini Temizle") target:self set:NULL get:NULL detail:Nil cell:13 edit:Nil];
        purgeBtn.buttonAction = @selector(purgeTapped:);
        [list addObject:purgeBtn];

        PSSpecifier *g3 = [PSSpecifier groupSpecifierWithName:CRLoc(@"Last Notification", @"Son Bildirim")];
        NSDictionary *st = [self statusDict];
        NSDate *lastTime = st[@"lastTime"];
        BOOL debugOn = [[self getDebugLog:nil] boolValue];
        if ([lastTime isKindOfClass:[NSDate class]]) {
            NSInteger code = [st[@"lastHTTPStatus"] integerValue];
            NSString *err = st[@"lastError"];
            if (code >= 200 && code < 300) {
                [g3 setProperty:[NSString stringWithFormat:CRLoc(@"Last notification accepted by server (HTTP %ld).", @"Son bildirim sunucu tarafindan kabul edildi (HTTP %ld)."), (long)code] forKey:@"footerText"];
            } else if (err.length > 0) {
                [g3 setProperty:[NSString stringWithFormat:CRLoc(@"Last error detail: %@", @"Son hata detayi: %@"), err] forKey:@"footerText"];
            }
        } else if (!debugOn) {
            [g3 setProperty:CRLoc(@"Zero-NAND mode active: call metadata is wiped from RAM after delivery and never written to flash.", @"Sifir NAND modu aktif: Arama verileri iletim bitince RAM'den silinir ve diske yazilmaz.") forKey:@"footerText"];
        }
        [list addObject:g3];

        [list addObject:[PSSpecifier preferenceSpecifierNamed:CRLoc(@"Caller", @"Arayan") target:self set:NULL get:@selector(getLastCaller:) detail:Nil cell:4 edit:Nil]];
        [list addObject:[PSSpecifier preferenceSpecifierNamed:CRLoc(@"Result", @"Sonuc") target:self set:NULL get:@selector(getLastResult:) detail:Nil cell:4 edit:Nil]];

        PSSpecifier *refBtn = [PSSpecifier preferenceSpecifierNamed:CRLoc(@"Refresh Status", @"Durumu Yenile") target:self set:NULL get:NULL detail:Nil cell:13 edit:Nil];
        refBtn.buttonAction = @selector(refreshTapped:);
        [list addObject:refBtn];

        PSSpecifier *logBtn = [PSSpecifier preferenceSpecifierNamed:CRLoc(@"View Detailed Logs", @"Detayli Loglari Gor") target:self set:NULL get:NULL detail:Nil cell:13 edit:Nil];
        logBtn.buttonAction = @selector(viewLogsTapped:);
        [list addObject:logBtn];

        _specifiers = [list copy];
    }
    return _specifiers;
}

@end
