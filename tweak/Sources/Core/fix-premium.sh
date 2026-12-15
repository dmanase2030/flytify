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
#import "SGPremium.h"

static NSString * const kSGPremiumKey = @"SGPremiumEnabled";
static BOOL g_premiumEnabled = YES;

static void SGLog(NSString *msg) {
    NSLog(@"[FlytifyPremium] %@", msg);
}

%ctor {
    id v = [[NSUserDefaults standardUserDefaults] objectForKey:kSGPremiumKey];
    if (v != nil) g_premiumEnabled = [v boolValue];
}

BOOL SGPremiumEnabled(void) { return g_premiumEnabled; }

void SGPremiumSetEnabled(BOOL e) {
    g_premiumEnabled = e;
    [[NSUserDefaults standardUserDefaults] setBool:e forKey:kSGPremiumKey];
}

// ─── layer 1: product state (confirmed targets) ───────────
%hook SPTPremiumService
- (BOOL)isPremium { return SGPremiumEnabled() ? YES : %orig; }
%end

%hook SPTCoreProductState
- (BOOL)isPremium { return SGPremiumEnabled() ? YES : %orig; }
%end

// ─── layer 2: network payload rewrite (confirmed) ────────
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

// ─── layer 3: kill upsell / paywall controllers ──────────
static BOOL SGPremiumIsUpsellVC(UIViewController *vc) {
    if (!vc) return NO;
    NSString *n = NSStringFromClass([vc class]);
    return [n localizedCaseInsensitiveContainsString:@"Premium"] ||
           [n localizedCaseInsensitiveContainsString:@"Upsell"]  ||
           [n localizedCaseInsensitiveContainsString:@"FreeTier"] ||
           [n localizedCaseInsensitiveContainsString:@"Paywall"];
}

%hook PopUpPresentableContainer
- (void)presentViewController:(UIViewController *)vc
                     animated:(BOOL)animated
                   completion:(void (^)(void))completion {
    if (SGPremiumEnabled() && SGPremiumIsUpsellVC(vc)) return;
    %orig;
}
%end

%hook SPTPopupManager
- (void)presentPopup:(id)popup {
    if (!SGPremiumEnabled()) return %orig;
    NSString *n = NSStringFromClass([popup class]);
    if ([n localizedCaseInsensitiveContainsString:@"Premium"] ||
        [n localizedCaseInsensitiveContainsString:@"Upsell"]) return;
    %orig;
}
%end

// ─── layer 4: on-demand / skip gate (corrected) ──────────
%hook SPTAppRemoteUserCapabilities
- (BOOL)canPlayOnDemand { return SGPremiumEnabled() ? YES : %orig; }
%end

// Fallback for builds where SPTPlayerService exposes a premium flag
%hook SPTPlayerService
- (BOOL)isPremiumUser { return SGPremiumEnabled() ? YES : %orig; }
%end
EOF

echo "== wrote SGPremium.h and SGPremium.x"

# ─── verify the file is under Sources and Makefile will pick it up ───
if [[ -f tweak/Sources/Core/SGPremium.x ]]; then
  echo "== SGPremium.x is under tweak/Sources -> Theos will auto-discover it"
else
  echo "!! SGPremium.x not found in tweak/Sources/Core"
  exit 1
fi

# ─── optional: show Makefile source discovery line ───────
if [[ -f tweak/Makefile ]]; then
  grep -nE 'Sources|wildcard|\.x' tweak/Makefile || true
fi

echo "== next: run 'make -C tweak package', rebuild IPA, reinstall, log in free"
