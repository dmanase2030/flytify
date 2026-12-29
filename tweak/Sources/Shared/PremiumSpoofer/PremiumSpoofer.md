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

// Every hooked method and the implementation it replaced, so cleanup can restore them.
static Method g_hooked_methods[32];
static IMP g_hooked_originals[32];
static int g_hooked_count = 0;

// Hooks one instance method. Returns YES if the method exists and is hooked.
static BOOL sg_hook(Class cls, SEL sel, IMP replacement) {
    if (!cls) return NO;
    Method method = class_getInstanceMethod(cls, sel);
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
}
```

## Technical Notes

### What the fix does

- `method_getImplementation()` returns a generic `IMP`. It is no longer assigned to a typed function pointer — `sg_hook` receives `method_setImplementation()`'s returned `IMP` directly, so there is no incompatible function-pointer conversion.
- `class_getInstanceMethod(cls, sel)` is used for every lookup.
- Hooked functions use the real return types of the methods they replace: `BOOL` for the boolean checks (`isPremium`, `canPlayOffline`, `checkAds`, `canSkip`, `isShuffleEnabled`, `allowShuffle`, `isExplicitAllowed`) and `NSInteger` for the numeric ones (`maximumBitrate`, `allowedBitrate`, `skipCountRemaining`). Returning an `NSNumber *` from a method whose caller expects `BOOL`/`NSInteger` would be a runtime glitch; this avoids it.
- `PremiumSpoofer_init()` is idempotent and `PremiumSpoofer_cleanup()` restores every replaced implementation from the saved `Method`/`IMP` pairs.
- A `__attribute__((constructor))` calls `PremiumSpoofer_init()` at tweak load. The `premiumSpooferEnabled` default (from `PremiumSpooferPreferences.plist`) gates it: if the key exists and is false, the spoofer stays off.
- The state accessors declared in `PremiumSpoofer.h` are implemented (`premiumSpoofer_isPremium()`, `premiumSpoofer_isOfflineEnabled()`, `premiumSpoofer_isAdFreeEnabled()`).

### Hooked selectors

| Selector | Class (example) | Behaviour |
|---|---|---|
| `isPremium` | `SPTPremium`, `SPTSubscription` | Returns `YES` |
| `canPlayOffline` | `SPTPlayback`, `SPTLicense` | Returns `YES` |
| `checkAds` | `SPTAds`, `SPTAd` | Returns `NO` |
| `maximumBitrate` | `SPTPlayer` | Returns `320000` (320 kbps) |
| `allowedBitrate` | `SPTPlayer` | Returns `320000` |
| `canSkip` | `SPTPlayback` | Returns `YES` |
| `skipCountRemaining` | `SPTPlayback` | Returns `999` |
| `isShuffleEnabled` | `SPTShuffle` | Returns `NO` |
| `allowShuffle` | `SPTShuffle` | Returns `YES` |
| `isExplicitAllowed` | `SPTExplicit` | Returns `YES` |

### Build and run

The Makefile collects every `*.m` under `Sources/`, so the module is built without a Makefile edit:

```bash
make release    # produces out/flytify-<version>.ipa
make install    # sign and install on the connected device
```

The constructor activates the hooks at load. The globals `g_bPremiumEnabled`, `g_bOfflineEnabled`, `g_bAdFreeEnabled` and the accessor functions expose state to any other tweak component.

### Preference toggle

`PremiumSpooferPreferences.plist` defines the toggle (`premiumSpooferEnabled`, default `true`). If the key is present and false at load, the constructor skips `PremiumSpoofer_init()`.
