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

static char kCardKey, kBaseFontKey, kBusyKey;

static BOOL rowShaped(UIView *cell) {
    if (!SGRModMenuRowsOn() && SGRRowSizeScale() == 1) return NO;
    CGSize size = cell.bounds.size;
    if (size.width < 280 || size.height < 44 || size.height > 112 || !cell.window) return NO;
    // The mod's own menu rows are plain UITableViewCells wearing the grouped card already;
    // carding them again here put a per-row card inside contentView, which ends before the
    // accessory, so switches and chevrons floated outside it and the text scaled twice.
    if (SGIsModCell(cell)) return NO;
    NSString *name = NSStringFromClass(cell.class);
    if ([name hasPrefix:@"SG"] || [name containsString:@"TabBar"] ||
        [name containsString:@"NowPlaying"] || [name containsString:@"Lyrics"]) return NO;
    __block BOOL label = NO;
    SGForEachView(cell, ^(UIView *v) {
        if ([v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) label = YES;
    });
    return label;
}

static void styleRow(UIView *cell, UIView *content) {
    if ([objc_getAssociatedObject(cell, &kBusyKey) boolValue]) return;
    if (!rowShaped(cell)) {
        UIView *card = objc_getAssociatedObject(cell, &kCardKey);
        card.hidden = YES;
        // A reused cell that no longer reads as a row must not keep the playing
        // track's animated cover running on whatever it shows now.
        SGForEachView(content, ^(UIView *v) {
            if ([v isKindOfClass:UIImageView.class]) SGRStopAnimatedCover(v);
        });
        return;
    }
    objc_setAssociatedObject(cell, &kBusyKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CGFloat scale = SGRRowSizeScale();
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
        card.backgroundColor = [UIColor colorWithRed:0x1c / 255.0 green:0x1c / 255.0 blue:0x1e / 255.0
                                               alpha:SGRBackgroundOn() ? 0.82 : 1];
        card.layer.cornerRadius = SGRCornerRadius();
        CGRect frame = CGRectInset(cell.bounds, 12, 3);
        if (!CGRectEqualToRect(card.frame, frame)) card.frame = frame;
        cell.backgroundColor = UIColor.clearColor;
        content.backgroundColor = UIColor.clearColor;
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
            if (!coverView && size.width >= 30 && size.width <= 120 && fabs(size.width - size.height) < 4)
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
    SGForEachView(content, ^(UIView *v) {
        if ([v isKindOfClass:UILabel.class]) {
            UILabel *label = (UILabel *)v;
            if (!label.text.length || label.font.pointSize < 10 || label.font.pointSize > 22) return;
            NSNumber *base = objc_getAssociatedObject(label, &kBaseFontKey);
            if (!base) {
                // First sight: the size it stands at is the shipped size, unless a page styler
                // already scaled it this layout, which the row-size default would double. Rows
                // are styled once per layout either way; the base is kept from then on.
                base = @(label.font.pointSize);
                objc_setAssociatedObject(label, &kBaseFontKey, base, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            CGFloat want = base.doubleValue * SGRTextScale();
            if (fabs(label.font.pointSize - want) > 0.1)
                label.font = [label.font fontWithSize:want];
        } else if ([v isKindOfClass:UIImageView.class]) {
            CGSize size = v.bounds.size;
            if (size.width >= 30 && size.width <= 76 && fabs(size.width - size.height) < 4)
                SGRApplyRowCoverSize(v);
        }
    });
    // Scaled text in a fixed-height row: title and subtitle frames Spotify measured
    // for its own sizes collide once Row/Font size grow them (device, 2026-12-15:
    // artist text under the title). Stacked labels are re-seated: each frame grows
    // to its line height, the next starts below it, and if the pair still does not
    // fit the row both shrink together until it does. Frames only, in cell space.
    if (firstLabel && secondLabel && firstLabel.superview && secondLabel.superview) {
        CGRect first = [cell convertRect:firstLabel.bounds fromView:firstLabel];
        CGRect second = [cell convertRect:secondLabel.bounds fromView:secondLabel];
        if (fabs(CGRectGetMinX(first) - CGRectGetMinX(second)) < 24
            && CGRectGetMinY(second) > CGRectGetMinY(first) - 2) {
            CGFloat room = cell.bounds.size.height - 8;
            CGFloat need = ceil(firstLabel.font.lineHeight) + ceil(secondLabel.font.lineHeight);
            if (need > room && need > 0) {
                CGFloat shrink = room / need;
                firstLabel.font = [firstLabel.font fontWithSize:MAX(11, firstLabel.font.pointSize * shrink)];
                secondLabel.font = [secondLabel.font fontWithSize:MAX(10, secondLabel.font.pointSize * shrink)];
                need = ceil(firstLabel.font.lineHeight) + ceil(secondLabel.font.lineHeight);
            }
            CGFloat top = MAX(4, (cell.bounds.size.height - need) / 2);
            CGRect f1 = firstLabel.frame, f2 = secondLabel.frame;
            CGFloat dy1 = (top - CGRectGetMinY(first));
            CGFloat dy2 = (top + ceil(firstLabel.font.lineHeight) - CGRectGetMinY(second));
            f1.origin.y += dy1; f1.size.height = ceil(firstLabel.font.lineHeight);
            f2.origin.y += dy2; f2.size.height = ceil(secondLabel.font.lineHeight);
            if (!CGRectEqualToRect(firstLabel.frame, f1)) firstLabel.frame = f1;
            if (!CGRectEqualToRect(secondLabel.frame, f2)) secondLabel.frame = f2;
        }
    }
    objc_setAssociatedObject(cell, &kBusyKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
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
