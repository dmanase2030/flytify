// Mod menu rows: every list row in the redesign wears the Mod Settings menus' grouped card look --
// a flat #1c1c1e card with the corner-radius setting's corners, inset from the page edges, the
// cover as a rounded tile, title over gray subtitle -- and the Row size setting scales cover,
// text and padding together. One pass over row-shaped cells (Home shelves' list rows, Search
// results and recents, Library, Album/Playlist/Artist tracks and Popular, Queue, Liked Songs,
// podcast and episode rows, profile and follower lists, context menu rows), rather than a
// painter per page: a cell 44 to 112pt tall and a page wide, holding a label, is a row. Grid
// cards, headers, the player, lyrics and the mod's own pages are not rows by that measure and
// keep their own look. Off (Appearance) restores Spotify's plain rows: the card hides and text
// and covers return to their shipped sizes. Paint only; every tap stays Spotify's.
#import "Core/SGCore.h"
#import "SGRKit.h"
#import "SGRBackground.h"
#import "SGRAnimatedCover.h"
#import "Settings/SGPageStyle.h"

static char kCardKey, kBaseFontKey, kBusyKey, kWasRowKey;

static BOOL rowShaped(UIView *cell) {
    if (!SGRModMenuRowsOn() && SGRRowSizeScale() == 1) return NO;
    CGSize size = cell.bounds.size;
    // NaN fails every comparison below and would read as row-shaped; a non-finite
    // bounds is a broken layout, not a row.
    if (!isfinite(size.width) || !isfinite(size.height)) return NO;
    if (size.width < 280 || size.height < 44 || size.height > 112 || !cell.window) return NO;
    // The mod's own menu rows are plain UITableViewCells wearing the grouped card already;
    // carding them again here put a per-row card inside contentView, which ends before the
    // accessory, so switches and chevrons floated outside it and the text scaled twice.
    if (SGIsModCell(cell)) return NO;
    // Home's section cells are containers (a shelf, the shortcuts grid, a
    // heading), not rows -- the short ones (shortcuts, heading-only) pass
    // the height test and were carded, font-scaled and artwork-hunted as
    // rows, fighting Home's own styling on every scroll layout. Their
    // content view's class names the section; one string check, no walk.
    if ([cell isKindOfClass:UICollectionViewCell.class]
        && [NSStringFromClass(object_getClass(((UICollectionViewCell *)cell).contentView))
               containsString:@"Home_EvoPageImpl13HomeStructure"]) return NO;
    NSString *name = NSStringFromClass(cell.class);
    if ([name hasPrefix:@"SG"] || [name containsString:@"TabBar"] ||
        [name containsString:@"NowPlaying"] || [name containsString:@"Lyrics"]) return NO;
    __block BOOL label = NO;
    SGForEachView(cell, ^(UIView *v) {
        if ([v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) label = YES;
    });
    return label;
}

// The shipped size a label was first seen at, captured once. Eligibility is judged on
// that base, not the size currently standing: a label we scaled past 22 (or shrank
// under 10 to fit) must still be ours to scale back when the setting or row height
// changes, instead of freezing at whatever size it last wore. 0 when the label was
// never eligible -- first seen outside 10-22, so not row text we scale.
static CGFloat baseFontSize(UILabel *label) {
    NSNumber *base = objc_getAssociatedObject(label, &kBaseFontKey);
    if (base) return base.doubleValue;
    CGFloat size = label.font.pointSize;
    if (!isfinite(size) || size < 10 || size > 22) return 0;
    // First sight: the size it stands at is the shipped size, unless a page styler
    // already scaled it this layout, which the row-size default would double. Rows
    // are styled once per layout either way; the base is kept from then on.
    objc_setAssociatedObject(label, &kBaseFontKey, @(size), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return size;
}

static void styleRow(UIView *cell, UIView *content) {
    // No breadcrumb here: this runs for every cell layout while scrolling, and the
    // breadcrumb's dedupe only remembers the last hook, so any interleaved checkpoint
    // (a track change) turned the next row into a defaults synchronize mid-scroll.
    // The scroll checkpoints (TabBarMinimize, HomeHeader, sticky) name the scroll.
    if (!cell || !content) return;
    if ([objc_getAssociatedObject(cell, &kBusyKey) boolValue]) return;
    objc_setAssociatedObject(cell, &kBusyKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    @try {
    if (!rowShaped(cell)) {
        UIView *card = objc_getAssociatedObject(cell, &kCardKey);
        card.hidden = YES;
        // Only a cell that once read as a row needs the cleanup below. Home's
        // section cells are page-wide and hundreds of points tall -- never
        // rows -- yet every layout of one walked its whole subtree (every
        // shelf card) collecting image views, stopped their animated covers
        // and cleared their artwork state, defeating the upgrade latch so the
        // next layout fetched again. That walk on every scroll layout is
        // main-thread cost exactly where Home scrolls, and the refetch loop
        // is memory churn behind it.
        if (!objc_getAssociatedObject(cell, &kWasRowKey)) return;
        // A reused cell that no longer reads as a row must not keep the playing
        // track's animated cover running on whatever it shows now, nor an artwork
        // upgrade in flight for its old picture. Collected first, stopped after the
        // walk: stopping removes the overlay from the hierarchy being enumerated.
        NSMutableArray<UIImageView *> *imageViews = [NSMutableArray array];
        SGForEachView(content, ^(UIView *v) {
            if ([v isKindOfClass:UIImageView.class]) [imageViews addObject:(UIImageView *)v];
        });
        for (UIImageView *imageView in imageViews) {
            SGRStopAnimatedCover(imageView);
            SGRArtworkClearState(imageView);
        }
        // Cleanup done once: a cell that stays non-row must not walk its
        // subtree on every later layout (the permanent kWasRow hole).
        objc_setAssociatedObject(cell, &kWasRowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    objc_setAssociatedObject(cell, &kWasRowKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (SGRModMenuRowsOn()) {
        UIView *card = objc_getAssociatedObject(cell, &kCardKey);
        if (!card) {
            card = [UIView new];
            card.userInteractionEnabled = NO;
            card.layer.cornerCurve = kCACornerCurveContinuous;
            objc_setAssociatedObject(cell, &kCardKey, card, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        // In the cell, not its contentView: contentView ends before the accessory view,
        // so a card in there stops short of the switch, chevron or value beside the text.
        if (card.superview != cell) [cell insertSubview:card atIndex:0];
        card.hidden = NO;
        // Slightly translucent over a chosen background, so it shows through the rows.
        UIColor *cardColor = [UIColor colorWithRed:0x1c / 255.0 green:0x1c / 255.0 blue:0x1e / 255.0
                                             alpha:SGRBackgroundOn() ? 0.82 : 1];
        if (![card.backgroundColor isEqual:cardColor]) card.backgroundColor = cardColor;
        CGFloat corner = SGRCornerRadius();
        if (isfinite(corner) && card.layer.cornerRadius != corner) card.layer.cornerRadius = corner;
        CGRect frame = CGRectInset(cell.bounds, 12, 3);
        if (!CGRectEqualToRect(card.frame, frame)) card.frame = frame;
        if (cell.backgroundColor != UIColor.clearColor) cell.backgroundColor = UIColor.clearColor;
        if (content.backgroundColor != UIColor.clearColor) content.backgroundColor = UIColor.clearColor;
    } else {
        UIView *card = objc_getAssociatedObject(cell, &kCardKey);
        card.hidden = YES;
    }
    __block UILabel *firstLabel = nil, *secondLabel = nil;
    __block UIView *coverView = nil;
    SGForEachView(content, ^(UIView *v) {
        if ([v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) {
            if (!firstLabel) firstLabel = (UILabel *)v;
            else if (!secondLabel) secondLabel = (UILabel *)v;
        } else if ([v isKindOfClass:UIImageView.class]) {
            CGSize size = v.bounds.size;
            if (!coverView && isfinite(size.width) && isfinite(size.height)
                && size.width >= 30 && size.width <= 120 && fabs(size.width - size.height) < 4)
                coverView = v;
        }
    });
    if (coverView) {
        // The row's own cover at the size it is drawn: Spotify loaded a thumbnail for
        // its shipped size, Row/Cover size drew it larger, and nothing upgraded it --
        // the soft cover in Library lists and track rows. In place, every layout, so
        // a small image set again on reuse is upgraded again.
        if ([coverView isKindOfClass:UIImageView.class])
            SGRUpgradeArtworkInPlace((UIImageView *)coverView);
        SGRApplyCoverStyle(coverView, SGRRadiusThumbValue());
    }
    if (coverView && firstLabel) {
        BOOL paused = NO;
        if (SGRRowIsPlaying(firstLabel.text, secondLabel.text, &paused)) SGRAnimateCover(coverView);
        else SGRStopAnimatedCover(coverView);
    }
    // Final label sizes, decided once for this pass before any font is touched.
    // Scaled text in a fixed-height row: title and subtitle Spotify measured for its
    // own sizes collide once Row/Font size grow them (device, 2026-12-15: artist text
    // under the title), so a stacked pair that does not fit shrinks together until it
    // does. Computing that shrink here, from the sizes the pair is about to wear, is
    // what keeps layout stable: the old order -- scale up in the font loop, shrink
    // back in the reseat below -- oscillated between the two sizes on every pass,
    // each change scheduling the next layout.
    CGFloat textScale = SGRTextScale();
    if (!isfinite(textScale) || textScale <= 0) textScale = 1;
    BOOL stacked = NO;
    CGFloat finalFirst = 0, finalSecond = 0;
    CGRect firstRect = CGRectZero, secondRect = CGRectZero;
    if (firstLabel && secondLabel && firstLabel.superview && secondLabel.superview) {
        firstRect = [cell convertRect:firstLabel.bounds fromView:firstLabel];
        secondRect = [cell convertRect:secondLabel.bounds fromView:secondLabel];
        if (isfinite(firstRect.origin.x) && isfinite(firstRect.origin.y)
            && isfinite(secondRect.origin.x) && isfinite(secondRect.origin.y)
            && fabs(CGRectGetMinX(firstRect) - CGRectGetMinX(secondRect)) < 24
            && CGRectGetMinY(secondRect) > CGRectGetMinY(firstRect) - 2) {
            stacked = YES;
            CGFloat baseFirst = baseFontSize(firstLabel);
            CGFloat baseSecond = baseFontSize(secondLabel);
            CGFloat wantFirst = baseFirst > 0 ? baseFirst * textScale : firstLabel.font.pointSize;
            CGFloat wantSecond = baseSecond > 0 ? baseSecond * textScale : secondLabel.font.pointSize;
            if (isfinite(wantFirst) && isfinite(wantSecond) && wantFirst > 0 && wantSecond > 0
                && firstLabel.font.pointSize > 0 && secondLabel.font.pointSize > 0) {
                // Line heights at the wanted sizes, scaled from the fonts' own metrics.
                CGFloat need = ceil(firstLabel.font.lineHeight * wantFirst / firstLabel.font.pointSize)
                             + ceil(secondLabel.font.lineHeight * wantSecond / secondLabel.font.pointSize);
                CGFloat room = cell.bounds.size.height - 8;
                if (isfinite(need) && isfinite(room) && room > 0 && need > room) {
                    CGFloat shrink = room / need;
                    finalFirst = MAX(11, wantFirst * shrink);
                    finalSecond = MAX(10, wantSecond * shrink);
                } else {
                    finalFirst = wantFirst;
                    finalSecond = wantSecond;
                }
            }
        }
    }
    SGForEachView(content, ^(UIView *v) {
        if ([v isKindOfClass:UILabel.class]) {
            UILabel *label = (UILabel *)v;
            if (!label.text.length) return;
            CGFloat want;
            if (label == firstLabel && finalFirst > 0) want = finalFirst;
            else if (label == secondLabel && finalSecond > 0) want = finalSecond;
            else {
                CGFloat base = baseFontSize(label);
                if (base <= 0) return;
                want = base * textScale;
            }
            if (isfinite(want) && want > 0 && fabs(label.font.pointSize - want) > 0.1)
                label.font = [label.font fontWithSize:want];
        } else if ([v isKindOfClass:UIImageView.class]) {
            CGSize size = v.bounds.size;
            if (isfinite(size.width) && isfinite(size.height)
                && size.width >= 30 && size.width <= 76 && fabs(size.width - size.height) < 4)
                SGRApplyRowCoverSize(v);
        }
    });
    // Re-seat the stacked pair's frames around the final fonts: each frame grows to
    // its line height, the next starts below it, the pair centered in the row.
    // Frames only, in cell space -- and only where the label is frame-managed: a
    // constraint-managed label's frame is Auto Layout's to set, and writing it here
    // just schedules the layout that undoes it, forever.
    if (stacked) {
        CGFloat need = ceil(firstLabel.font.lineHeight) + ceil(secondLabel.font.lineHeight);
        CGFloat height = cell.bounds.size.height;
        if (isfinite(need) && need > 0 && isfinite(height) && height > 0) {
            CGFloat top = MAX(4, (height - need) / 2);
            if (firstLabel.translatesAutoresizingMaskIntoConstraints) {
                CGRect f1 = firstLabel.frame;
                f1.origin.y += top - CGRectGetMinY(firstRect);
                f1.size.height = ceil(firstLabel.font.lineHeight);
                if (isfinite(f1.origin.y) && !CGRectEqualToRect(firstLabel.frame, f1))
                    firstLabel.frame = f1;
            }
            if (secondLabel.translatesAutoresizingMaskIntoConstraints) {
                CGRect f2 = secondLabel.frame;
                f2.origin.y += top + ceil(firstLabel.font.lineHeight) - CGRectGetMinY(secondRect);
                f2.size.height = ceil(secondLabel.font.lineHeight);
                if (isfinite(f2.origin.y) && !CGRectEqualToRect(secondLabel.frame, f2))
                    secondLabel.frame = f2;
            }
        }
    }
    } @finally {
        // Cleared however the pass ends -- an exception mid-style must not leave the
        // cell busy (and unstyled) for the rest of its life.
        objc_setAssociatedObject(cell, &kBusyKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void highlightRow(UIView *cell, BOOL highlighted) {
    UIView *card = objc_getAssociatedObject(cell, &kCardKey);
    if (!card || card.hidden) return;
    card.backgroundColor = highlighted ? [SGRAccent() colorWithAlphaComponent:0.22]
        : [UIColor colorWithRed:0x1c / 255.0 green:0x1c / 255.0 blue:0x1e / 255.0
                           alpha:SGRBackgroundOn() ? 0.82 : 1];
}

%hook UICollectionViewCell
- (void)layoutSubviews {
    %orig;
    if (SGRedesignedUI()) styleRow(self, self.contentView);
}
- (void)setHighlighted:(BOOL)highlighted {
    %orig;
    if (SGRedesignedUI()) highlightRow(self, highlighted);
}
%end

%hook UITableViewCell
- (void)layoutSubviews {
    %orig;
    if (SGRedesignedUI()) styleRow(self, self.contentView);
}
- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    %orig;
    if (SGRedesignedUI()) highlightRow(self, highlighted);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
}
