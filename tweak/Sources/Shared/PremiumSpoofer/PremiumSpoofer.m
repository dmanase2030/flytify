#import "PremiumSpoofer.h"
#import <objc/runtime.h>

// Premium feature globals
BOOL g_bPremiumEnabled = NO;
BOOL g_bOfflineEnabled = NO;
BOOL g_bAdFreeEnabled = NO;

static NSUInteger g_offlineHooks = 0;

// Hooked implementations. Return types match the methods they replace.
static BOOL hooked_isPremium(id self, SEL _cmd) {
    return YES;
}

static BOOL hooked_canPlayOffline(id self, SEL _cmd) {
    return YES;
}

static BOOL hooked_checkAds(id self, SEL _cmd) {
    return NO;
}

static NSInteger hooked_maximumBitrate(id self, SEL _cmd) {
    return 320000;
}

static NSInteger hooked_allowedBitrate(id self, SEL _cmd) {
    return 320000;
}

static BOOL hooked_canSkip(id self, SEL _cmd) {
    return YES;
}

static NSInteger hooked_skipCountRemaining(id self, SEL _cmd) {
    return 999;
}

static BOOL hooked_isShuffleEnabled(id self, SEL _cmd) {
    return NO;
}

static BOOL hooked_allowShuffle(id self, SEL _cmd) {
    return YES;
}

static BOOL hooked_isExplicitAllowed(id self, SEL _cmd) {
    return YES;
}

// Offline / download capability gates.
static BOOL hooked_offline_allow(id self, SEL _cmd) {
    return YES;
}

static BOOL hooked_offline_deny(id self, SEL _cmd) {
    return NO;
}

static NSInteger hooked_offline_limit(id self, SEL _cmd) {
    return 10000;
}

// Every hooked method and the implementation it replaced, so cleanup can restore them.
#define SG_MAX_HOOKS 512
static Method g_hooked_methods[SG_MAX_HOOKS];
static IMP g_hooked_originals[SG_MAX_HOOKS];
static int g_hooked_count = 0;

static BOOL sg_is_hooked(Method method) {
    for (int i = 0; i < g_hooked_count; i++) {
        if (g_hooked_methods[i] == method) return YES;
    }
    return NO;
}

static BOOL sg_record_pair(Method method, IMP original) {
    if (!method || !original || sg_is_hooked(method)) return NO;
    if (g_hooked_count >= SG_MAX_HOOKS) return NO;
    g_hooked_methods[g_hooked_count] = method;
    g_hooked_originals[g_hooked_count] = original;
    g_hooked_count++;
    return YES;
}

// Hooks one instance method. Returns YES if the method exists and is hooked.
static BOOL sg_hook(Class cls, SEL sel, IMP replacement) {
    if (!cls) return NO;
    Method method = class_getInstanceMethod(cls, sel);
    if (!method) return NO;
    if (sg_is_hooked(method)) return YES;
    IMP original = method_setImplementation(method, replacement);
    sg_record_pair(method, original);
    return YES;
}

#pragma mark - offline product flags

static NSDictionary<NSString *, NSString *> *sg_offline_flags(void) {
    static NSDictionary<NSString *, NSString *> *flags;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        flags = @{
            @"offline": @"1",
            @"can-use-offline": @"1",
            @"max-offline-downloads-per-device": @"10000",
            @"max-offline-tracks": @"10000",
        };
    });
    return flags;
}

static id sg_rewrite_flags_dictionary(id value) {
    if (![value isKindOfClass:NSDictionary.class]) return value;
    NSMutableDictionary *copy = [value mutableCopy];
    [copy addEntriesFromDictionary:sg_offline_flags()];
    return copy;
}

// SPTCoreProductState is the ObjC face of the core's product state. The download UI and
// the native offline queue ask it for these keys, so answer them without passing the
// question to the real store.
static BOOL sg_install_offline_flags(void) {
    Class cls = NSClassFromString(@"SPTCoreProductState");
    if (!cls) return NO;
    BOOL hooked = NO;
    NSDictionary<NSString *, NSString *> *flags = sg_offline_flags();

    for (NSString *name in @[@"stringForKey:", @"objectForKey:", @"objectForKeyedSubscript:"]) {
        SEL sel = NSSelectorFromString(name);
        Method method = class_getInstanceMethod(cls, sel);
        if (!method || method_getNumberOfArguments(method) != 3) continue;
        char type[8];
        method_getReturnType(method, type, sizeof(type));
        if (type[0] != '@') continue;
        if (sg_is_hooked(method)) { hooked = YES; continue; }
        __block IMP original = NULL;
        IMP replacement = imp_implementationWithBlock(^id(id self, id key) {
            if ([key isKindOfClass:NSString.class]) {
                NSString *forced = flags[key];
                if (forced) return forced;
            }
            return ((id (*)(id, SEL, id))original)(self, sel, key);
        });
        original = method_setImplementation(method, replacement);
        sg_record_pair(method, original);
        g_offlineHooks++;
        hooked = YES;
    }

    SEL boolSel = NSSelectorFromString(@"boolForKey:");
    Method boolMethod = class_getInstanceMethod(cls, boolSel);
    if (boolMethod && method_getNumberOfArguments(boolMethod) == 3) {
        char type[8];
        method_getReturnType(boolMethod, type, sizeof(type));
        if ((type[0] == 'B' || type[0] == 'c') && !sg_is_hooked(boolMethod)) {
            __block IMP original = NULL;
            IMP replacement = imp_implementationWithBlock(^BOOL(id self, id key) {
                NSString *forced = [key isKindOfClass:NSString.class] ? flags[key] : nil;
                if (forced) return forced.boolValue;
                return ((BOOL (*)(id, SEL, id))original)(self, boolSel, key);
            });
            original = method_setImplementation(boolMethod, replacement);
            sg_record_pair(boolMethod, original);
            g_offlineHooks++;
            hooked = YES;
        }
    }

    SEL intSel = NSSelectorFromString(@"integerForKey:");
    Method intMethod = class_getInstanceMethod(cls, intSel);
    if (intMethod && method_getNumberOfArguments(intMethod) == 3) {
        char type[8];
        method_getReturnType(intMethod, type, sizeof(type));
        if ((type[0] == 'q' || type[0] == 'Q' || type[0] == 'i' || type[0] == 'I') && !sg_is_hooked(intMethod)) {
            __block IMP original = NULL;
            IMP replacement = imp_implementationWithBlock(^NSInteger(id self, id key) {
                NSString *forced = [key isKindOfClass:NSString.class] ? flags[key] : nil;
                if (forced) return forced.integerValue;
                return ((NSInteger (*)(id, SEL, id))original)(self, intSel, key);
            });
            original = method_setImplementation(intMethod, replacement);
            sg_record_pair(intMethod, original);
            g_offlineHooks++;
            hooked = YES;
        }
    }

    for (NSString *name in @[@"setOriginalValues:", @"setOverrides:"]) {
        SEL sel = NSSelectorFromString(name);
        Method method = class_getInstanceMethod(cls, sel);
        if (!method || method_getNumberOfArguments(method) != 3 || sg_is_hooked(method)) continue;
        char type[8];
        method_getReturnType(method, type, sizeof(type));
        if (type[0] != 'v') continue;
        __block IMP original = NULL;
        IMP replacement = imp_implementationWithBlock(^(id self, NSDictionary *dict) {
            ((void (*)(id, SEL, id))original)(self, sel, sg_rewrite_flags_dictionary(dict));
        });
        original = method_setImplementation(method, replacement);
        sg_record_pair(method, original);
        g_offlineHooks++;
        hooked = YES;
    }

    for (NSString *name in @[@"values", @"originalValues"]) {
        SEL sel = NSSelectorFromString(name);
        Method method = class_getInstanceMethod(cls, sel);
        if (!method || method_getNumberOfArguments(method) != 2 || sg_is_hooked(method)) continue;
        char type[8];
        method_getReturnType(method, type, sizeof(type));
        if (type[0] != '@') continue;
        __block IMP original = NULL;
        IMP replacement = imp_implementationWithBlock(^id(id self) {
            return sg_rewrite_flags_dictionary(((id (*)(id, SEL))original)(self, sel));
        });
        original = method_setImplementation(method, replacement);
        sg_record_pair(method, original);
        g_offlineHooks++;
        hooked = YES;
    }

    for (NSString *name in @[@"valuesDictFromMap:", @"valuesDictFromChangedKeys:"]) {
        SEL sel = NSSelectorFromString(name);
        Method method = class_getInstanceMethod(cls, sel);
        if (!method || method_getNumberOfArguments(method) != 3 || sg_is_hooked(method)) continue;
        char type[8];
        method_getReturnType(method, type, sizeof(type));
        if (type[0] != '@') continue;
        __block IMP original = NULL;
        IMP replacement = imp_implementationWithBlock(^id(id self, void *argument) {
            return sg_rewrite_flags_dictionary(((id (*)(id, SEL, void *))original)(self, sel, argument));
        });
        original = method_setImplementation(method, replacement);
        sg_record_pair(method, original);
        g_offlineHooks++;
        hooked = YES;
    }

    return hooked;
}

#pragma mark - offline gate scan

static BOOL sg_offline_selector(NSString *lower) {
    if (!([lower containsString:@"offline"] || [lower containsString:@"download"])) return NO;
    if ([lower isEqualToString:@"isoffline"] || [lower isEqualToString:@"isofflinemode"] ||
        [lower isEqualToString:@"isofflineplayback"] || [lower isEqualToString:@"iscurrentlyoffline"] ||
        [lower isEqualToString:@"isofflinenow"]) return NO;
    if ([lower containsString:@"connected"] || [lower containsString:@"reachable"]) return NO;
    return YES;
}

static BOOL sg_offline_wants_no(NSString *lower) {
    return [lower containsString:@"disallow"] || [lower containsString:@"forbid"] ||
           [lower containsString:@"deny"] || [lower containsString:@"prohibit"] ||
           [lower containsString:@"block"] || [lower containsString:@"restrict"] ||
           [lower containsString:@"disabled"] || [lower containsString:@"unavailable"] ||
           [lower containsString:@"disallowed"] || [lower containsString:@"notallowed"];
}

static BOOL sg_offline_wants_yes(NSString *lower) {
    return [lower hasPrefix:@"can"] || [lower hasPrefix:@"allow"] || [lower hasPrefix:@"supports"] ||
           [lower hasPrefix:@"should"] || [lower hasPrefix:@"is"] || [lower hasPrefix:@"are"] ||
           [lower hasPrefix:@"has"] || [lower containsString:@"allowed"] ||
           [lower containsString:@"enabled"] || [lower containsString:@"available"];
}

// Opens every offline / download restriction in the classes Spotify uses for them
// (SPTPlayerRestrictions, the download managers, capability and entitlement objects).
static BOOL sg_scan_offline_gates(void) {
    BOOL hooked = NO;
    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return NO;
    Class *classes = (Class *)malloc(sizeof(Class) * (size_t)count);
    if (!classes) return NO;
    count = objc_getClassList(classes, count);
    for (int i = 0; i < count; i++) {
        Class cls = classes[i];
        if (!cls) continue;
        NSString *name = NSStringFromClass(cls).lowercaseString;
        if (!([name containsString:@"restriction"] || [name containsString:@"download"] ||
              [name containsString:@"offline"] || [name containsString:@"playeroption"] ||
              [name containsString:@"capabilit"] || [name containsString:@"entitlement"])) continue;
        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(cls, &methodCount);
        if (!methods) continue;
        for (unsigned int j = 0; j < methodCount; j++) {
            Method method = methods[j];
            if (method_getNumberOfArguments(method) != 2) continue;
            SEL sel = method_getName(method);
            NSString *selector = NSStringFromSelector(sel);
            NSString *lower = selector.lowercaseString;
            if (!sg_offline_selector(lower)) continue;
            if (sg_is_hooked(method)) { hooked = YES; continue; }
            char type[16];
            method_getReturnType(method, type, sizeof(type));
            if (type[0] == 'B' || type[0] == 'c') {
                BOOL value;
                if (sg_offline_wants_no(lower)) value = NO;
                else if (sg_offline_wants_yes(lower)) value = YES;
                else continue;
                if (sg_hook(cls, sel, value ? (IMP)hooked_offline_allow : (IMP)hooked_offline_deny)) {
                    g_offlineHooks++;
                    hooked = YES;
                }
            } else if (type[0] == '@' && [lower containsString:@"reasons"]) {
                __block IMP original = NULL;
                IMP replacement = imp_implementationWithBlock(^id(id self) {
                    id result = ((id (*)(id, SEL))original)(self, sel);
                    if ([result isKindOfClass:NSSet.class]) return [NSSet set];
                    if ([result isKindOfClass:NSArray.class]) return @[];
                    if ([result isKindOfClass:NSDictionary.class]) return @{};
                    return result;
                });
                original = method_setImplementation(method, replacement);
                sg_record_pair(method, original);
                g_offlineHooks++;
                hooked = YES;
            } else if ((type[0] == 'q' || type[0] == 'Q' || type[0] == 'i' || type[0] == 'I') &&
                       ([lower containsString:@"limit"] || [lower containsString:@"max"] ||
                        [lower containsString:@"quota"])) {
                if (sg_hook(cls, sel, (IMP)hooked_offline_limit)) {
                    g_offlineHooks++;
                    hooked = YES;
                }
            }
        }
        free(methods);
    }
    free(classes);
    return hooked;
}

static void sg_schedule_offline_rescan(int attempts) {
    if (attempts <= 0 || g_bOfflineEnabled) return;
    // Run off-main: sg_scan_offline_gates() calls objc_getClassList over the whole binary
    // and blocks the calling thread for tens of milliseconds; keeping it off main avoids
    // stalling the launch and delaying the redesign's veil fade.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.75 * NSEC_PER_SEC)),
                   dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        if (g_bOfflineEnabled) return;
        BOOL flags = sg_install_offline_flags();
        BOOL scan = sg_scan_offline_gates();
        if (flags || scan) g_bOfflineEnabled = YES;
        else sg_schedule_offline_rescan(attempts - 1);
    });
}

#pragma mark - public surface

void PremiumSpoofer_init(void) {
    if (g_hooked_count > 0) return;

    BOOL premium = NO;
    premium = sg_hook(NSClassFromString(@"SPTPremium"), @selector(isPremium), (IMP)hooked_isPremium) || premium;
    premium = sg_hook(NSClassFromString(@"SPTSubscription"), @selector(isPremium), (IMP)hooked_isPremium) || premium;
    g_bPremiumEnabled = premium;

    BOOL offline = NO;
    offline = sg_hook(NSClassFromString(@"SPTPlayback"), @selector(canPlayOffline), (IMP)hooked_canPlayOffline) || offline;
    offline = sg_hook(NSClassFromString(@"SPTLicense"), @selector(canPlayOffline), (IMP)hooked_canPlayOffline) || offline;

    BOOL adfree = NO;
    adfree = sg_hook(NSClassFromString(@"SPTAds"), @selector(checkAds), (IMP)hooked_checkAds) || adfree;
    adfree = sg_hook(NSClassFromString(@"SPTAd"), @selector(checkAds), (IMP)hooked_checkAds) || adfree;
    g_bAdFreeEnabled = adfree;

    // Bitrate, skips, shuffle and explicit-content gates.
    sg_hook(NSClassFromString(@"SPTPlayer"), @selector(maximumBitrate), (IMP)hooked_maximumBitrate);
    sg_hook(NSClassFromString(@"SPTPlayer"), @selector(allowedBitrate), (IMP)hooked_allowedBitrate);
    sg_hook(NSClassFromString(@"SPTPlayback"), @selector(canSkip), (IMP)hooked_canSkip);
    sg_hook(NSClassFromString(@"SPTPlayback"), @selector(skipCountRemaining), (IMP)hooked_skipCountRemaining);
    sg_hook(NSClassFromString(@"SPTShuffle"), @selector(isShuffleEnabled), (IMP)hooked_isShuffleEnabled);
    sg_hook(NSClassFromString(@"SPTShuffle"), @selector(allowShuffle), (IMP)hooked_allowShuffle);
    sg_hook(NSClassFromString(@"SPTExplicit"), @selector(isExplicitAllowed), (IMP)hooked_isExplicitAllowed);

    // Offline: the product-state flags the download UI and queue read, then every
    // offline/download restriction in the classes present on this build.
    BOOL flags = sg_install_offline_flags();
    if (flags) offline = YES;
    g_bOfflineEnabled = offline;
    // sg_scan_offline_gates() calls objc_getClassList — defer to background so the
    // dylib-load constructor does not block the main thread during cold start.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        if (sg_scan_offline_gates()) g_bOfflineEnabled = YES;
    });

    sg_schedule_offline_rescan(12);
}

void PremiumSpoofer_cleanup(void) {
    for (int i = g_hooked_count - 1; i >= 0; i--) {
        method_setImplementation(g_hooked_methods[i], g_hooked_originals[i]);
    }
    g_hooked_count = 0;
    g_offlineHooks = 0;
    g_bPremiumEnabled = NO;
    g_bOfflineEnabled = NO;
    g_bAdFreeEnabled = NO;
}

BOOL premiumSpoofer_isPremium(void) { return g_bPremiumEnabled; }
BOOL premiumSpoofer_isOfflineEnabled(void) { return g_bOfflineEnabled; }
BOOL premiumSpoofer_isAdFreeEnabled(void) { return g_bAdFreeEnabled; }

// Activates the spoofer when the tweak loads, unless the preference toggle is off.
__attribute__((constructor))
static void PremiumSpoofer_auto_init(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    id enabled = [defaults objectForKey:@"premiumSpooferEnabled"];
    if (enabled && ![enabled boolValue]) return;
    PremiumSpoofer_init();
}