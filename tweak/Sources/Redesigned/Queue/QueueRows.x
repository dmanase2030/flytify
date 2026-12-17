// The queue sheet's rows the redesign's way (Queue.h says what and why): each row on a glass card, its
// cover at the Kit's thumbnail radius, the playing track's title in the accent with the equalizer bars
// beside its title (Kit/SGRPageChrome, still under Reduce Motion and while paused), and a drag handle drawn
// at the trailing edge where Spotify's own reorder grip sits, so the handle reads at a glance. The handle
// is paint only and takes no touches: the drag under it stays Spotify's, as do the row's tap, its swipe
// to remove and any Clear queue control, which is only given the redesign's colors where Spotify already
// shows one -- no control is added, so nothing here can be tapped into a dead end. Type is left at
// Spotify's sizes, so the chosen font (Minecraft by default) reaches the rows through Shared/Fonts, and
// the soft top edge is Kit/SGREdgeEffect.x's, untouched, so the Top edge setting holds here too.
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Settings/SGPageStyle.h"
#import "Queue.h"

static const CGFloat kCardInset = 12;
static const CGFloat kCardRadius = 14;

static char kCardKey, kHandleKey, kDecorKey, kContextKey;

static void logOnce(NSString *what) {
    static NSMutableSet<NSString *> *logged;
    if (!logged) logged = [NSMutableSet set];
    if ([logged containsObject:what]) return;
    [logged addObject:what];
    SGLog(@"redesign queue: %@", what);
}

#pragma mark - is this the queue

static UIView *listOf(UIView *cell) {
    for (UIView *v = cell.superview; v; v = v.superview) {
        if ([v isKindOfClass:UICollectionView.class] || [v isKindOfClass:UITableView.class]) return v;
    }
    return nil;
}

static BOOL namesQueue(NSString *text) {
    return text.length && [text localizedCaseInsensitiveContainsString:@"queue"];
}

static BOOL queueContext(UIView *cell) {
    UIView *list = listOf(cell);
    NSNumber *cached = list ? objc_getAssociatedObject(list, &kContextKey) : nil;
    if (cached) return cached.boolValue;
    BOOL sawQueue = NO, excluded = NO;
    for (UIView *v = cell; v && ![v isKindOfClass:UIWindow.class]; v = v.superview) {
        NSString *name = NSStringFromClass(v.class);
        NSString *identifier = v.accessibilityIdentifier;
        if ([name containsString:@"ContextMenu"] || [name containsString:@"YourLibrary"]
            || [identifier containsString:@"YourLibrary"] || [name containsString:@"SGMod"]
            || [name containsString:@"SGPage"] || [identifier isEqualToString:@"creator-page"]
            || [name isEqualToString:@"SGRQueuePanel"]
            || [identifier hasPrefix:@"flytify.queuePanel"]) {
            excluded = YES;
        }
        if (namesQueue(name) || namesQueue(identifier)) sawQueue = YES;
    }
    BOOL context = sawQueue && !excluded;
    // Only an answer read in a window is kept: before that the sheet above the list may not be in yet.
    if (list && cell.window) objc_setAssociatedObject(list, &kContextKey, @(context), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return context;
}

#pragma mark - a row's parts

static NSArray<UILabel *> *labelsIn(UIView *root) {
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    SGForEachView(root, ^(UIView *view) {
        if ([view isKindOfClass:UILabel.class] && !view.hidden && view.alpha > 0.01
            && ((UILabel *)view).text.length) [labels addObject:(UILabel *)view];
    });
    [labels sortUsingComparator:^NSComparisonResult(UILabel *a, UILabel *b) {
        CGRect ra = [a convertRect:a.bounds toView:root], rb = [b convertRect:b.bounds toView:root];
        if (fabs(CGRectGetMinY(ra) - CGRectGetMinY(rb)) > 4)
            return CGRectGetMinY(ra) < CGRectGetMinY(rb) ? NSOrderedAscending : NSOrderedDescending;
        return CGRectGetMinX(ra) < CGRectGetMinX(rb) ? NSOrderedAscending : NSOrderedDescending;
    }];
    return labels;
}

// The cover: a square picture of a row's size at the leading edge. A circular one is left round.
static UIImageView *coverIn(UIView *row) {
    __block UIImageView *found = nil;
    SGForEachView(row, ^(UIView *v) {
        if (found || ![v isKindOfClass:UIImageView.class]) return;
        CGSize size = v.bounds.size;
        if (size.width < 36 || size.width > 72 || fabs(size.width - size.height) > 2) return;
        CGRect frame = [row convertRect:v.bounds fromView:v];
        BOOL rtl = row.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
        BOOL leading = rtl ? CGRectGetMinX(frame) > row.bounds.size.width - 96 : CGRectGetMinX(frame) < 96;
        if (leading) found = (UIImageView *)v;
    });
    return found;
}

static void card(UIView *cell, BOOL shown) {
    UIView *surface = objc_getAssociatedObject(cell, &kCardKey);
    if (!shown) {
        if (surface && !surface.hidden) surface.hidden = YES;
        return;
    }
    if (!surface) {
        surface = [UIView new];
        surface.userInteractionEnabled = NO;
        surface.accessibilityElementsHidden = YES;
        surface.layer.cornerCurve = kCACornerCurveContinuous;
        surface.layer.zPosition = -1;
        objc_setAssociatedObject(cell, &kCardKey, surface, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    // A glass card's fill over the sheet's own material; flat where Reduce Transparency asks for no glass.
    surface.layer.cornerRadius = kCardRadius * SGRRadiusScale();
    surface.backgroundColor = SGRReduceTransparency()
        ? SGCardBackground()
        : [UIColor colorWithWhite:1 alpha:SGRIncreaseContrast() ? 0.14 : 0.08];
    UIView *host = [cell isKindOfClass:UICollectionViewCell.class] ? ((UICollectionViewCell *)cell).contentView
                                                                   : ((UITableViewCell *)cell).contentView;
    if (surface.superview != host) [host insertSubview:surface atIndex:0];
    CGRect frame = CGRectInset(cell.bounds, kCardInset, 3);
    frame.origin = [host convertPoint:frame.origin fromView:cell];
    if (surface.hidden || !CGRectEqualToRect(surface.frame, frame)) {
        surface.hidden = NO;
        surface.frame = frame;
    }
}

// The drag handle at the trailing edge, over Spotify's own grip: an SF Symbol in the tertiary color,
// paint only, so the reorder drag under it is Spotify's exactly as before.
static void handle(UIView *cell, BOOL shown) {
    UIImageView *grip = objc_getAssociatedObject(cell, &kHandleKey);
    if (!shown) {
        if (grip && !grip.hidden) grip.hidden = YES;
        return;
    }
    if (!grip) {
        UIImageSymbolConfiguration *config =
            [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold];
        grip = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"line.3.horizontal"
                                                            withConfiguration:config]];
        grip.contentMode = UIViewContentModeCenter;
        grip.userInteractionEnabled = NO;
        grip.accessibilityElementsHidden = YES;
        objc_setAssociatedObject(cell, &kHandleKey, grip, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    grip.tintColor = SGRTertiary();
    if (grip.superview != cell) [cell addSubview:grip];
    else if (cell.subviews.lastObject != grip) [cell bringSubviewToFront:grip];
    BOOL rtl = cell.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat side = 32;
    CGRect frame = CGRectMake(rtl ? kCardInset : cell.bounds.size.width - kCardInset - side,
                              (cell.bounds.size.height - side) / 2, side, side);
    if (grip.hidden || !CGRectEqualToRect(grip.frame, frame)) {
        grip.hidden = NO;
        grip.frame = frame;
    }
}

#pragma mark - styling

static BOOL isHeading(NSString *text) {
    NSString *name = text.lowercaseString ?: @"";
    return [name isEqualToString:@"now playing"] || [name hasPrefix:@"next up"]
        || [name hasPrefix:@"next in queue"] || [name hasPrefix:@"next from"]
        || [name isEqualToString:@"queue"];
}

static BOOL isClear(NSString *text) {
    NSString *name = text.lowercaseString ?: @"";
    return [name hasPrefix:@"clear queue"] || [name isEqualToString:@"clear"];
}

static void styleRow(UIView *cell) {
    if (!SGRQueueRedesignOn()) return;
    CGSize size = cell.bounds.size;
    if (size.width < 280 || size.height < 36 || size.height > 120 || !queueContext(cell)) {
        card(cell, NO);
        handle(cell, NO);
        return;
    }
    NSArray<UILabel *> *labels = labelsIn(cell);
    if (!labels.count) {
        card(cell, NO);
        handle(cell, NO);
        return;
    }
    UILabel *title = labels[0];
    UILabel *subtitle = labels.count > 1 ? labels[1] : nil;
    UIImageView *cover = coverIn(cell);

    // A heading or Spotify's own Clear queue control, where it shows one: colors only, no card, and the
    // control itself left to Spotify. A Clear queue of the mod's is never made: with no such control in
    // the sheet there is nothing reachable to wire one to, so none is offered.
    if (!cover && (isHeading(title.text) || isClear(title.text))) {
        card(cell, NO);
        handle(cell, NO);
        title.textColor = isClear(title.text) ? SGRed()
            : [title.text.lowercaseString isEqualToString:@"now playing"] ? SGRAccent() : SGRSecondary();
        logOnce([NSString stringWithFormat:@"%@ styled: \"%@\"",
                 isClear(title.text) ? @"clear queue" : @"heading", title.text ?: @""]);
        return;
    }
    if (!cover || !subtitle) {
        card(cell, NO);
        handle(cell, NO);
        return;
    }

    SGRClearCellPaint(cell);
    CGFloat side = MIN(cover.bounds.size.width, cover.bounds.size.height);
    if (side >= 1 && cover.layer.cornerRadius < side / 2 - 0.5) {
        cover.layer.cornerRadius = SGRRadiusThumbValue();
        cover.layer.cornerCurve = kCACornerCurveContinuous;
        cover.layer.masksToBounds = YES;
    }
    SGRApplyRowCoverSize(cover);
    if (![title.textColor isEqual:SGRPrimary()]) title.textColor = SGRPrimary();
    if (![subtitle.textColor isEqual:SGRSecondary()]) subtitle.textColor = SGRSecondary();
    card(cell, YES);
    handle(cell, YES);

    // The playing track: its title in the accent and the equalizer bars beside its title, the album rows'
    // decor, which stills itself under Reduce Motion and while paused.
    CGRect coverFrame = [cell convertRect:cover.bounds fromView:cover];
    BOOL paused = NO;
    BOOL playing = SGRRowIsPlaying(title.text, subtitle.text, &paused);
    SGRDecorateTrackRow(cell, &kDecorKey, cell, coverFrame, 0, playing, paused, title, -1);
    logOnce([NSString stringWithFormat:@"row styled: cell %@, title \"%@\", subtitle \"%@\"%@",
             NSStringFromClass(cell.class), title.text ?: @"", subtitle.text ?: @"",
             playing ? @", playing" : @""]);
}

static void unstyle(UIView *cell) {
    SGRRowDecorRestore(cell, &kDecorKey);
    card(cell, NO);
    handle(cell, NO);
}

%hook _TtC12Element_List18CollectionViewCell
- (void)layoutSubviews {
    SGRRowDecorRestore((UIView *)self, &kDecorKey);
    %orig;
    styleRow((UIView *)self);
}

- (void)didMoveToWindow {
    %orig;
    if (SGRQueueRedesignOn() && ((UIView *)self).window && queueContext((UIView *)self))
        [(UIView *)self setNeedsLayout];
}

- (void)setHighlighted:(BOOL)highlighted {
    %orig;
    if (highlighted && SGRQueueRedesignOn() && queueContext((UIView *)self)) SGRTapHaptic();
}

- (void)prepareForReuse {
    unstyle((UIView *)self);
    %orig;
}
%end

%hook UITableViewCell
- (void)layoutSubviews {
    SGRRowDecorRestore((UIView *)self, &kDecorKey);
    %orig;
    styleRow((UIView *)self);
}

- (void)didMoveToWindow {
    %orig;
    if (SGRQueueRedesignOn() && ((UIView *)self).window && queueContext((UIView *)self))
        [(UIView *)self setNeedsLayout];
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    %orig;
    if (highlighted && SGRQueueRedesignOn() && queueContext((UIView *)self)) SGRTapHaptic();
}

- (void)prepareForReuse {
    unstyle((UIView *)self);
    %orig;
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC12Element_List18CollectionViewCell"]);
}
