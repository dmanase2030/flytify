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

// Initialize the spoofer - hook premium checks
void PremiumSpoofer_init(void);

// Cleanup hooks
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

// Forward declarations of functions we'll hook
static id (*original_isPremium)(id, SEL) = NULL;
static id (*original_canPlayOffline)(id, SEL) = NULL;
static id (*original_checkAds)(id, SEL) = NULL;

// Hooked premium check - always returns YES
static id hooked_isPremium(id self, SEL _cmd) {
    return @(YES);
}

// Hooked offline check - always returns YES
static id hooked_canPlayOffline(id self, SEL _cmd) {
    return @(YES);
}

// Hooked ads check - always returns NO (ad-free)
static id hooked_checkAds(id self, SEL _cmd) {
    return @(NO);
}

void PremiumSpoofer_init(void) {
    // Hook Spotify premium verification
    Class spotifyClass = NSClassFromString(@"SPTPremium");
    if (spotifyClass) {
        Method premiumMethod = [spotifyClass instanceMethodSelector:@selector(isPremium)];
        if (premiumMethod) {
            original_isPremium = method_getImplementation(premiumMethod);
            method_setImplementation(premiumMethod, (IMP)hooked_isPremium);
            g_bPremiumEnabled = YES;
        }
    }
    
    // Hook offline playback capability
    Class playbackClass = NSClassFromString(@"SPTPlayback");
    if (playbackClass) {
        Method offlineMethod = [playbackClass instanceMethodSelector:@selector(canPlayOffline)];
        if (offlineMethod) {
            original_canPlayOffline = method_getImplementation(offlineMethod);
            method_setImplementation(offlineMethod, (IMP)hooked_canPlayOffline);
            g_bOfflineEnabled = YES;
        }
    }
    
    // Hook ads checking
    Class adsClass = NSClassFromString(@"SPTAds");
    if (adsClass) {
        Method adsMethod = [adsClass instanceMethodSelector:@selector(checkAds)];
        if (adsMethod) {
            original_checkAds = method_getImplementation(adsMethod);
            method_setImplementation(adsMethod, (IMP)hooked_checkAds);
            g_bAdFreeEnabled = YES;
        }
    }
    
    // Additional: hook premium subscription state
    Class subscriptionClass = NSClassFromString(@"SPTSubscription");
    if (subscriptionClass) {
        Method subMethod = [subscriptionClass instanceMethodSelector:@selector(isPremium)];
        if (subMethod && !original_isPremium) {
            original_isPremium = method_getImplementation(subMethod);
            method_setImplementation(subMethod, (IMP)hooked_isPremium);
            g_bPremiumEnabled = YES;
        }
    }
    
    // Hook offline license check
    Class licenseClass = NSClassFromString(@"SPTLicense");
    if (licenseClass) {
        Method licenseMethod = [licenseClass instanceMethodSelector:@selector(canPlayOffline)];
        if (licenseMethod && !original_canPlayOffline) {
            original_canPlayOffline = method_getImplementation(licenseMethod);
            method_setImplementation(licenseMethod, (IMP)hooked_canPlayOffline);
            g_bOfflineEnabled = YES;
        }
    }
    
    // Hook ad frequency/state checks
    Class adClass = NSClassFromString(@"SPTAd");
    if (adClass) {
        Method adMethod = [adClass instanceMethodSelector:@selector(checkAds)];
        if (adMethod && !original_checkAds) {
            original_checkAds = method_getImplementation(adMethod);
            method_setImplementation(adMethod, (IMP)hooked_checkAds);
            g_bAdFreeEnabled = YES;
        }
    }
}

void PremiumSpoofer_cleanup(void) {
    // In a real implementation, we would restore original implementations
    // For this spoofer, the hooks persist for the session
}
```