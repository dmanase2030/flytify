// Home redesign, rebuilt lean (2026-12-16): every card Home keeps is the
// same Encore button, told apart where it lays out:
//   id=Shortcut.Card.Home    a shortcut tile (HomeTiles.m)
//   id=Components.UI.HomeCard a shelf card, cover cut at the cover radius
//   in the DJ view            the DJ card, transcript and Beta badge calmed
//
// What the rebuild took out, because Home still crashed scrolling: the
// global UILabel setText:/setAttributedText: hooks (every label in the app
// walked its superviews to mark a card dirty), the SPTEncoreLabel
// didMoveToWindow hook, settle()'s layoutIfNeeded inside layoutSubviews, and
// artwork upgrading synchronously from layout. Styling is signature-cached
// (identifier + size + cover identity): an unchanged card on a scroll layout
// pass is one string compare, and a changed one restyles once. Artwork
// upgrade is deferred one runloop turn and coalesced per image view, never
// kicked from inside layout.
//
// The one narrow hook kept besides the button's own layout is the tile
// playing indicator's setHidden:, so a tile re-lays out when its indicator
// comes or goes. Everything installs only with Redesigned UI and the Home
// redesign switch on; off, Home is stock and none of this runs.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Home.h"

static const CGFloat kCoverMinWidth = 80;
static char kSigKey, kUpgradeKey;

static void roundCorners(UIView *view, CGFloat radius) {
    CALayer *layer = view.layer;
    if (layer.cornerRadius != radius) layer.cornerRadius = radius;
    if (layer.cornerCurve != kCACornerCurveContinuous) layer.cornerCurve = kCACornerCurveContinuous;
}

// The card's cover holder and image view, direct subviews only: no subtree
// walk on a scroll pass.
static UIImageView *coverIn(UIView *card, UIView **holderOut) {
    for (UIView *sub in card.subviews) {
        if (![sub.accessibilityIdentifier isEqualToString:@"Encore.ImageView"]) continue;
        if (holderOut) *holderOut = sub;
        for (UIView *inner in sub.subviews) {
            if ([inner isKindOfClass:UIImageView.class]) return (UIImageView *)inner;
        }
        return nil;
    }
    return nil;
}

// Deferred, coalesced artwork upgrade: one pending ask per image view, run
// after the layout pass that asked, and only if the view still shows the
// same image in the same card.
static void upgradeLater(UIImageView *cover) {
    if (!cover || objc_getAssociatedObject(cover, &kUpgradeKey)) return;
    objc_setAssociatedObject(cover, &kUpgradeKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIImageView *weakCover = cover;
    UIImage *image = cover.image;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIImageView *strong = weakCover;
        if (!strong) return;
        objc_setAssociatedObject(strong, &kUpgradeKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (strong.window && strong.image == image) SGRUpgradeArtworkInPlace(strong);
    });
}

static void roundCover(UIView *card) {
    UIView *holder = nil;
    UIImageView *cover = coverIn(card, &holder);
    if (!cover || holder.bounds.size.width < kCoverMinWidth) return;
    SGRApplyCoverStyle(cover, SGRRadiusCoverValue());
    upgradeLater(cover);
}

// The DJ transcript and Beta badge, calmed once per signature (the caller
// signature-caches): direct subviews only, alpha not hidden (stacks crash on
// hidden, AGENTS.md), labels suppressed so they stay gone.
static void calmDJ(UIView *card) {
    for (UIView *sub in card.subviews) {
        NSString *name = NSStringFromClass(sub.class);
        if (![name containsString:@"TranscriptView"] && ![name containsString:@"BetaBadge"]) continue;
        if (sub.alpha != 0) sub.alpha = 0;
        sub.accessibilityElementsHidden = YES;
        SGForEachView(sub, ^(UIView *v) {
            if ([v isKindOfClass:UILabel.class]) SGRSuppress(v);
        });
    }
}

static _Thread_local BOOL sg_stylingCard;
static void style(UIView *button) {
    if (sg_stylingCard) return;
    NSString *identifier = button.accessibilityIdentifier;
    BOOL tile = [identifier isEqualToString:@"Shortcut.Card.Home"];
    BOOL card = [identifier isEqualToString:@"Components.UI.HomeCard"];
    static Class dj;
    if (!dj) dj = NSClassFromString(@"_TtC30Discovery_MediumDensityCardKit9DJMDCView");
    BOOL djCard = !tile && !card && dj && [button.superview isKindOfClass:dj];
    if (!tile && !card && !djCard) {
        // Reused for something else: whatever a tile wore comes off.
        SGRHomeUnstyleTile(button);
        objc_setAssociatedObject(button, &kSigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!isfinite(button.bounds.size.width) || !isfinite(button.bounds.size.height)) return;
    UIImageView *cover = coverIn(button, NULL);
    NSString *sig = [NSString stringWithFormat:@"%@:%.0fx%.0f:%p",
                     identifier ?: @"dj", button.bounds.size.width,
                     button.bounds.size.height, cover.image];
    if ([objc_getAssociatedObject(button, &kSigKey) isEqualToString:sig]) return;
    objc_setAssociatedObject(button, &kSigKey, sig, OBJC_ASSOCIATION_COPY_NONATOMIC);

    sg_stylingCard = YES;
    @try {
        if (tile) {
            SGRHomeStyleLargeCard(button);
            CGFloat radius = SGRHomeLook() ? SGRHomeTileRadiusValue() : SGRRadiusCoverValue();
            roundCorners(button, radius);
            if (button.superview.layer.cornerRadius > 0) roundCorners(button.superview, radius);
            SGRHomeStyleTile(button);
        } else if (card) {
            SGRHomeUnstyleTile(button);
            if (!SGRHomeStyleLargeCard(button)) roundCover(button);
        } else {
            roundCorners(button, SGRRadiusCardValue());
            calmDJ(button);
        }
        if (SGRHomeRedesign()) SGRHomeRedesignCard(button);
    } @catch (NSException *exception) {
        SGLog(@"redesign home: card styling skipped (%@)", exception.name);
    } @finally {
        sg_stylingCard = NO;
    }
}

%hook _TtC19LegacyUI_ECMCoreKit31InteractableLayoutBackingButton
- (void)layoutSubviews {
    %orig;
    style((UIView *)self);
}
%end

// Spotify's playing-indicator bars on the tile stay hidden (removed at Dieu's
// word, 2026-12-29, with the track rows' equalizer bars). When Spotify tries
// to show them, the tile's pass is asked for again so HomeTiles.m re-seats
// the title without them. Bounded superview walk, this class only.
%group SGRHomeLook
%hook _TtC11Home_ECMKit36ShortcutCardHomePlayingIndicatorView
- (void)layoutSubviews {
    %orig;
    ((UIView *)self).hidden = YES;
}
- (void)setHidden:(BOOL)hidden {
    (void)hidden;
    BOOL was = ((UIView *)self).hidden;
    %orig(YES);
    if (was) return;
    static Class backing;
    if (!backing) backing = NSClassFromString(@"_TtC19LegacyUI_ECMCoreKit31InteractableLayoutBackingButton");
    UIView *button = ((UIView *)self).superview;
    for (NSUInteger depth = 0; button && depth < 8 && ![button isKindOfClass:backing]; depth++)
        button = button.superview;
    if ([button isKindOfClass:backing]) {
        // The signature must not skip the pass that re-seats the indicator.
        objc_setAssociatedObject(button, &kSigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [button setNeedsLayout];
    }
}
%end
%end

%ctor {
    if (!SGRedesignedUI() || !SGRHomeRedesign()) return;
    %init;
    SGRequireClasses(@[
        @"_TtC19LegacyUI_ECMCoreKit31InteractableLayoutBackingButton",
        @"_TtC30Discovery_MediumDensityCardKit9DJMDCView",
    ]);
    if (!SGRHomeLook()) return;
    %init(SGRHomeLook);
    SGRequireClasses(@[@"_TtC11Home_ECMKit36ShortcutCardHomePlayingIndicatorView"]);
}
