#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <unistd.h>
#import <sys/stat.h>
#import <stdarg.h>
#import <stdint.h>
#import <dlfcn.h>

static NSString *const kPrefsPath  = @"/var/mobile/Library/Preferences/com.callrelay.tweak.plist";
static NSString *const kStatusPath = @"/var/mobile/Library/Preferences/com.callrelay.tweak.status.plist";
static NSString *const kLogPath    = @"/var/mobile/Library/Preferences/com.callrelay.tweak.log";
static NSString *const kTopicPath  = @"/var/mobile/Library/Preferences/com.callrelay.topic.txt";
static NSString *const kVersion    = @"1.1.2";

static NSMutableSet *gSentCalls = nil;
static NSObject *gSentLock = nil;
static NSObject *gPrefsLock = nil;
static uint64_t gPurgeGen = 0;
static dispatch_queue_t gStatusQueue = nil;
static dispatch_queue_t gHotspotQueue = nil;
static dispatch_source_t gHotspotTimer = nil;
static int gLastHotspotMIS = -2;
static NSDate *gLoadedAt = nil;
static volatile BOOL gEnabled = YES;
static volatile BOOL gDebugLog = NO;
static volatile BOOL gKeepHotspot = NO;
static volatile BOOL gDeepSleep = NO;
static NSString *gDeviceName = nil;
static NSString *gBearerToken = nil;

static BOOL crIsTurkish(void) {
    NSString *lang = [NSLocale preferredLanguages].firstObject;
    return [lang isKindOfClass:[NSString class]] && [lang.lowercaseString hasPrefix:@"tr"];
}
#define CRLoc(en, tr) (crIsTurkish() ? (tr) : (en))

static void appendLog(NSString *fmt, ...) NS_FORMAT_FUNCTION(1, 2);

static void appendLog(NSString *fmt, ...) {
    BOOL wantDisk = gDebugLog;
    if (!wantDisk && !([fmt hasPrefix:@"ERR"] || [fmt hasPrefix:@"INIT"])) {
        return;
    }
    va_list args;
    va_start(args, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:args];
    va_end(args);

    NSLog(@"[CallRelay] %@", msg);
    if (!wantDisk || !gStatusQueue) return;

    NSDate *now = [NSDate date];
    dispatch_async(gStatusQueue, ^{
        @autoreleasepool {
            static NSDateFormatter *fmtDate = nil;
            if (!fmtDate) {
                fmtDate = [[NSDateFormatter alloc] init];
                fmtDate.dateFormat = @"dd.MM HH:mm:ss";
            }
            NSString *line = [NSString stringWithFormat:@"[%@] %@", [fmtDate stringFromDate:now], msg];
            NSString *existing = [NSString stringWithContentsOfFile:kLogPath encoding:NSUTF8StringEncoding error:nil];
            NSMutableArray *lines = [NSMutableArray array];
            if (existing.length > 0) {
                for (NSString *l in [existing componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
                    if (l.length > 0) [lines addObject:l];
                }
            }
            [lines addObject:line];
            if (lines.count > 60) {
                [lines removeObjectsInRange:NSMakeRange(0, lines.count - 60)];
            }
            NSString *out = [[lines componentsJoinedByString:@"\n"] stringByAppendingString:@"\n"];
            [out writeToFile:kLogPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
            chmod(kLogPath.UTF8String, 0600);
        }
    });
}

static NSString *safeString(id obj) {
    if (obj && [obj isKindOfClass:[NSString class]]) {
        NSString *s = [(NSString *)obj stringByReplacingOccurrencesOfString:@"\r" withString:@" "];
        s = [s stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
        s = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (s.length > 0) return s;
    }
    return nil;
}

static NSString *encodeHTTPHeaderValue(NSString *val) {
    if (!val.length) return @"";
    BOOL asciiOnly = YES;
    for (NSUInteger i = 0; i < val.length; i++) {
        unichar c = [val characterAtIndex:i];
        if (c < 0x20 || c > 0x7E) {
            asciiOnly = NO;
            break;
        }
    }
    if (asciiOnly) return val;
    NSData *utf8 = [val dataUsingEncoding:NSUTF8StringEncoding];
    NSString *b64 = [utf8 base64EncodedStringWithOptions:0];
    return [NSString stringWithFormat:@"=?UTF-8?B?%@?=", b64];
}

static NSString *copyDeviceName(void) {
    NSString *copy = nil;
    if (gPrefsLock) {
        @synchronized(gPrefsLock) {
            copy = [gDeviceName copy];
        }
    }
    return copy;
}

static NSString *copyBearerToken(void) {
    NSString *copy = nil;
    if (gPrefsLock) {
        @synchronized(gPrefsLock) {
            copy = [gBearerToken copy];
        }
    }
    return copy;
}

static NSString *resolveDeviceName(void) {
    NSString *custom = copyDeviceName();
    if (custom.length > 0) return custom;

    Class devCls = NSClassFromString(@"UIDevice");
    SEL sCur = NSSelectorFromString(@"currentDevice");
    SEL sName = NSSelectorFromString(@"name");
    if (devCls && [devCls respondsToSelector:sCur]) {
        id dev = ((id (*)(id, SEL))objc_msgSend)(devCls, sCur);
        if (dev && [dev respondsToSelector:sName]) {
            NSString *n = safeString(((id (*)(id, SEL))objc_msgSend)(dev, sName));
            if (n.length > 0) return n;
        }
    }
    return CRLoc(@"iOS Device", @"iOS Aygiti");
}

static void purgeRuntimeAndDiskData(void) {
    if (gSentLock) {
        @synchronized(gSentLock) {
            gPurgeGen++;
            [gSentCalls removeAllObjects];
            gSentCalls = nil;
        }
    }
    if (gHotspotQueue) {
        dispatch_async(gHotspotQueue, ^{
            gLastHotspotMIS = -2;
        });
    }
    if (!gStatusQueue) return;
    dispatch_async(gStatusQueue, ^{
        @autoreleasepool {
            unlink(kLogPath.UTF8String);
            NSMutableDictionary *d = [NSMutableDictionary dictionary];
            d[@"version"] = kVersion;
            d[@"pid"] = @(getpid());
            if (gLoadedAt) d[@"loadedAt"] = gLoadedAt;
            [d writeToFile:kStatusPath atomically:YES];
            chmod(kStatusPath.UTF8String, 0600);
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                                 CFSTR("com.callrelay.tweak.statusupdated"),
                                                 NULL, NULL, true);
        }
    });
}

static void scheduleSentCallsPurge(uint64_t gen) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(30.0 * NSEC_PER_SEC)),
                   dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        if (!gSentLock) return;
        @synchronized(gSentLock) {
            if (gPurgeGen == gen) {
                [gSentCalls removeAllObjects];
                gSentCalls = nil;
            }
        }
    });
}

static void assertHotspotKeepAlive(BOOL updateUI);
static void disableHotspotDiscovery(void);
static void syncHotspotTimer(double initialDelay);

static void reloadPrefs(void) {
    BOOL prevDebug = gDebugLog;
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:kPrefsPath];
    id en = prefs[@"enabled"];
    id dbg = prefs[@"debugLog"];
    id kh = prefs[@"keepHotspot"];
    id ds = prefs[@"deepSleep"];
    gEnabled = en ? [en boolValue] : YES;
    gDebugLog = dbg ? [dbg boolValue] : NO;
    gKeepHotspot = kh ? [kh boolValue] : NO;
    gDeepSleep = ds ? [ds boolValue] : NO;
    NSString *newDevName = safeString(prefs[@"deviceName"]);
    NSString *newToken = safeString(prefs[@"ntfyToken"]);
    if (gPrefsLock) {
        @synchronized(gPrefsLock) {
            gDeviceName = newDevName;
            gBearerToken = newToken;
        }
    } else {
        gDeviceName = newDevName;
        gBearerToken = newToken;
    }
    if (prevDebug && !gDebugLog) {
        purgeRuntimeAndDiskData();
    }
    syncHotspotTimer(0.0);
}

static void onPrefsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    reloadPrefs();
    appendLog(@"PREFS enabled=%d debugLog=%d keepHotspot=%d", gEnabled ? 1 : 0, gDebugLog ? 1 : 0, gKeepHotspot ? 1 : 0);
}

static void onPurgeRequested(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    purgeRuntimeAndDiskData();
}

static void updateStatus(NSDictionary *updates) {
    if (!gStatusQueue) return;
    dispatch_async(gStatusQueue, ^{
        @autoreleasepool {
            NSMutableDictionary *d = [NSMutableDictionary dictionaryWithContentsOfFile:kStatusPath] ?: [NSMutableDictionary dictionary];
            [d addEntriesFromDictionary:updates];
            [d writeToFile:kStatusPath atomically:YES];
            chmod(kStatusPath.UTF8String, 0600);
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                                 CFSTR("com.callrelay.tweak.statusupdated"),
                                                 NULL, NULL, true);
        }
    });
}

static NSURL *getValidTopicURL(NSString **outErr) {
    NSError *err = nil;
    NSString *raw = [NSString stringWithContentsOfFile:kTopicPath encoding:NSUTF8StringEncoding error:&err];
    if (!raw.length) {
        NSString *msg = err.localizedDescription ?: CRLoc(@"Topic file not found", @"Topic dosyasi bulunamadi");
        if (outErr) *outErr = msg;
        appendLog(@"ERR topic: %@ (fail-closed)", msg);
        return nil;
    }
    raw = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSURL *url = [NSURL URLWithString:raw];
    if (!url || ![url.scheme.lowercaseString isEqualToString:@"https"] || url.host.length == 0) {
        if (outErr) *outErr = CRLoc(@"Invalid HTTPS topic URL", @"Gecersiz HTTPS topic URL");
        appendLog(@"ERR topic: Invalid HTTPS topic URL (fail-closed)");
        return nil;
    }
    return url;
}

static NSString *buildCallerBody(id call, NSString **outName, NSString **outNum) {
    NSString *name = nil;
    NSString *num = nil;
    SEL sDisp = NSSelectorFromString(@"displayName");
    SEL sHandle = NSSelectorFromString(@"handle");
    SEL sVal = NSSelectorFromString(@"value");
    SEL sDest = NSSelectorFromString(@"destinationID");

    if ([call respondsToSelector:sDisp]) name = safeString(((id (*)(id, SEL))objc_msgSend)(call, sDisp));
    if ([call respondsToSelector:sHandle]) {
        id h = ((id (*)(id, SEL))objc_msgSend)(call, sHandle);
        if (h && [h respondsToSelector:sVal]) num = safeString(((id (*)(id, SEL))objc_msgSend)(h, sVal));
    }
    if (!num && [call respondsToSelector:sDest]) num = safeString(((id (*)(id, SEL))objc_msgSend)(call, sDest));

    if (outName) *outName = name;
    if (outNum) *outNum = num;

    if (name && num && ![name isEqualToString:num]) {
        return [NSString stringWithFormat:@"%@\n%@", name, num];
    } else if (name) {
        return name;
    } else if (num) {
        return num;
    }
    return CRLoc(@"Incoming call!", @"Gelen arama var!");
}

static void sendNotification(NSString *title, NSString *body, NSDate *callTime, NSInteger attempt, BOOL isTest) {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            if (!isTest && !gEnabled) {
                appendLog(@"SKIP sendNotification disabled");
                return;
            }

            BOOL persistStatus = (isTest || gDebugLog);
            NSString *callerLabel = isTest ? @"Test" : [body stringByReplacingOccurrencesOfString:@"\n" withString:@" — "];

            NSTimeInterval age = [[NSDate date] timeIntervalSinceDate:callTime];
            if (age > 18.0) {
                appendLog(@"CANCEL timeout %.1fs", age);
                if (persistStatus) {
                    updateStatus(@{
                        @"lastCaller": callerLabel,
                        @"lastTime": [NSDate date],
                        @"lastHTTPStatus": @(0),
                        @"lastError": CRLoc(@"Timed out (>18s, cancelled)", @"Zaman asimi (>18s, iptal edildi)")
                    });
                }
                return;
            }

            NSString *topicErr = nil;
            NSURL *url = getValidTopicURL(&topicErr);
            if (!url) {
                if (persistStatus) {
                    updateStatus(@{
                        @"lastCaller": callerLabel,
                        @"lastTime": [NSDate date],
                        @"lastHTTPStatus": @(0),
                        @"lastError": topicErr ?: CRLoc(@"Topic error", @"Topic hatasi")
                    });
                }
                return;
            }

            NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
            cfg.URLCache = nil;
            cfg.HTTPCookieStorage = nil;
            cfg.HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyNever;
            cfg.URLCredentialStorage = nil;
            cfg.requestCachePolicy = NSURLRequestReloadIgnoringLocalAndRemoteCacheData;
            cfg.HTTPMaximumConnectionsPerHost = 1;
            cfg.waitsForConnectivity = YES;
            cfg.timeoutIntervalForResource = 8.0;

            NSURLSession *session = [NSURLSession sessionWithConfiguration:cfg];

            NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
            req.HTTPMethod = @"POST";
            req.timeoutInterval = 8.0;
            req.networkServiceType = NSURLNetworkServiceTypeResponsiveData;
            [req setValue:encodeHTTPHeaderValue(title) forHTTPHeaderField:@"Title"];
            [req setValue:@"urgent" forHTTPHeaderField:@"Priority"];
            [req setValue:@"text/plain; charset=utf-8" forHTTPHeaderField:@"Content-Type"];
            NSString *tok = copyBearerToken();
            if (tok.length > 0) {
                [req setValue:[NSString stringWithFormat:@"Bearer %@", tok] forHTTPHeaderField:@"Authorization"];
            }
            req.HTTPBody = [body dataUsingEncoding:NSUTF8StringEncoding];

            NSDate *reqStart = [NSDate date];
            appendLog(@"SEND attempt=%ld host=%@ age=%.1fs test=%d",
                      (long)attempt, url.host ?: @"-", age, isTest ? 1 : 0);

            NSURLSessionDataTask *task = [session dataTaskWithRequest:req
                                                    completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
                @autoreleasepool {
                    [session finishTasksAndInvalidate];

                    NSInteger code = [r isKindOfClass:[NSHTTPURLResponse class]] ? ((NSHTTPURLResponse *)r).statusCode : 0;
                    double ms = [[NSDate date] timeIntervalSinceDate:reqStart] * 1000.0;

                    if (!e && code >= 200 && code < 300) {
                        appendLog(@"OK HTTP %ld (%.0fms)", (long)code, ms);
                        if (persistStatus) {
                            updateStatus(@{
                                @"lastCaller": callerLabel,
                                @"lastTime": [NSDate date],
                                @"lastHTTPStatus": @(code),
                                @"lastLatencyMs": @((NSInteger)llround(ms)),
                                @"lastError": @""
                            });
                        }
                    } else {
                        appendLog(@"FAIL attempt=%ld HTTP %ld domain=%@ code=%ld err=%@",
                                  (long)attempt, (long)code, e.domain ?: @"-", (long)e.code, e.localizedDescription ?: @"-");
                        BOOL transient = (e != nil || code == 429 || code >= 500);
                        if (transient && attempt < 2) {
                            appendLog(@"RETRY in 1.5s attempt=%ld", (long)(attempt + 1));
                            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                                           dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                                sendNotification(title, body, callTime, attempt + 1, isTest);
                            });
                        } else if (persistStatus) {
                            NSString *errText = e ? [NSString stringWithFormat:@"%@ (%ld)", e.localizedDescription, (long)e.code]
                                                  : [NSString stringWithFormat:@"HTTP %ld", (long)code];
                            updateStatus(@{
                                @"lastCaller": callerLabel,
                                @"lastTime": [NSDate date],
                                @"lastHTTPStatus": @(code),
                                @"lastError": errText
                            });
                        }
                    }
                }
            }];
            [task resume];
        }
    });
}

static void handleCall(id call) {
    @autoreleasepool {
        @try {
            if (!call || !gEnabled) return;
            SEL sInc = NSSelectorFromString(@"isIncoming");
            SEL sStat = NSSelectorFromString(@"status");
            if (![call respondsToSelector:sInc] || ![call respondsToSelector:sStat]) return;
            BOOL incoming = ((BOOL (*)(id, SEL))objc_msgSend)(call, sInc);
            int status = ((int (*)(id, SEL))objc_msgSend)(call, sStat);
            if (!incoming || status != 4) return;

            NSString *key = nil;
            SEL sUuid = NSSelectorFromString(@"callUUID");
            SEL sProxy = NSSelectorFromString(@"uniqueProxyIdentifier");
            if ([call respondsToSelector:sUuid]) key = safeString(((id (*)(id, SEL))objc_msgSend)(call, sUuid));
            if (!key && [call respondsToSelector:sProxy]) key = safeString(((id (*)(id, SEL))objc_msgSend)(call, sProxy));
            if (!key) key = [NSString stringWithFormat:@"%p-%ld", call, (long)([[NSDate date] timeIntervalSince1970] / 15)];

            uint64_t gen = 0;
            @synchronized(gSentLock) {
                if (!gSentCalls) gSentCalls = [NSMutableSet setWithCapacity:4];
                if ([gSentCalls containsObject:key]) {
                    appendLog(@"DEDUP skipped");
                    return;
                }
                if (gSentCalls.count >= 50) [gSentCalls removeAllObjects];
                [gSentCalls addObject:key];
                gen = ++gPurgeGen;
            }
            scheduleSentCallsPurge(gen);

            appendLog(@"CALL incoming=1 status=4");

            NSDate *callTime = [NSDate date];
            NSString *devName = resolveDeviceName();
            NSString *title = [NSString stringWithFormat:CRLoc(@"%@ is ringing!", @"%@ Caliyor!"), devName];
            NSString *name = nil;
            NSString *num = nil;
            NSString *body = buildCallerBody(call, &name, &num);

            if (!name || (num && [name isEqualToString:num])) {
                appendLog(@"WAIT resolving displayName (0.20s)");
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.20 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    @autoreleasepool {
                        @try {
                            NSString *rName = nil, *rNum = nil;
                            NSString *resolvedBody = buildCallerBody(call, &rName, &rNum);
                            NSString *finalBody = (rName || rNum) ? resolvedBody : body;
                            appendLog(@"WAIT done (name=%d num=%d)", rName ? 1 : 0, rNum ? 1 : 0);
                            sendNotification(title, finalBody, callTime, 0, NO);
                        } @catch (NSException *ex) {
                            appendLog(@"ERR WAIT exception: %@", ex.name ?: @"NSException");
                            sendNotification(title, body, callTime, 0, NO);
                        }
                    }
                });
            } else {
                sendNotification(title, body, callTime, 0, NO);
            }
        } @catch (NSException *ex) {
            appendLog(@"ERR handleCall exception: %@", ex.name ?: @"NSException");
        }
    }
}

static void onTestNotification(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    appendLog(@"TEST triggered from Settings");
    NSString *devName = resolveDeviceName();
    NSString *title = [NSString stringWithFormat:@"%@ Test", devName];
    NSString *body = CRLoc(@"Test notification from CallRelay Settings!", @"AramaBildir Ayarlar ekranindan test bildirimi!");
    sendNotification(title, body, [NSDate date], 0, YES);
}

static void lockDeviceScreen(void) {
    @try {
        Class uiAppCls = NSClassFromString(@"UIApplication");
        SEL sShared = NSSelectorFromString(@"sharedApplication");
        SEL sLock = NSSelectorFromString(@"_simulateLockButtonPress");
        if (uiAppCls && [uiAppCls respondsToSelector:sShared]) {
            id app = ((id (*)(id, SEL))objc_msgSend)(uiAppCls, sShared);
            if (app && [app respondsToSelector:sLock]) {
                ((void (*)(id, SEL))objc_msgSend)(app, sLock);
                return;
            }
        }
        void *sbs = dlopen("/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices", RTLD_LAZY);
        if (sbs) {
            void (*lockFn)(void) = (void (*)(void))dlsym(sbs, "SBSLockDevice");
            if (lockFn) {
                lockFn();
            }
        }
    } @catch (NSException *ex) {
        appendLog(@"ERR lockDeviceScreen: %@", ex.name ?: @"NSException");
    }
}

typedef void *(*CRWiFiCreateFn)(CFAllocatorRef, int);
typedef int   (*CRWiFiGetIntFn)(void *);
typedef void  (*CRWiFiSetIntFn)(void *, int);

static CRWiFiCreateFn  sWiFiCreate  = NULL;
static CRWiFiGetIntFn  sWiFiGetMIS  = NULL;
static CRWiFiGetIntFn  sWiFiGetDisc = NULL;
static CRWiFiSetIntFn  sWiFiSetDisc = NULL;

static BOOL initMobileWiFi(void) {
    static BOOL sReady = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *h = dlopen("/System/Library/PrivateFrameworks/MobileWiFi.framework/MobileWiFi", RTLD_LAZY);
        if (h) {
            sWiFiCreate  = (CRWiFiCreateFn)dlsym(h, "WiFiManagerClientCreate");
            sWiFiGetMIS  = (CRWiFiGetIntFn)dlsym(h, "WiFiManagerClientGetMISState");
            sWiFiGetDisc = (CRWiFiGetIntFn)dlsym(h, "WiFiManagerClientGetMISDiscoveryState");
            sWiFiSetDisc = (CRWiFiSetIntFn)dlsym(h, "WiFiManagerClientSetMISDiscoveryState");
            sReady = (sWiFiCreate && sWiFiGetMIS && sWiFiSetDisc);
        }
    });
    return sReady;
}

static void assertHotspotKeepAlive(BOOL updateUI) {
    if (!initMobileWiFi()) {
        appendLog(@"ERR HOTSPOT MobileWiFi unavailable");
        if (updateUI || gLastHotspotMIS != -1) {
            gLastHotspotMIS = -1;
            updateStatus(@{ @"hotspotMIS": @(-1), @"hotspotDisc": @(-1) });
        }
        return;
    }

    void *mgr = sWiFiCreate(NULL, 0);
    if (!mgr) {
        appendLog(@"ERR HOTSPOT WiFiManagerClientCreate failed");
        if (updateUI || gLastHotspotMIS != -1) {
            gLastHotspotMIS = -1;
            updateStatus(@{ @"hotspotMIS": @(-1), @"hotspotDisc": @(-1) });
        }
        return;
    }

    int mis = sWiFiGetMIS(mgr);
    int disc = sWiFiGetDisc ? sWiFiGetDisc(mgr) : -1;
    int newDisc = disc;

    // Proven misctl rule: only re-arm discovery when Personal Hotspot is already ON (mis != 0).
    if (mis != 0) {
        sWiFiSetDisc(mgr, 1);
        newDisc = sWiFiGetDisc ? sWiFiGetDisc(mgr) : 1;
        appendLog(@"HOTSPOT mis=%d disc=%d -> re-armed (%d)", mis, disc, newDisc);
    } else {
        appendLog(@"HOTSPOT mis=0 disc=%d -> left off", disc);
    }
    CFRelease(mgr);

    if (updateUI || mis != gLastHotspotMIS) {
        gLastHotspotMIS = mis;
        updateStatus(@{
            @"hotspotMIS": @(mis),
            @"hotspotDisc": @(newDisc)
        });
    }
}

static void disableHotspotDiscovery(void) {
    if (!initMobileWiFi()) return;
    void *mgr = sWiFiCreate(NULL, 0);
    if (!mgr) return;
    sWiFiSetDisc(mgr, 0);
    CFRelease(mgr);
    gLastHotspotMIS = -2;
    appendLog(@"HOTSPOT discovery -> off (deepSleep)");
    updateStatus(@{
        @"hotspotMIS": @(0),
        @"hotspotDisc": @(0)
    });
}

static void syncHotspotTimer(double initialDelay) {
    if (!gHotspotQueue) return;
    BOOL shouldRun = (gKeepHotspot && !gDeepSleep);
    dispatch_async(gHotspotQueue, ^{
        if (shouldRun) {
            if (!gHotspotTimer) {
                gHotspotTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, gHotspotQueue);
                dispatch_source_set_timer(gHotspotTimer,
                                          dispatch_walltime(NULL, (int64_t)(45.0 * NSEC_PER_SEC)),
                                          (uint64_t)(45.0 * NSEC_PER_SEC),
                                          (uint64_t)(3.0 * NSEC_PER_SEC));
                dispatch_source_set_event_handler(gHotspotTimer, ^{
                    @autoreleasepool {
                        if (gKeepHotspot && !gDeepSleep) {
                            assertHotspotKeepAlive(NO);
                        }
                    }
                });
                dispatch_resume(gHotspotTimer);
                appendLog(@"HOTSPOT timer started (45s walltime)");
                if (initialDelay > 0.0) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(initialDelay * NSEC_PER_SEC)), gHotspotQueue, ^{
                        @autoreleasepool {
                            if (gKeepHotspot && !gDeepSleep) {
                                assertHotspotKeepAlive(YES);
                            }
                        }
                    });
                } else {
                    assertHotspotKeepAlive(YES);
                }
            }
        } else if (gHotspotTimer) {
            dispatch_source_cancel(gHotspotTimer);
            gHotspotTimer = nil;
            gLastHotspotMIS = -2;
            appendLog(@"HOTSPOT timer stopped");
        }
    });
}

static void onHotspotCheck(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    if (gDeepSleep || !gHotspotQueue) return;
    dispatch_async(gHotspotQueue, ^{
        @autoreleasepool {
            if (!gDeepSleep) {
                assertHotspotKeepAlive(YES);
            }
        }
    });
}

static void onLockStateChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    if (!gKeepHotspot || gDeepSleep || !gHotspotQueue) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), gHotspotQueue, ^{
        @autoreleasepool {
            if (gKeepHotspot && !gDeepSleep) {
                assertHotspotKeepAlive(NO);
            }
        }
    });
}

static void setDeepSleepMode(BOOL deepSleep) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @autoreleasepool {
            @try {
                gEnabled = !deepSleep;
                gDeepSleep = deepSleep;
                NSMutableDictionary *prefs = [NSMutableDictionary dictionaryWithContentsOfFile:kPrefsPath] ?: [NSMutableDictionary dictionary];
                prefs[@"enabled"] = @(!deepSleep);
                prefs[@"deepSleep"] = @(deepSleep);
                [prefs writeToFile:kPrefsPath atomically:YES];
                chmod(kPrefsPath.UTF8String, 0600);

                if (deepSleep) {
                    syncHotspotTimer(0.0);
                    if (gHotspotQueue) {
                        dispatch_async(gHotspotQueue, ^{
                            @autoreleasepool {
                                disableHotspotDiscovery();
                            }
                        });
                    }
                }

                dlopen("/System/Library/PrivateFrameworks/AppSupport.framework/AppSupport", RTLD_LAZY);
                Class radiosCls = NSClassFromString(@"RadiosPreferences");
                if (radiosCls) {
                    id radios = [[radiosCls alloc] init];
                    SEL sSetAP = NSSelectorFromString(@"setAirplaneMode:");
                    SEL sSync = NSSelectorFromString(@"synchronize");
                    if (radios && [radios respondsToSelector:sSetAP]) {
                        ((void (*)(id, SEL, BOOL))objc_msgSend)(radios, sSetAP, deepSleep);
                    }
                    if (radios && [radios respondsToSelector:sSync]) {
                        ((void (*)(id, SEL))objc_msgSend)(radios, sSync);
                    }
                }

                Class wifiCls = NSClassFromString(@"SBWiFiManager");
                SEL sShared = NSSelectorFromString(@"sharedInstance");
                SEL sSetWiFi = NSSelectorFromString(@"setWiFiEnabled:");
                if (wifiCls && [wifiCls respondsToSelector:sShared]) {
                    id wm = ((id (*)(id, SEL))objc_msgSend)(wifiCls, sShared);
                    if (wm && [wm respondsToSelector:sSetWiFi]) {
                        ((void (*)(id, SEL, BOOL))objc_msgSend)(wm, sSetWiFi, !deepSleep);
                    }
                }

                if (deepSleep) {
                    dlopen("/System/Library/PrivateFrameworks/BluetoothManager.framework/BluetoothManager", RTLD_LAZY);
                    Class btCls = NSClassFromString(@"BluetoothManager");
                    if (btCls && [btCls respondsToSelector:sShared]) {
                        id bt = ((id (*)(id, SEL))objc_msgSend)(btCls, sShared);
                        SEL sSetEn = NSSelectorFromString(@"setEnabled:");
                        SEL sSetPw = NSSelectorFromString(@"setPowered:");
                        if (bt && [bt respondsToSelector:sSetEn]) {
                            ((void (*)(id, SEL, BOOL))objc_msgSend)(bt, sSetEn, NO);
                        }
                        if (bt && [bt respondsToSelector:sSetPw]) {
                            ((void (*)(id, SEL, BOOL))objc_msgSend)(bt, sSetPw, NO);
                        }
                    }
                }

                dlopen("/System/Library/PrivateFrameworks/CoreDuet.framework/CoreDuet", RTLD_LAZY);
                Class bsCls = NSClassFromString(@"_CDBatterySaver");
                id bs = nil;
                SEL sBatt = NSSelectorFromString(@"batterySaver");
                if (bsCls && [bsCls respondsToSelector:sBatt]) {
                    bs = ((id (*)(id, SEL))objc_msgSend)(bsCls, sBatt);
                } else if (bsCls && [bsCls respondsToSelector:sShared]) {
                    bs = ((id (*)(id, SEL))objc_msgSend)(bsCls, sShared);
                }
                SEL sSetPM = NSSelectorFromString(@"setPowerMode:error:");
                if (bs && [bs respondsToSelector:sSetPM]) {
                    ((BOOL (*)(id, SEL, NSInteger, void *))objc_msgSend)(bs, sSetPM, deepSleep ? 1 : 0, NULL);
                }

                if (deepSleep) {
                    if (gSentLock) {
                        @synchronized(gSentLock) {
                            gPurgeGen++;
                            [gSentCalls removeAllObjects];
                            gSentCalls = nil;
                        }
                    }
                    if (!gDebugLog) {
                        unlink(kLogPath.UTF8String);
                    }
                } else {
                    syncHotspotTimer(3.0);
                }

                appendLog(@"MODE deepSleep=%d enabled=%d", deepSleep ? 1 : 0, gEnabled ? 1 : 0);

                CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                                     CFSTR("com.callrelay.tweak.statusupdated"),
                                                     NULL, NULL, true);

                if (deepSleep) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)),
                                   dispatch_get_main_queue(), ^{
                        lockDeviceScreen();
                    });
                }
            } @catch (NSException *ex) {
                appendLog(@"ERR setDeepSleepMode: %@", ex.name ?: @"NSException");
            }
        }
    });
}

static void onDeepSleep(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    setDeepSleepMode(YES);
}

static void onNormalMode(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    setDeepSleepMode(NO);
}

static void onLockScreen(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        lockDeviceScreen();
    });
}

__attribute__((constructor))
static void callRelayInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @autoreleasepool {
            gSentLock = [NSObject new];
            gPrefsLock = [NSObject new];
            gStatusQueue = dispatch_queue_create("com.callrelay.tweak.status", DISPATCH_QUEUE_SERIAL);
            gHotspotQueue = dispatch_queue_create("com.callrelay.tweak.hotspot", DISPATCH_QUEUE_SERIAL);
            gLoadedAt = [NSDate date];
            reloadPrefs();

            appendLog(@"INIT v%@ loaded (pid=%d, enabled=%d, debugLog=%d, keepHotspot=%d)",
                      kVersion, getpid(), gEnabled ? 1 : 0, gDebugLog ? 1 : 0, gKeepHotspot ? 1 : 0);

            updateStatus(@{
                @"version": kVersion,
                @"pid": @(getpid()),
                @"loadedAt": gLoadedAt
            });

            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            NULL,
                                            onPrefsChanged,
                                            CFSTR("com.callrelay.tweak.prefschanged"),
                                            NULL,
                                            CFNotificationSuspensionBehaviorDeliverImmediately);

            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            NULL,
                                            onPurgeRequested,
                                            CFSTR("com.callrelay.tweak.purge"),
                                            NULL,
                                            CFNotificationSuspensionBehaviorDeliverImmediately);

            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            NULL,
                                            onTestNotification,
                                            CFSTR("com.callrelay.tweak.test"),
                                            NULL,
                                            CFNotificationSuspensionBehaviorDeliverImmediately);

            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            NULL,
                                            onDeepSleep,
                                            CFSTR("com.callrelay.tweak.deepsleep"),
                                            NULL,
                                            CFNotificationSuspensionBehaviorDeliverImmediately);

            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            NULL,
                                            onNormalMode,
                                            CFSTR("com.callrelay.tweak.normalmode"),
                                            NULL,
                                            CFNotificationSuspensionBehaviorDeliverImmediately);

            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            NULL,
                                            onLockScreen,
                                            CFSTR("com.callrelay.tweak.lockscreen"),
                                            NULL,
                                            CFNotificationSuspensionBehaviorDeliverImmediately);

            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            NULL,
                                            onHotspotCheck,
                                            CFSTR("com.callrelay.tweak.hotspotcheck"),
                                            NULL,
                                            CFNotificationSuspensionBehaviorDeliverImmediately);

            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            NULL,
                                            onLockStateChanged,
                                            CFSTR("com.apple.springboard.lockstate"),
                                            NULL,
                                            CFNotificationSuspensionBehaviorDeliverImmediately);

            void (^onStatus)(NSNotification *) = ^(NSNotification *note) {
                handleCall(note.object);
            };
            NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
            [nc addObserverForName:@"TUCallCenterCallStatusChangedNotification"
                            object:nil
                             queue:[NSOperationQueue mainQueue]
                        usingBlock:onStatus];
            [nc addObserverForName:@"TUCallCenterVideoCallStatusChangedNotification"
                            object:nil
                             queue:[NSOperationQueue mainQueue]
                        usingBlock:onStatus];

            @try {
                Class cls = NSClassFromString(@"TUCallCenter");
                SEL sShared = NSSelectorFromString(@"sharedInstance");
                SEL sCalls = NSSelectorFromString(@"incomingCalls");
                if (cls && [cls respondsToSelector:sShared]) {
                    id center = ((id (*)(id, SEL))objc_msgSend)(cls, sShared);
                    if (center && [center respondsToSelector:sCalls]) {
                        NSArray *calls = ((id (*)(id, SEL))objc_msgSend)(center, sCalls);
                        if ([calls isKindOfClass:[NSArray class]]) {
                            appendLog(@"INIT TUCallCenter incomingCalls count=%lu", (unsigned long)calls.count);
                            for (id c in calls) handleCall(c);
                        }
                    }
                }
            } @catch (NSException *ex) {
                appendLog(@"ERR init check exception: %@", ex.name ?: @"NSException");
            }
        }
    });
}
