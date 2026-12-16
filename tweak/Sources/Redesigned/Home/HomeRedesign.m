// Home redesign: the new Home layer over the decluttered feed (SGRKeyHomeRedesign, on until switched
// off; off, Home is as it was before it). A greeting where the tab's name was (HomeHeader.x draws it,
// the avatar beside it still opens Spotify's side drawer), a symbol before each shelf's heading and
// Spotify's own Show all in the accent (HomeHeadings.x), a tinted panel behind each shelf in its first
// cover's color, and the cards staggering in with a press spring (HomeCards.x). Top picks already draws
// its shelf large above the shortcuts (HomeTopPicks.x); Cards from can name Recents for it. Everything
// here is the Kit's: SGRFont (so the chosen font and text size apply), SGRAccent, SGRHomeTintForCover
// over Kit/SGRPalette, and SGRMotionPress, which is instant under Reduce Motion.
//
// Threading: main thread only.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Home.h"

NSString *SGRHomeGreeting(void) {
    NSInteger hour = [NSCalendar.currentCalendar component:NSCalendarUnitHour fromDate:NSDate.date];
    if (hour >= 5 && hour < 12) return @"Good morning";
    if (hour >= 12 && hour < 18) return @"Good afternoon";
    return @"Good evening";
}

// A shelf's symbol, from what its heading says (HomeShelves.m): the kinds Home is known to send, and a
// plain note for any other, so a new shelf still gets one. Also the Shelves rows' icon tiles
// (HomeSettings.m).
NSString *SGRHomeShelfSymbol(NSString *identity) {
    NSString *name = identity.lowercaseString ?: @"";
    if ([name containsString:@"recent"]) return @"clock.arrow.circlepath";
    if ([name containsString:@"jump back"]) return @"arrow.counterclockwise";
    if ([name containsString:@"your playlist"] || [name containsString:@"your top"]) return @"music.note.list";
    if ([name containsString:@"new release"] || [name containsString:@"new music"]) return @"sparkles";
    if ([name containsString:@"made for"]) return @"heart.fill";
    if ([name containsString:@"more like"] || [name containsString:@"for fans of"] || [name containsString:@"similar"]) return @"person.crop.circle";
    if ([name containsString:@"mix"]) return @"shuffle";
    if ([name containsString:@"chart"] || [name containsString:@"top 50"] || [name containsString:@"top songs"]) return @"chart.bar.fill";
    if ([name containsString:@"podcast"] || [name containsString:@"episode"]) return @"mic.fill";
    if ([name containsString:@"discover"] || [name containsString:@"recommend"]) return @"safari.fill";
    if ([name containsString:@"genre"] || [name containsString:@"mood"]) return @"square.grid.2x2.fill";
    if ([name containsString:@"artist"]) return @"music.mic";
    return @"music.note";
}

#pragma mark - a shelf's heading

static char kIconKey, kIconHoldKey, kIconConstraintsKey, kPanelKey, kPanelImageKey, kPanelIdentityKey;

// The label the icon's constraints were built against, weakly: an ASSIGN associated
// object dangles when Spotify's label goes, and a new label at the same address
// would then compare equal and keep the old label's constraints.
@interface SGRHomeWeakLabelBox : NSObject
@property (nonatomic, weak) UILabel *value;
@end
@implementation SGRHomeWeakLabelBox
@end

// The icon before the title, held on Spotify's label the way the Kit's title is (HomeHeadings.x);
// returns how far the title moves over for it.
static CGFloat headingIcon(UIView *button, UILabel *theirs, NSString *identity) {
    if (!button || !theirs) return 0;
    UIImageView *icon = objc_getAssociatedObject(button, &kIconKey);
    if (!icon) {
        icon = [UIImageView new];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.userInteractionEnabled = NO;
        icon.accessibilityElementsHidden = YES;
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        objc_setAssociatedObject(button, &kIconKey, icon, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (icon.superview != button) [button addSubview:icon];
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
    UIImage *image = [UIImage systemImageNamed:SGRHomeShelfSymbol(identity) withConfiguration:config];
    if (icon.image != image) icon.image = image;
    icon.tintColor = SGRAccent();
    SGRHomeWeakLabelBox *hold = objc_getAssociatedObject(button, &kIconHoldKey);
    if (!hold) {
        hold = [SGRHomeWeakLabelBox new];
        objc_setAssociatedObject(button, &kIconHoldKey, hold, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (hold.value != theirs) {
        hold.value = theirs;
        NSArray<NSLayoutConstraint *> *old = objc_getAssociatedObject(button, &kIconConstraintsKey);
        if (old) [NSLayoutConstraint deactivateConstraints:old];
        NSArray<NSLayoutConstraint *> *constraints = @[
            [icon.leadingAnchor constraintEqualToAnchor:theirs.leadingAnchor],
            [icon.centerYAnchor constraintEqualToAnchor:theirs.centerYAnchor],
            [icon.widthAnchor constraintEqualToConstant:22],
            [icon.heightAnchor constraintEqualToConstant:22],
        ];
        [NSLayoutConstraint activateConstraints:constraints];
        objc_setAssociatedObject(button, &kIconConstraintsKey, constraints, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return 28;
}

// Spotify's Show all, in the accent and semibold: its own words, so it stays in Spotify's language,
// and its own touch, so it opens what it always opened.
static void styleShowAll(UIView *showAll) {
    if (!showAll) return;
    UIFont *font = SGRFont(UIFontTextStyleFootnote, UIFontWeightSemibold, UIContentSizeCategoryLarge);
    SGForEachView(showAll, ^(UIView *v) {
        if (![v isKindOfClass:UILabel.class]) return;
        UILabel *label = (UILabel *)v;
        if (!label.text.length) return;
        label.textColor = SGRAccent();
        label.font = font;
    });
}

#pragma mark - a shelf's tinted panel

// The first cover a shelf shows, at card size.
static UIImage *firstCover(UIView *shelf) {
    __block UIImage *cover = nil;
    SGForEachView(shelf, ^(UIView *v) {
        if (cover || ![v isKindOfClass:UIImageView.class]) return;
        UIImageView *image = (UIImageView *)v;
        if (image.image && image.bounds.size.width >= 80) cover = image.image;
    });
    return cover;
}

// A rounded panel behind the shelf in its first cover's color, on the shelf's own background view so
// it stays put while the cards scroll over it. A shelf whose background view is Spotify's is left
// alone. Top picks keeps the page's color instead (HomeHeader.x).
static void tintShelf(UIView *heading, NSString *identity) {
    UIView *shelf = heading.superview;
    while (shelf && ![shelf isKindOfClass:UICollectionView.class]) shelf = shelf.superview;
    if (!shelf || SGRHomeInTopPicks(shelf)) return;
    UICollectionView *list = (UICollectionView *)shelf;
    UIView *panel = objc_getAssociatedObject(list, &kPanelKey);
    if (!panel) {
        if (list.backgroundView) return;
        UIView *holder = [UIView new];
        holder.userInteractionEnabled = NO;
        holder.accessibilityElementsHidden = YES;
        panel = [UIView new];
        panel.userInteractionEnabled = NO;
        panel.layer.cornerRadius = SGRRadiusCardValue();
        panel.layer.cornerCurve = kCACornerCurveContinuous;
        panel.translatesAutoresizingMaskIntoConstraints = NO;
        [holder addSubview:panel];
        [NSLayoutConstraint activateConstraints:@[
            [panel.leadingAnchor constraintEqualToAnchor:holder.leadingAnchor constant:8],
            [panel.trailingAnchor constraintEqualToAnchor:holder.trailingAnchor constant:-8],
            [panel.topAnchor constraintEqualToAnchor:holder.topAnchor constant:4],
            [panel.bottomAnchor constraintEqualToAnchor:holder.bottomAnchor constant:-4],
        ]];
        list.backgroundView = holder;
        objc_setAssociatedObject(list, &kPanelKey, panel, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // The same shelf again, already tinted: no walk of its cards on every heading pass. A reused shelf
    // names a different identity and is tinted again.
    if (panel.backgroundColor && [objc_getAssociatedObject(list, &kPanelIdentityKey) isEqualToString:identity]) return;
    UIImage *cover = firstCover(list);
    if (!cover || objc_getAssociatedObject(list, &kPanelImageKey) == cover) return;
    objc_setAssociatedObject(list, &kPanelImageKey, cover, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(list, &kPanelIdentityKey, identity, OBJC_ASSOCIATION_COPY_NONATOMIC);
    __weak UIView *weakPanel = panel;
    SGRHomeTintForCover(cover, ^(UIColor *color) {
        UIView *strong = weakPanel;
        if (!strong || !color) return;
        UIColor *tint = [color colorWithAlphaComponent:0.55];
        if ([strong.backgroundColor isEqual:tint]) return;
        SGRAnimate(SGRMotionFade, ^{ strong.backgroundColor = tint; }, nil);
    });
}

CGFloat SGRHomeRedesignHeading(UIView *button, UIView *heading, UILabel *theirs, UIView *showAll, NSString *identity) {
    styleShowAll(showAll);
    tintShelf(heading, identity);
    return headingIcon(button, theirs, identity);
}

#pragma mark - the cards

static char kPressKey, kStaggeredKey;

// The press spring: down a little under the finger, back on release, Spotify's own action untouched.
@interface SGRHomePress : NSObject
@end
@implementation SGRHomePress
- (void)down:(UIControl *)control {
    SGRAnimate(SGRMotionPress, ^{ control.transform = CGAffineTransformMakeScale(0.97, 0.97); }, nil);
}
- (void)up:(UIControl *)control {
    SGRAnimate(SGRMotionPress, ^{ control.transform = CGAffineTransformIdentity; }, nil);
}
@end

void SGRHomeRedesignCard(UIView *button) {
    if ([button isKindOfClass:UIControl.class] && !objc_getAssociatedObject(button, &kPressKey)) {
        static SGRHomePress *press;
        if (!press) press = [SGRHomePress new];
        UIControl *control = (UIControl *)button;
        [control addTarget:press action:@selector(down:) forControlEvents:UIControlEventTouchDown];
        [control addTarget:press action:@selector(up:)
          forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        objc_setAssociatedObject(button, &kPressKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // Stagger in once, left to right, the first time the card is on screen. A reused card has had its
    // turn; under Reduce Motion nothing moves.
    if (!button.window || SGRReduceMotion() || objc_getAssociatedObject(button, &kStaggeredKey)) return;
    objc_setAssociatedObject(button, &kStaggeredKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGFloat delay = MIN(0.3, MAX(0, button.frame.origin.x) / 160.0 * 0.04);
    button.alpha = 0;
    button.transform = CGAffineTransformMakeTranslation(0, 14);
    [UIView animateWithDuration:0.45 delay:delay usingSpringWithDamping:0.85 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         button.alpha = 1;
                         button.transform = CGAffineTransformIdentity;
                     } completion:nil];
}
