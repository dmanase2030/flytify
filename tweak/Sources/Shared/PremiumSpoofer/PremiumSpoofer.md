# PremiumSpoofer for Flytify

**Location** — Flytify tweak, iOS, Theos  
**Date** — 2026

## Code

```objectivec
#ifndef PremiumSpoofer_h
#define PremiumSpoofer_h

#import <Foundation/Foundation.h>

// Premium feature states
extern BOOL g_bPremiumEnabled;
extern BOOL g_bOfflineEnabled;
extern BOOL g_bAdFreeEnabled;

// State accessors
BOOL premiumSpoofer_isPremium(void);
BOOL premiumSpoofer_isOfflineEnabled(void);
BOOL premiumSpoofer_isAdFreeEnabled(void);

// Initialize the spoofer - hook premium checks
void PremiumSpoofer_init(void);

// Restore original implementations
void PremiumSpoofer_cleanup(void);

#endif /* PremiumSpoofer_h */
```

```objectivec
#import "PremiumSpoofer.h"
#import <objc/runtime.h>

// Premium feature globals
BOOL g_bPremiumEnabled = NO;
BOOL g_bOfflineEnabled = NO;
BOOL g_bAdFreeEnabled = NO;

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

// Generic permissive stubs used by the offline/download gate scan.
static BOOL hooked_offline_yes(id self, SEL _cmd) {
    return YES;
}

static id hooked_empty_reasons(id self, SEL _cmd) {
    return [NSSet set];
}

// Every hooked method and the implementation it replaced, so cleanup can restore them.
static Method g_hooked_methods[512];
static IMP g_hooked_originals[512];
static int g_hooked_count = 0;

static BOOL sg_record_method(Method method, IMP replacement) {
    if (!method) return NO;
    for (int i = 0; i < g_hooked_count; i++) {
        if (g_hooked_methods[i] == method) return YES;
    }
    IMP original = method_setImplementation(method, replacement);
    if (g_hooked_count < (int)(sizeof(g_hooked_methods) / sizeof(g_hooked_methods[0]))) {
        g_hooked_methods[g_hooked_count] = method;
        g_hooked_originals[g_hooked_count] = original;
        g_hooked_count++;
    }
    return YES;
}

// Hooks one instance method. Returns YES if the method exists and is hooked.
static BOOL sg_hook(Class cls, SEL sel, IMP replacement) {
    if (!cls) return NO;
    Method method = class_getInstanceMethod(cls, sel);
    if (!method) return NO;
    return sg_record_method(method, replacement);
}

// True when a selector looks like a permission check for offline playback or download
// (canDownload, canPlayOffline, isOfflineDownloadEnabled, ...). Network-state selectors
// such as isOffline or isOfflineMode are deliberately excluded.
static BOOL sg_offline_capability_selector(NSString *selector) {
    NSString *lower = selector.lowercaseString;
    if (!([lower containsString:@"offline"] || [lower containsString:@"download"])) return NO;
    if ([lower isEqualToString:@"isoffline"] || [lower isEqualToString:@"isofflinemode"] ||
        [lower isEqualToString:@"isofflineplayback"] || [lower isEqualToString:@"iscurrentlyoffline"] ||
        [lower isEqualToString:@"isofflinenow"]) return NO;
    if ([lower containsString:@"connected"] || [lower containsString:@"reachable"]) return NO;
    if ([lower containsString:@"block"] || [lower containsString:@"disallow"] ||
        [lower containsString:@"deny"] || [lower containsString:@"forbid"]) return NO;
    if ([lower hasPrefix:@"can"] || [lower hasPrefix:@"allow"] || [lower hasPrefix:@"supports"] ||
        [lower hasPrefix:@"shouldallow"]) return YES;
    if (([lower hasPrefix:@"is"] || [lower hasPrefix:@"are"] || [lower hasPrefix:@"has"]) &&
        ([lower containsString:@"enable"] || [lower containsString:@"allow"] ||
         [lower containsString:@"availab"] || [lower containsString:@"support"] ||
         [lower containsString:@"permit"])) return YES;
    return NO;
}

// Scans Spotify's restriction/download/offline classes and opens every offline and download
// gate it can identify. Reason sets (disallowDownloadingReasons and friends) become empty.
static void sg_scan_offline_gates(void) {
    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return;
    Class *classes = (Class *)malloc(sizeof(Class) * (size_t)count);
    if (!classes) return;
    count = objc_getClassList(classes, count);
    for (int i = 0; i < count; i++) {
        Class cls = classes[i];
        if (!cls) continue;
        NSString *name = NSStringFromClass(cls);
        NSString *lower = name.lowercaseString;
        if (!([lower containsString:@"restriction"] || [lower containsString:@"download"] ||
              [lower containsString:@"offline"] || [lower containsString:@"playeroption"])) continue;
        unsigned int method_count = 0;
        Method *methods = class_copyMethodList(cls, &method_count);
        if (!methods) continue;
        for (unsigned int j = 0; j < method_count; j++) {
            Method method = methods[j];
            if (method_getNumberOfArguments(method) != 2) continue;
            SEL sel = method_getName(method);
            NSString *sel_name = NSStringFromSelector(sel);
            char return_type[16];
            method_getReturnType(method, return_type, sizeof(return_type));
            if ((return_type[0] == 'B' || return_type[0] == 'c') &&
                sg_offline_capability_selector(sel_name)) {
                sg_record_method(method, (IMP)hooked_offline_yes);
            } else if (return_type[0] == '@' && [sel_name hasSuffix:@"Reasons"] &&
                       ([sel_name rangeOfString:@"offline" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                        [sel_name rangeOfString:@"download" options:NSCaseInsensitiveSearch].location != NSNotFound)) {
                sg_record_method(method, (IMP)hooked_empty_reasons);
            }
        }
        free(methods);
    }
    free(classes);
}

void PremiumSpoofer_init(void) {
    if (g_hooked_count > 0) return;

    BOOL premium = NO;
    premium = sg_hook(NSClassFromString(@"SPTPremium"), @selector(isPremium), (IMP)hooked_isPremium) || premium;
    premium = sg_hook(NSClassFromString(@"SPTSubscription"), @selector(isPremium), (IMP)hooked_isPremium) || premium;
    g_bPremiumEnabled = premium;

    BOOL offline = NO;
    offline = sg_hook(NSClassFromString(@"SPTPlayback"), @selector(canPlayOffline), (IMP)hooked_canPlayOffline) || offline;
    offline = sg_hook(NSClassFromString(@"SPTLicense"), @selector(canPlayOffline), (IMP)hooked_canPlayOffline) || offline;
    g_bOfflineEnabled = offline;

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

    // Offline / download capability gates present on this Spotify build.
    int before = g_hooked_count;
    sg_scan_offline_gates();
    if (g_hooked_count > before) g_bOfflineEnabled = YES;
}

void PremiumSpoofer_cleanup(void) {
    for (int i = 0; i < g_hooked_count; i++) {
        method_setImplementation(g_hooked_methods[i], g_hooked_originals[i]);
    }
    g_hooked_count = 0;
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
    // Spotify registers some Swift classes lazily; rescan once to catch those.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (!g_bPremiumEnabled) return;
        int before = g_hooked_count;
        sg_scan_offline_gates();
        if (g_hooked_count > before) g_bOfflineEnabled = YES;
    });
}
```