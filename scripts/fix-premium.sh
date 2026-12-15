#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CORE="tweak/Sources/Core"
mkdir -p "$CORE"

cat > "$CORE/SGPremium.h" <<'EOF'
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

BOOL SGPremiumEnabled(void);
void SGPremiumSetEnabled(BOOL enabled);

NS_ASSUME_NONNULL_END
EOF

cat > "$CORE/SGPremium.x" <<'EOF'
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import "SGPremium.h"

static NSString * const kSGPremiumKey = @"SGPremiumEnabled";
static BOOL g_premiumEnabled = YES;

static void SGLog(NSString *msg) { NSLog(@"[FlytifyPremium] %@", msg); }

%ctor {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kSGPremiumKey];
    if (v != nil) g_premiumEnabled = [v boolValue];
}

BOOL SGPremiumEnabled(void) { return g_premiumEnabled; }

void SGPremiumSetEnabled(BOOL e) {
    g_premiumEnabled = e;
    [[NSUserDefaults standardUserDefaults] setBool:e forKey:kSGPremiumKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

// ─── layer 1: product state ───────────────────────────────
%hook SPTPremiumService
- (BOOL)isPremium { return SGPremiumEnabled() ? YES : %orig; }
%end

%hook SPTCoreProductState
- (BOOL)isPremium { return SGPremiumEnabled() ? YES : %orig; }
%end

// ─── layer 2: account payload rewrite ─────────────────────
%hook SPTDataLoaderService
- (void)modifyAttributes:(NSMutableDictionary<NSString *, id> *)attributes {
    %orig;
    if (!SGPremiumEnabled() || !attributes) return;
    attributes[@"type"]              = @"premium";
    attributes[@"financial-product"] = @"pr:premium,tc:0";
    attributes[@"player-license"]    = @"premium";
    attributes[@"streaming-rules"]   = @"premium";
    attributes[@"name"]              = @"Spotify Premium";
    SGLog(@"premium attributes rewritten");
}
%end

// ─── layer 3: kill upsell / paywall popups ────────────────
static BOOL SGPremiumIsUpsellVC(UIViewController *vc) {
    if (!vc) return NO;
    NSString *n = NSStringFromClass([vc class]);
    if (!n) return NO;
    return [n localizedCaseInsensitiveContainsString:@"Premium"] ||
           [n localizedCaseInsensitiveContainsString:@"Upsell"]  ||
           [n localizedCaseInsensitiveContainsString:@"FreeTier"] ||
           [n localizedCaseInsensitiveContainsString:@"Paywall"] ||
           [n localizedCaseInsensitiveContainsString:@"Plus"];
}

%hook PopUpPresentableContainer
- (void)presentViewController:(UIViewController *)vc
                     animated:(BOOL)animated
                   completion:(void (^)(void))completion {
    if (SGPremiumEnabled() && SGPremiumIsUpsellVC(vc)) {
        SGLog(@"suppressed upsell VC");
        return;
    }
    %orig;
}
%end

%hook SPTPopupManager
- (void)presentPopup:(id)popup {
    if (!SGPremiumEnabled()) return %orig;
    NSString *n = popup ? NSStringFromClass([popup class]) : nil;
    if (n && ([n localizedCaseInsensitiveContainsString:@"Premium"] ||
              [n localizedCaseInsensitiveContainsString:@"Upsell"])) {
        SGLog(@"suppressed upsell popup");
        return;
    }
    %orig;
}
%end

// ─── layer 4: on-demand / skip gate ───────────────────────
%hook SPTAppRemoteUserCapabilities
- (BOOL)canPlayOnDemand { return SGPremiumEnabled() ? YES : %orig; }
%end

%hook SPTPlayerService
- (BOOL)isPremiumUser { return SGPremiumEnabled() ? YES : %orig; }
%end
EOF

echo "== wrote SGPremium.h and SGPremium.x"

if [[ -f tweak/Sources/Core/SGPremium.x ]]; then
  echo "== SGPremium.x present under tweak/Sources/Core"
else
  echo "!! SGPremium.x missing"
  exit 1
fi

echo "== next: make -C tweak package"
