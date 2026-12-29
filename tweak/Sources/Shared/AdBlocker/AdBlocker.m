#import "AdBlocker.h"
#import <objc/runtime.h>
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import "Core/SGLog.h"

BOOL g_bAdBlockerEnabled = NO;

static NSUInteger g_adBlockerStopped = 0;
static Method g_adBlockerMethods[512];
static IMP g_adBlockerOriginals[512];
static int g_adBlockerHooks = 0;
static BOOL g_adBlockerInitialized = NO;
static BOOL g_adBlockerNetworkInstalled = NO;

#pragma mark - hook bookkeeping

static BOOL sgAlreadyHooked(Method method) {
    for (int i = 0; i < g_adBlockerHooks; i++) {
        if (g_adBlockerMethods[i] == method) return YES;
    }
    return NO;
}

static void sgRemember(Method method, IMP original) {
    if (!method || !original || sgAlreadyHooked(method)) return;
    if (g_adBlockerHooks < (int)(sizeof(g_adBlockerMethods) / sizeof(g_adBlockerMethods[0]))) {
        g_adBlockerMethods[g_adBlockerHooks] = method;
        g_adBlockerOriginals[g_adBlockerHooks] = original;
        g_adBlockerHooks++;
    }
}

static BOOL sgRecordHook(Method method, IMP replacement) {
    if (!method || sgAlreadyHooked(method)) return NO;
    IMP original = method_setImplementation(method, replacement);
    sgRemember(method, original);
    return YES;
}

// The Method defined directly on cls for sel, or NULL if cls only inherits it.
static Method sgOwnMethod(Class cls, SEL sel) {
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    if (!methods) return NULL;
    Method found = NULL;
    for (unsigned int i = 0; i < count; i++) {
        if (method_getName(methods[i]) == sel) { found = methods[i]; break; }
    }
    free(methods);
    return found;
}

// Replace or add sel on cls, keeping the implementation cls resolved before the change.
static BOOL sgReplaceOnClass(Class cls, SEL sel, IMP replacement) {
    if (!cls) return NO;
    Method existing = class_getInstanceMethod(cls, sel);
    if (!existing) return NO;
    Method own = sgOwnMethod(cls, sel);
    if (own && sgAlreadyHooked(own)) return YES;
    IMP original = class_getMethodImplementation(cls, sel);
    class_replaceMethod(cls, sel, replacement, method_getTypeEncoding(existing));
    Method installed = sgOwnMethod(cls, sel);
    if (installed) sgRemember(installed, original);
    return YES;
}

#pragma mark - ad URL classification

static BOOL sgHas(NSString *text, NSString *needle) {
    return text && needle && [text containsString:needle];
}

static BOOL sgIsEsperantoAd(NSString *path) {
    NSRange marker = [path rangeOfString:@"/esperanto/"];
    if (marker.location == NSNotFound) return NO;
    static NSRegularExpression *tokens;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        tokens = [NSRegularExpression regularExpressionWithPattern:@"(?:^|[/._-])(?:ads?|slots?)(?=$|[/._-])"
                                                             options:0 error:NULL];
    });
    NSString *route = [path substringFromIndex:NSMaxRange(marker)];
    return [tokens firstMatchInString:route options:0 range:NSMakeRange(0, route.length)] != nil;
}

static BOOL sgIsAdURL(NSURL *url) {
    if (!url) return NO;
    NSString *path = url.path.lowercaseString ?: @"";
    static NSArray<NSString *> *paths;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        paths = @[
            @"/ads/", @"/ad-logic/", @"/dac/view/v1/", @"/ad-slot/", @"/ad-inventory/", @"/ad-on-app-open/",
            @"/sponsored/", @"/promoted/", @"/upsell/", @"/premium-upsell", @"/upsell-banner", @"/upsell-card/",
            @"/referrals/upsell", @"/campaign/", @"/billboard/", @"/banner/", @"/interstitial/", @"/overlay/",
            @"/popup/", @"/pop-up/", @"/search-ad/", @"/home-ad/", @"/marquee/", @"/leavebehind", @"/leave-behind/",
            @"/display-ad/", @"/fullbleed/", @"/leaderboard/", @"/ad-card/", @"/sponsored-content/",
            @"/sponsored-ad/", @"/native-ad/", @"/sponsored-shelf/", @"/sponsored-row/", @"/ad-shelf/",
            @"/ad-row/", @"/sponsored-item/", @"/ad-item/", @"/merchandising/", @"/upgrade-component/",
            @"/marketing/", @"/home-ads/", @"/search-ads/", @"/ad-break/", @"/adbreak/", @"/advert/",
            @"/ads", @"/ad-logic", @"/adservice/", @"/ad_service/",
        ];
    });
    for (NSString *fragment in paths) {
        if (sgHas(path, fragment)) return YES;
    }
    if (sgIsEsperantoAd(path)) return YES;
    NSString *host = url.host.lowercaseString ?: @"";
    if (sgHas(host, @"doubleclick") || sgHas(host, @"googlesyndication") ||
        sgHas(host, @"googletagservices") || [host hasPrefix:@"aet."]) return YES;
    for (NSString *h in @[@"ad.spotify.com", @"ads.spotify.com", @"aet.spotify.com", @"adservice.spotify.com"]) {
        if ([host isEqualToString:h]) return YES;
    }
    NSString *query = url.query.lowercaseString ?: @"";
    if (sgHas(query, @"ad_slot=") || sgHas(query, @"adslot=") || sgHas(query, @"ad_break=") ||
        sgHas(query, @"ad_format=") || sgHas(query, @"adformat=")) return YES;
    return NO;
}

BOOL AdBlocker_shouldBlockURL(NSURL *url) {
    return g_bAdBlockerEnabled && sgIsAdURL(url);
}

#pragma mark - network hooks

static void sgHookTaskResume(void) {
    SEL sel = @selector(resume);
    Method method = class_getInstanceMethod(NSURLSessionTask.class, sel);
    if (!method || sgAlreadyHooked(method)) return;
    __block IMP original = NULL;
    IMP replacement = imp_implementationWithBlock(^(NSURLSessionTask *task) {
        NSURL *url = task.currentRequest.URL ?: task.originalRequest.URL;
        if (sgIsAdURL(url)) {
            g_adBlockerStopped++;
            SGLog(@"AdBlocker: cancelled ad request %@%@", url.host ?: @"", url.path ?: @"");
            [task cancel];
            return;
        }
        ((void (*)(id, SEL))original)(task, sel);
    });
    original = method_setImplementation(method, replacement);
    sgRemember(method, original);
}

static void sgHookDelegateResponse(NSString *className) {
    Class cls = NSClassFromString(className);
    if (!cls) return;
    SEL sel = NSSelectorFromString(@"URLSession:dataTask:didReceiveResponse:completionHandler:");
    Method method = class_getInstanceMethod(cls, sel);
    if (!method || sgAlreadyHooked(method)) return;
    if (method_getNumberOfArguments(method) != 6) return;
    char type[16];
    method_getReturnType(method, type, sizeof(type));
    if (type[0] != 'v') return;
    __block IMP original = NULL;
    IMP replacement = imp_implementationWithBlock(^(id self, NSURLSession *session, NSURLSessionDataTask *task,
                                                    NSURLResponse *response,
                                                    void (^completionHandler)(NSURLSessionResponseDisposition)) {
        NSURL *url = task.currentRequest.URL ?: task.originalRequest.URL;
        if (sgIsAdURL(url)) {
            g_adBlockerStopped++;
            SGLog(@"AdBlocker: blocked ad response %@%@", url.host ?: @"", url.path ?: @"");
            if (completionHandler) completionHandler(NSURLSessionResponseCancel);
            return;
        }
        ((void (*)(id, SEL, id, id, id, id))original)(self, sel, session, task, response, completionHandler);
    });
    original = method_setImplementation(method, replacement);
    sgRemember(method, original);
}

static void sgInstallNetworkHooks(void) {
    if (g_adBlockerNetworkInstalled) return;
    g_adBlockerNetworkInstalled = YES;
    sgHookTaskResume();
    for (NSString *name in @[@"SPTCoreURLSessionDataDelegate",
                              @"SPTDataLoaderService",
                              @"_TtC26Connectivity_HttpClientKit20HttpClientURLSession",
                              @"Connectivity_HttpClientKit.HttpClientURLSession"]) {
        sgHookDelegateResponse(name);
    }
}

#pragma mark - ad class heuristics

static NSArray<NSString *> *sgTokens(NSString *name) {
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    NSMutableString *current = [NSMutableString string];
    unichar previous = 0;
    for (NSUInteger i = 0; i < name.length; i++) {
        unichar c = [name characterAtIndex:i];
        BOOL alpha = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
        if (!alpha) {
            if (current.length) {
                [words addObject:current.lowercaseString];
                [current setString:@""];
            }
            previous = c;
            continue;
        }
        BOOL upper = (c >= 'A' && c <= 'Z');
        BOOL prevLowerOrDigit = (previous >= 'a' && previous <= 'z') || (previous >= '0' && previous <= '9');
        if (upper && current.length && prevLowerOrDigit) {
            [words addObject:current.lowercaseString];
            [current setString:@""];
        }
        [current appendFormat:@"%C", c];
        previous = c;
    }
    if (current.length) [words addObject:current.lowercaseString];
    return words;
}

static BOOL sgIsAdWord(NSString *word) {
    static NSSet<NSString *> *exact;
    static NSArray<NSString *> *roots;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        exact = [NSSet setWithArray:@[
            @"ad", @"ads", @"advert", @"adverts", @"advertisement", @"advertisements", @"advertising",
            @"advertiser", @"adservice", @"adservices", @"adimpl", @"adsimpl", @"adplatform", @"adsplatform",
            @"adloader", @"adloading", @"adplayer", @"adview", @"adcell", @"adcard", @"adbanner",
            @"bannerad", @"nativead", @"nativeads", @"sponsored", @"sponsor", @"sponsorship", @"promoted",
            @"promotion", @"promotions", @"campaign", @"campaigns", @"billboard", @"interstitial",
            @"preroll", @"midroll", @"postroll", @"leavebehind", @"upsell", @"upsells", @"upsellservice",
            @"upsellimpl", @"paywall", @"adsense", @"adtech", @"adblock", @"adblocker", @"adsserviceimpl",
            @"adsservice", @"adsplatform", @"adsimpl", @"adsbase", @"adsbaseimpl", @"adsbasecimpl",
            @"adsinstrumentation", @"adselement", @"rewardedad", @"adonappopen",
            @"embeddedad", @"embeddedads", @"sponsoredcontext", @"sponsoredplaylist", @"nativeads",
            @"adsembedded", @"adssponsored", @"adsstandalone", @"adsnowplaying", @"adsrewaded",
        ]];
        roots = @[@"advert", @"sponsor", @"upsell", @"campaign", @"interstitial", @"billboard",
                  @"preroll", @"midroll", @"postroll", @"leavebehind", @"paywall", @"adservice",
                  @"adplatform", @"adimpl", @"adsimpl", @"adsbase", @"adsembedded", @"adsstandalone",
                  @"adsnowplaying", @"adsplatform", @"adsonappopen", @"rewardedad", @"audioad",
                  @"embeddedad", @"embeddedcta", @"nativead", @"adcontroller", @"adelement", @"dsaimpl"];
    });
    if (!word.length) return NO;
    if ([exact containsObject:word]) return YES;
    for (NSString *root in roots) {
        if ([word containsString:root.lowercaseString]) return YES;
    }
    return NO;
}

static BOOL sgClassIsAd(NSString *name) {
    if (!name.length) return NO;
    for (NSString *word in sgTokens(name)) {
        if (sgIsAdWord(word)) return YES;
    }
    return NO;
}

#pragma mark - known ad pipelines (9.1.x Swift services)

static NSString *const kAdServiceNames[] = {
    @"_TtC19AdsPlatform_AdsImpl14AdsServiceImpl",
    @"_TtC29AdsNowPlaying_InStreamAdsImpl18InStreamAdsService",
    @"_TtC29AdsNowPlaying_EmbeddedNPVImpl22EmbeddedNPVServiceImpl",
    @"_TtC36AdsStandalone_LeavebehindAdsBaseImpl25LeavebehindAdsBaseService",
    @"_TtC36AdsStandalone_LeavebehindAdsBaseImpl33LeavebehindAdsBaseInternalService",
    @"_TtC35AdsEmbedded_AdsSponsoredContextImpl30AdsSponsoredContextServiceImpl",
    @"_TtC48AdsEmbedded_AdsSponsoredContextNPBAttachmentImpl43AdsSponsoredContextNPBAttachmentServiceImpl",
    @"_TtC42AdsEmbedded_AdsSponsoredPlaylistHeaderImpl37AdsSponsoredPlaylistHeaderServiceImpl",
    @"_TtC20NativeAds_LoggerImpl26NativeAdsLoggerServiceImpl",
    @"_TtC35AdsEmbedded_EmbeddedCTAElementsImpl30EmbeddedCTAElementsServiceImpl",
    @"_TtC36AdsEmbedded_EmbeddedAdControllerImpl31EmbeddedAdControllerServiceImpl",
    @"_TtC35AdsEmbedded_EmbeddedCTAElementsImpl32EmbeddedAdAdapterElementProvider",
    @"_TtC32AdsEmbedded_EmbeddedPlaylistImpl22PlaylistAdControllerV2",
    @"_TtC32AdsEmbedded_EmbeddedPlaylistImpl24PlaylistAdControllerImpl",
    @"_TtC37AdsEmbedded_EmbeddedAdPresentationKit28LeavebehindAdElementProvider",
    @"_TtC36AdsPlatform_RealTimeAdControllerImpl31RealTimeAdControllerServiceImpl",
    @"_TtC28AdsPlatform_AdsBaseSwiftImpl23AdsBaseSwiftServiceImpl",
    @"_TtC23AdsPlatform_AdsBaseImpl18AdsBaseServiceImpl",
    @"_TtC46Betamax_AudioAdPictureInPictureCoordinatorImpl41AudioAdPictureInPictureCoordinatorService",
    @"_TtC34AdsPlatform_AdsInstrumentationImpl29AdsInstrumentationServiceImpl",
    @"_TtC23AdsPlatform_ElementImpl18ElementServiceImpl",
    @"_TtC28AdsStandalone_RewardedAdImpl32RewardedAdFetchControllerService",
    @"_TtC29AdsStandalone_AdOnAppOpenImpl22AdOnAppOpenServiceImpl",
    @"_TtC32AdsEmbedded_EmbeddedCTACardsImpl23EmbeddedCTACardsService",
    @"_TtC32AdsEmbedded_EmbeddedPlaylistImpl27EmbeddedPlaylistServiceImpl",
    @"_TtC21NativeAds_ElementImpl27NativeAdsElementServiceImpl",
    @"_TtC28AdsStandalone_RewardedAdImpl28OnDemandAdEventLoggerService",
};

static NSString *const kAdViewNames[] = {
    @"_TtC18AdsPlatform_ECMKit37AdsSponsoredPlaylistHeaderCentralView",
    @"_TtC35AdsEmbedded_EmbeddedCTAElementsImpl26EmbeddedAdAdapterElementUI",
    @"_TtC22AdsPlatform_ElementKit15HtmlAdElementUI",
    @"_TtC19AdsPlatform_DSAImpl11DSAMainView",
};

static void sgSilenceServiceClass(NSString *name) {
    Class cls = NSClassFromString(name);
    if (!cls) return;
    SEL sel = sel_registerName("load");
    Method existing = class_getInstanceMethod(cls, sel);
    if (!existing || method_getNumberOfArguments(existing) != 2) return;
    char type[16];
    method_getReturnType(existing, type, sizeof(type));
    if (type[0] != 'v') return;
    Method own = sgOwnMethod(cls, sel);
    if (own && sgAlreadyHooked(own)) return;
    IMP replacement = imp_implementationWithBlock(^(id self) {
        g_adBlockerStopped++;
    });
    sgReplaceOnClass(cls, sel, replacement);
}

static void sgHideViewClass(NSString *name) {
    Class cls = NSClassFromString(name);
    if (!cls) return;
    SEL sel = @selector(didMoveToSuperview);
    Method existing = class_getInstanceMethod(cls, sel);
    if (!existing) return;
    if (method_getNumberOfArguments(existing) != 2) return;
    char type[16];
    method_getReturnType(existing, type, sizeof(type));
    if (type[0] != 'v') return;
    Method own = sgOwnMethod(cls, sel);
    if (own && sgAlreadyHooked(own)) return;
    IMP original = class_getMethodImplementation(cls, sel);
    IMP replacement = imp_implementationWithBlock(^(id self) {
        if (original) ((void (*)(id, SEL))original)(self, sel);
        if ([self isKindOfClass:UIView.class]) {
            UIView *view = (UIView *)self;
            view.hidden = YES;
            view.userInteractionEnabled = NO;
        }
        g_adBlockerStopped++;
    });
    sgReplaceOnClass(cls, sel, replacement);
}

#pragma mark - heuristics

static void sgInstallHeuristicAdHooks(void) {
    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return;
    Class *classes = (Class *)malloc(sizeof(Class) * (size_t)count);
    if (!classes) return;
    count = objc_getClassList(classes, count);
    for (int i = 0; i < count; i++) {
        Class cls = classes[i];
        if (!cls) continue;
        NSString *name = NSStringFromClass(cls);
        if (!sgClassIsAd(name)) continue;
        sgSilenceServiceClass(name);
        sgHideViewClass(name);
    }
    free(classes);
}

#pragma mark - popups and upsells

static void sgInstallPresentationGuard(void) {
    SEL sel = @selector(presentViewController:animated:completion:);
    Method method = class_getInstanceMethod(UIViewController.class, sel);
    if (!method || sgAlreadyHooked(method)) return;
    if (method_getNumberOfArguments(method) != 5) return;
    IMP original = method_getImplementation(method);
    IMP hook = imp_implementationWithBlock(^(id self, UIViewController *target, BOOL animated, void (^completion)(void)) {
        if (target && sgClassIsAd(NSStringFromClass(target.class))) {
            g_adBlockerStopped++;
            if (completion) completion();
            return;
        }
        ((void (*)(id, SEL, UIViewController *, BOOL, void (^)(void)))original)(self, sel, target, animated, completion);
    });
    sgRecordHook(method, hook);
}

static id sgReadValue(id object, NSString *key) {
    SEL selector = NSSelectorFromString(key);
    if (!object || ![object respondsToSelector:selector]) return nil;
    @try {
        return [object valueForKey:key];
    } @catch (NSException *exception) {
        return nil;
    }
}

static BOOL sgTextSells(NSString *text) {
    if (![text isKindOfClass:NSString.class]) return NO;
    NSString *lower = text.lowercaseString;
    static NSArray<NSString *> *words;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        words = @[@"premium", @"upgrade", @"subscribe", @"subscription", @"upsell", @"paywall",
                  @"ad-free", @"ad free", @"free account", @"unlimited skips", @"start premium",
                  @"get premium", @"try free", @"listening without limits", @"free tier"];
    });
    for (NSString *word in words) {
        if ([lower containsString:word]) return YES;
    }
    return NO;
}

static void sgInstallPopupGuard(void) {
    for (NSString *className in @[@"SPTEncorePopUpPresenter"]) {
        Class cls = NSClassFromString(className);
        if (!cls) continue;
        SEL sel = sel_registerName("presentPopUp:");
        Method method = class_getInstanceMethod(cls, sel);
        if (!method || sgAlreadyHooked(method) || method_getNumberOfArguments(method) != 3) continue;
        IMP original = method_getImplementation(method);
        IMP hook = imp_implementationWithBlock(^(id self, id popUp) {
            id model = sgReadValue(popUp, @"model") ?: popUp;
            NSString *title = sgReadValue(model, @"title") ?: sgReadValue(model, @"dialogTitle");
            NSString *body = sgReadValue(model, @"descriptionText") ?: sgReadValue(model, @"body") ?: sgReadValue(model, @"subtitle");
            if (sgTextSells(title) || sgTextSells(body)) {
                g_adBlockerStopped++;
                return;
            }
            ((void (*)(id, SEL, id))original)(self, sel, popUp);
        });
        sgRecordHook(method, hook);
    }
}

#pragma mark - public surface

static void sgInstallKnownClasses(void) {
    for (size_t i = 0; i < sizeof(kAdServiceNames) / sizeof(kAdServiceNames[0]); i++) {
        sgSilenceServiceClass(kAdServiceNames[i]);
    }
    for (size_t i = 0; i < sizeof(kAdViewNames) / sizeof(kAdViewNames[0]); i++) {
        sgHideViewClass(kAdViewNames[i]);
    }
}

void AdBlocker_init(void) {
    if (g_adBlockerInitialized) return;
    g_adBlockerInitialized = YES;
    g_bAdBlockerEnabled = YES;

    sgInstallNetworkHooks();
    sgInstallKnownClasses();
    sgInstallPresentationGuard();
    sgInstallPopupGuard();
    // objc_getClassList over Spotify's binary is slow; keep it off the main thread
    // so it does not stall the launch or delay the redesign's veil fade.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        sgInstallHeuristicAdHooks();
        SGLog(@"AdBlocker: active (%d hook methods)", g_adBlockerHooks);
    });
}

void AdBlocker_cleanup(void) {
    for (int i = g_adBlockerHooks - 1; i >= 0; i--) {
        method_setImplementation(g_adBlockerMethods[i], g_adBlockerOriginals[i]);
    }
    g_adBlockerHooks = 0;
    g_adBlockerInitialized = NO;
    g_bAdBlockerEnabled = NO;
}

NSUInteger AdBlocker_stoppedCount(void) { return g_adBlockerStopped; }
void AdBlocker_resetCounters(void) { g_adBlockerStopped = 0; }

__attribute__((constructor))
static void AdBlocker_auto_init(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    id enabled = [defaults objectForKey:@"adBlockerEnabled"];
    if (enabled && ![enabled boolValue]) return;
    AdBlocker_init();
    // Swift ad services register lazily; rescan shortly after launch and again a little later.
    // Both rescans run on a utility queue so they do not stall UI rendering on main.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                   dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        if (!g_bAdBlockerEnabled) return;
        sgInstallKnownClasses();
        sgInstallHeuristicAdHooks();
        sgInstallPresentationGuard();
        sgInstallPopupGuard();
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)),
                   dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        if (!g_bAdBlockerEnabled) return;
        sgInstallKnownClasses();
        sgInstallHeuristicAdHooks();
    });
}