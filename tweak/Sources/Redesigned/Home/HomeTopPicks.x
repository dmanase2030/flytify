// Home redesign, rebuilt lean (2026-12-16): Top picks no longer rewrites
// Home's layout. The old implementation wrapped every compositional layout
// provider, queried the layout and its data source from inside attribute
// hooks, swapped sections in layoutAttributesForElementsInRect:, and
// invalidated layout from cell measuring -- and Home still crashed scrolling
// after two rounds of hardening it. None of that is here: no hooks, no layout
// queries, no section swap, no invalidation. Spotify lays Home out; the
// wanted shelf's cards are styled in place (a rounded surface in the cover's
// color behind the card) by HomeCards.x calling SGRHomeStyleLargeCard on a
// card's own layout, signature-cached so an unchanged card is one comparison.
//
// The Top picks switch and Cards from keep their keys. Cards from names the
// shelf whose cards get the tinted surface; unset, the first shelf Home
// shows. A shelf is known by its heading (HomeShelves.m), read from the
// cached heading labels -- no feed-model reflection (HomeFeed.swift is gone
// with the swap it fed).
//
// Threading: main thread only.
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Home.h"

static char kSurfaceKey, kShownKey, kSigKey;

// Whether Top picks styling is on: the Home look and its own switch, read at
// launch like the rest of Home.
static BOOL topPicksOn(void) {
    static int state = -1;
    if (state < 0) state = (SGRHomeLook() && SGEnabled(SGRKeyHomeTopPicks)) ? 1 : 0;
    return state == 1;
}

// The shelf a card sits in: the nearest collection view above it. Bounded
// superview walk, no subtree search.
static UICollectionView *shelfOf(UIView *card) {
    for (UIView *v = card.superview; v; v = v.superview) {
        if ([v isKindOfClass:UICollectionView.class]) return (UICollectionView *)v;
    }
    return nil;
}

// The first shelf identity seen this launch, for Cards from unset.
static NSString *sg_firstShelf;

static BOOL cardWanted(UIView *card) {
    if (!topPicksOn()) return NO;
    UICollectionView *shelf = shelfOf(card);
    if (!shelf) return NO;
    NSString *identity = SGRHomeShelfIdentity(shelf);
    if (!identity) return NO;
    NSString *from = SGRHomeTopPicksFrom();
    if (from) return [identity isEqualToString:from];
    if (!sg_firstShelf) sg_firstShelf = [identity copy];
    return [identity isEqualToString:sg_firstShelf];
}

static void restore(UIView *card) {
    UIView *surface = objc_getAssociatedObject(card, &kSurfaceKey);
    if (!surface) return;
    [surface removeFromSuperview];
    objc_setAssociatedObject(card, &kSurfaceKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(card, &kShownKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(card, &kSigKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Styles a Top picks card in place: a rounded surface in the cover's color
// behind Spotify's own card, which keeps its size, labels and touch. NO (and
// any surface taken off) for a card outside the wanted shelf, so a reused
// card never wears the last shelf's tint.
BOOL SGRHomeStyleLargeCard(UIView *card) {
    if (!card || !isfinite(card.bounds.size.width) || !isfinite(card.bounds.size.height)
        || card.bounds.size.width < 80 || !cardWanted(card)) {
        restore(card);
        return NO;
    }
    UIView *holder = nil;
    for (UIView *sub in card.subviews) {
        if ([sub.accessibilityIdentifier isEqualToString:@"Encore.ImageView"]) { holder = sub; break; }
    }
    UIImageView *cover = nil;
    for (UIView *sub in holder.subviews) {
        if ([sub isKindOfClass:UIImageView.class]) { cover = (UIImageView *)sub; break; }
    }
    // Signature: size + cover identity. Unchanged, nothing below runs.
    NSString *sig = [NSString stringWithFormat:@"%.0fx%.0f:%p",
                     card.bounds.size.width, card.bounds.size.height, cover.image];
    if ([objc_getAssociatedObject(card, &kSigKey) isEqualToString:sig]
        && objc_getAssociatedObject(card, &kSurfaceKey)) return YES;
    objc_setAssociatedObject(card, &kSigKey, sig, OBJC_ASSOCIATION_COPY_NONATOMIC);

    UIView *surface = objc_getAssociatedObject(card, &kSurfaceKey);
    if (!surface) {
        surface = [UIView new];
        surface.userInteractionEnabled = NO;
        surface.accessibilityElementsHidden = YES;
        surface.backgroundColor = SGRElevated(UIColor.blackColor);
        objc_setAssociatedObject(card, &kSurfaceKey, surface, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (surface.superview != card) [card insertSubview:surface atIndex:0];
    surface.layer.cornerRadius = SGRRadiusCardValue();
    surface.layer.cornerCurve = kCACornerCurveContinuous;
    if (!CGRectEqualToRect(surface.frame, card.bounds)) surface.frame = card.bounds;

    if (!SGEnabled(SGRKeyHomeTopPicksColour) || !cover.image) {
        UIColor *plain = SGRElevated(UIColor.blackColor);
        if (![surface.backgroundColor isEqual:plain]) surface.backgroundColor = plain;
        return YES;
    }
    if (objc_getAssociatedObject(card, &kShownKey) == cover.image) return YES;
    objc_setAssociatedObject(card, &kShownKey, cover.image, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UIView *weakCard = card;
    UIImage *image = cover.image;
    SGRHomeTintForCover(image, ^(UIColor *color) {
        UIView *strong = weakCard;
        // A card reused for another cover has asked for that one since.
        if (!strong || !color || objc_getAssociatedObject(strong, &kShownKey) != image) return;
        UIView *now = objc_getAssociatedObject(strong, &kSurfaceKey);
        if (now && ![now.backgroundColor isEqual:color]) now.backgroundColor = color;
    });
    return YES;
}

// The large shelf and its hidden heading are gone with the layout swap:
// every shelf keeps its heading and its Show all.
BOOL SGRHomeInTopPicks(UIView *view) {
    return NO;
}

UIControl *SGRHomeTopPicksShowAll(NSString **title) {
    if (title) *title = nil;
    return nil;
}

SGModRow *SGRHomeTopPicksRow(void) {
    return SGWithSymbol(SGSwitchRow(@"Top picks",
        @"The first shelf's cards on a surface in their covers' colors, in place",
        SGRKeyHomeTopPicks), @"rectangle.stack");
}
