// Search redesign: the full screen search the glass field opens, while the Search redesign switch is on
// (SearchSettings.m). Recent searches sit on cards; result rows are drawn the way the album page draws its
// track rows (Redesigned/Album/AlbumRows.x): no surface of their own, the cover at the Kit's thumbnail
// radius with a circular one left round, the subtitle in SGRSecondary, a hairline from the text's leading
// edge, and the playing track's title in the accent with the equalizer bars beside its title
// (Kit/SGRPageChrome). The first screenful staggers in and a row gives under a press, both still under
// Reduce Motion. Nothing about the search itself changes: Spotify's list, rows, order, recents, results
// and every tap (a row, its ⋯, a recent's clear button) stay Spotify's; this only paints.
//
// There is no recorded tree of this page in the repo (the field's own comment names trees/search opened.txt,
// which is not committed), so a row is known by what can be checked rather than by a class guessed at: an
// Encore row (Components.UI.RetrievalRow… or Encore.ListRow) of a row's shape -- cover, title, subtitle --
// inside a hierarchy that names Search, or inside the page of the search field last seen, and never inside
// the Browse list, Your Library's search, an album or artist page, or Mod Settings. The answer is cached
// on the list once the list is in a window. Whether the rows are recents or results is the field's own
// text: empty is recents, anything typed is results; with no field found the rows take the result look,
// which is the album row either way. The first field and the first row styled are logged, so a device log
// says what was actually found. A row with neither cover nor subtitle (a heading, a query suggestion) is
// left as Spotify's.
//
// The typing field itself becomes a glass capsule the way the Browse field is: a pale fill where Spotify
// left it plain, the accent for its cursor, white text and a secondary placeholder. Spotify's own glass,
// where it already draws some, is left to draw it.
//
// The soft top edge is Kit/SGREdgeEffect.x's, on every scroll view; nothing here touches it, so the Top
// edge setting (Blur, Solid, Off) holds on this page as everywhere. Type is Spotify's own sizes, as on the
// album rows, so the chosen font (Minecraft by default) reaches the rows through Shared/Fonts.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Search.h"

// A recent's card: inset from the page's edges, at the home tile's radius, a step of white over the black.
static const CGFloat kCardInset = 12;
static const CGFloat kCardRadius = 14;
static const CGFloat kHairline = 0.5;
static const CGFloat kHairlineGap = 12;
static const CGFloat kPressScale = 0.98;

static char kRowKey, kListRowKey, kTitleBoxKey, kTrackTitleBoxKey, kSubtitleBoxKey, kTrackSubtitleBoxKey;
static char kDecorKey, kLineKey, kCardKey, kContextKey;

static __weak UITextField *sg_field;
static __weak UIView *sg_page;
static char kBackdropKey, kChromeAlphaKey, kChromeHiddenKey;

// The full screen search sits over the Browse page. Its own containers are clear
// (Spotify's, and the background changer's clearing when this page is a child of
// Browse), so the category tiles and the Browse header showed through the recents,
// reading as a second search bar and title under this page's own. An opaque
// backdrop at the back of the page ends that: below a chosen background view where
// one is installed (that view is opaque itself), backmost otherwise. The
// background changer leaves it alone by identifier (Kit/SGRBackground.m).
static void installBackdrop(UIView *page) {
    if (!page) return;
    if (![page.backgroundColor isEqual:UIColor.blackColor]) page.backgroundColor = UIColor.blackColor;
    if (!page.opaque) page.opaque = YES;
    UIView *backdrop = objc_getAssociatedObject(page, &kBackdropKey);
    if (!backdrop) {
        backdrop = [UIView new];
        backdrop.backgroundColor = UIColor.blackColor;
        backdrop.opaque = YES;
        backdrop.userInteractionEnabled = NO;
        backdrop.accessibilityElementsHidden = YES;
        backdrop.accessibilityIdentifier = @"flytify.searchBackdrop";
        backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(page, &kBackdropKey, backdrop, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!CGRectEqualToRect(backdrop.frame, page.bounds)) backdrop.frame = page.bounds;
    if (backdrop.superview == page) return;
    UIView *background = nil;
    for (UIView *sub in page.subviews) {
        if ([NSStringFromClass(sub.class) containsString:@"SGRBackgroundView"]) background = sub;
    }
    if (background) [page insertSubview:backdrop belowSubview:background];
    else [page insertSubview:backdrop atIndex:0];
}

// While the field is being typed in, the keyboard covers the tab bar and the now
// playing card and clips what is left of them. Both are chrome over the page, so
// they stand down for the keyboard and come back exactly as they were on resign
// or when the page goes. Only views this hid are restored, and only while they
// are still as this left them, so Spotify's own hiding is never undone.
static void setChromeHidden(UIView *view, BOOL hidden, NSInteger depth) {
    if (!view || depth > 6) return;
    NSString *name = NSStringFromClass(view.class);
    if ([name containsString:@"TabBarView"] || [name containsString:@"NowPlayingBarContainer"]
        || [name containsString:@"NowPlayingBarView"]) {
        if (hidden) {
            if (!objc_getAssociatedObject(view, &kChromeHiddenKey)) {
                objc_setAssociatedObject(view, &kChromeAlphaKey, @(view.alpha),
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                objc_setAssociatedObject(view, &kChromeHiddenKey, @YES,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                view.alpha = 0;
                view.userInteractionEnabled = NO;
            }
        } else if (objc_getAssociatedObject(view, &kChromeHiddenKey)) {
            NSNumber *alpha = objc_getAssociatedObject(view, &kChromeAlphaKey);
            objc_setAssociatedObject(view, &kChromeHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            objc_setAssociatedObject(view, &kChromeAlphaKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (view.alpha == 0) view.alpha = alpha ? alpha.doubleValue : 1;
            view.userInteractionEnabled = YES;
        }
        return;
    }
    for (UIView *sub in view.subviews.copy) setChromeHidden(sub, hidden, depth + 1);
}

static void chromeForKeyboard(BOOL hidden) {
    UIWindow *window = sg_field.window ?: sg_page.window;
    if (window) setChromeHidden(window, hidden, 0);
}

static void logOnce(NSString *what) {
    static NSMutableSet<NSString *> *logged;
    if (!logged) logged = [NSMutableSet set];
    if ([logged containsObject:what]) return;
    [logged addObject:what];
    SGLog(@"redesign search: %@", what);
}

#pragma mark - is this the search page

static UIView *listOf(UIView *cell) {
    for (UIView *v = cell.superview; v; v = v.superview) {
        if ([v isKindOfClass:UICollectionView.class] || [v isKindOfClass:UITableView.class]) return v;
    }
    return nil;
}

static BOOL namesSearch(NSString *text) {
    return text.length && [text localizedCaseInsensitiveContainsString:@"search"];
}

static BOOL searchContext(UIView *cell) {
    UIView *list = listOf(cell);
    NSNumber *cached = list ? objc_getAssociatedObject(list, &kContextKey) : nil;
    if (cached) return cached.boolValue;
    BOOL sawSearch = NO, excluded = NO;
    for (UIView *v = cell; v && ![v isKindOfClass:UIWindow.class]; v = v.superview) {
        if (v == sg_page) sawSearch = YES;
        NSString *name = NSStringFromClass(v.class);
        NSString *identifier = v.accessibilityIdentifier;
        if ([identifier isEqualToString:SGRSearchListIdentifier] || [identifier isEqualToString:@"creator-page"]
            || [name containsString:@"YourLibrary"] || [identifier containsString:@"YourLibrary"]
            || [name containsString:@"CreativeWorkTemplateView"] || [name containsString:@"SGMod"]
            || [name containsString:@"SGPage"]) {
            excluded = YES;
        }
        if (namesSearch(name) || namesSearch(identifier)) sawSearch = YES;
    }
    BOOL context = sawSearch && !excluded;
    // Only an answer read in a window is kept: before that the page above the list may not be in yet.
    if (list && cell.window) objc_setAssociatedObject(list, &kContextKey, @(context), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return context;
}

static BOOL recentsShowing(void) {
    // No field found yet is the page just opened, which is recents; taking the
    // result look until the field is known flickered every row between the two.
    return !sg_field || sg_field.text.length == 0;
}

#pragma mark - the typing field

static UIViewController *controllerOf(UIView *view) {
    for (UIResponder *responder = view; responder; responder = responder.nextResponder) {
        if ([responder isKindOfClass:UIViewController.class]) return (UIViewController *)responder;
    }
    return nil;
}

static BOOL isSearchField(UITextField *field) {
    if (field == sg_field && field.window) return YES;
    CGSize size = field.bounds.size;
    if (!field.window || size.width < 200 || size.height < 30 || size.height > 64) return NO;
    NSString *placeholder = field.attributedPlaceholder.string ?: field.placeholder;
    BOOL named = namesSearch(placeholder)
        || [placeholder localizedCaseInsensitiveContainsString:@"listen"];
    for (UIView *v = field; v && ![v isKindOfClass:UIWindow.class]; v = v.superview) {
        NSString *name = NSStringFromClass(v.class);
        if ([name containsString:@"YourLibrary"] || [name containsString:@"SGMod"] || [name containsString:@"SGPage"]) return NO;
        if ([v isKindOfClass:UISearchBar.class] || namesSearch(name) || namesSearch(v.accessibilityIdentifier)) named = YES;
    }
    return named;
}

static void styleField(UITextField *field) {
    if (!SGRSearchRedesignOn() || !isSearchField(field)) return;
    if (sg_field != field) {
        sg_field = field;
        sg_page = controllerOf(field).view;
        // Rows laid out before the field was known take their look now.
        [sg_page setNeedsLayout];
        SGForEachView(sg_page, ^(UIView *v) {
            if ([v isKindOfClass:UICollectionViewCell.class] || [v isKindOfClass:UITableViewCell.class]) [v setNeedsLayout];
        });
        logOnce([NSString stringWithFormat:@"full screen search field %@, page %@, placeholder \"%@\"",
                 NSStringFromClass(field.class), NSStringFromClass(sg_page.class),
                 field.attributedPlaceholder.string ?: field.placeholder ?: @""]);
    }
    installBackdrop(sg_page);
    field.tintColor = SGRAccent();
    if (![field.textColor isEqual:SGRPrimary()]) field.textColor = SGRPrimary();
    // Spotify's own glass, where it draws some inside the field, keeps the shape; a plain field takes the
    // capsule and a pale fill, the Browse field's look without a second pane over Spotify's.
    BOOL ownGlass = NO;
    for (UIView *sub in field.subviews) {
        if ([sub isKindOfClass:UIVisualEffectView.class]) ownGlass = YES;
    }
    if (!ownGlass) {
        CGFloat radius = field.bounds.size.height / 2;
        if (field.layer.cornerRadius != radius) field.layer.cornerRadius = radius;
        field.layer.cornerCurve = kCACornerCurveContinuous;
        field.layer.masksToBounds = YES;
        UIColor *fill = [UIColor colorWithWhite:1 alpha:SGRIncreaseContrast() ? 0.16 : 0.10];
        if (![field.backgroundColor isEqual:fill]) field.backgroundColor = fill;
        if (field.borderStyle != UITextBorderStyleNone) field.borderStyle = UITextBorderStyleNone;
    }
    NSString *placeholder = field.attributedPlaceholder.string ?: field.placeholder;
    if (placeholder.length) {
        UIColor *shown = [field.attributedPlaceholder attribute:NSForegroundColorAttributeName
                                                        atIndex:0 effectiveRange:nil];
        if (![shown isEqual:SGRSecondary()]) {
            field.attributedPlaceholder = [[NSAttributedString alloc] initWithString:placeholder
                                                                          attributes:@{NSForegroundColorAttributeName: SGRSecondary()}];
        }
    }
}

#pragma mark - a row

// The first label with words in it under `view`, itself included.
static UILabel *firstLabel(UIView *view) {
    __block UILabel *found = nil;
    SGForEachView(view, ^(UIView *v) {
        if (!found && [v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) found = (UILabel *)v;
    });
    return found;
}

static UILabel *labelIn(UIView *row, NSArray<NSString *> *identifiers, const void *const *keys) {
    for (NSUInteger i = 0; i < identifiers.count; i++) {
        UILabel *label = firstLabel(SGRFindByIdentifier(row, identifiers[i], keys[i]));
        if (label) return label;
    }
    return nil;
}

// The cover: a square picture of a row's size at the leading edge. A circular one (an artist) is left round.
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

static void roundCover(UIImageView *cover) {
    if (!cover) return;
    CGFloat side = MIN(cover.bounds.size.width, cover.bounds.size.height);
    CALayer *layer = cover.layer;
    if (side < 1 || layer.cornerRadius >= side / 2 - 0.5) return;
    if (layer.cornerRadius != SGRRadiusThumbValue()) layer.cornerRadius = SGRRadiusThumbValue();
    if (layer.cornerCurve != kCACornerCurveContinuous) layer.cornerCurve = kCACornerCurveContinuous;
    if (!layer.masksToBounds) layer.masksToBounds = YES;
}

static void hairline(UIView *cell, UIView *row, CGFloat leading, BOOL shown) {
    CALayer *line = objc_getAssociatedObject(cell, &kLineKey);
    if (!shown) {
        if (line && !line.hidden) line.hidden = YES;
        return;
    }
    if (!line) {
        line = [CALayer layer];
        line.zPosition = 1;
        objc_setAssociatedObject(cell, &kLineKey, line, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    line.backgroundColor = SGRHairline().CGColor;
    if (line.superlayer != row.layer) [row.layer addSublayer:line];
    CGRect bounds = row.bounds;
    BOOL rtl = row.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGRect frame = rtl ? CGRectMake(SGRSideMargin, bounds.size.height - kHairline,
                                    MAX(0, bounds.size.width - SGRSideMargin - leading), kHairline)
                       : CGRectMake(leading, bounds.size.height - kHairline,
                                    MAX(0, bounds.size.width - leading - SGRSideMargin), kHairline);
    if (line.hidden || !CGRectEqualToRect(line.frame, frame)) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        line.hidden = NO;
        line.frame = frame;
        [CATransaction commit];
    }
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
    surface.layer.cornerRadius = kCardRadius * SGRRadiusScale();
    surface.backgroundColor = [UIColor colorWithWhite:1 alpha:SGRIncreaseContrast() ? 0.14 : 0.08];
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

static NSInteger itemOf(UIView *cell) {
    UIView *list = listOf(cell);
    NSIndexPath *path = nil;
    if ([list isKindOfClass:UICollectionView.class]) {
        path = [(UICollectionView *)list indexPathForCell:(UICollectionViewCell *)cell];
    } else if ([list isKindOfClass:UITableView.class]) {
        path = [(UITableView *)list indexPathForCell:(UITableViewCell *)cell];
    }
    return path ? path.item : -1;
}

static void styleRow(UIView *cell) {
    if (!SGRSearchRedesignOn()) return;
    CGSize size = cell.bounds.size;
    if (size.width < 280 || size.height < 44 || size.height > 104 || !searchContext(cell)) {
        card(cell, NO);
        hairline(cell, cell, 0, NO);
        return;
    }
    // Rows can lay out before the field is found; the backdrop goes in with the
    // first of them so Browse never shows through, even for the opening frames.
    if (!sg_page) sg_page = controllerOf(listOf(cell) ?: cell).view;
    installBackdrop(sg_page);
    UIView *row = SGRFindByIdentifier(cell, @"Components.UI.RetrievalRow*", &kRowKey)
        ?: SGRFindByIdentifier(cell, @"Encore.ListRow", &kListRowKey);
    if (!row) {
        card(cell, NO);
        hairline(cell, cell, 0, NO);
        return;
    }
    const void *titleKeys[] = {&kTitleBoxKey, &kTrackTitleBoxKey};
    UILabel *title = labelIn(row, @[@"EncoreConsumerMobile.View.Granular.Title", @"Track.Row.Content.Title"], titleKeys)
        ?: firstLabel(row);
    const void *subtitleKeys[] = {&kSubtitleBoxKey, &kTrackSubtitleBoxKey};
    UILabel *subtitle = labelIn(row, @[@"EncoreConsumerMobile.View.Granular.Subtitle", @"Track.Row.Content.Subtitle"], subtitleKeys);
    if (!subtitle || subtitle == title) {
        // The second label with words in it, below the title.
        __block UILabel *second = nil;
        SGForEachView(row, ^(UIView *v) {
            if (second || ![v isKindOfClass:UILabel.class] || v == title) return;
            if (((UILabel *)v).text.length) second = (UILabel *)v;
        });
        subtitle = second;
    }
    UIImageView *cover = coverIn(row);
    if (!title || (!cover && !subtitle)) {
        card(cell, NO);
        hairline(cell, row, 0, NO);
        return;
    }

    // The heading and the clear row are not recents: no card under them, and an
    // opaque cell so the pill never sits over a row showing through.
    NSString *heading = title.text.lowercaseString;
    if (!cover && ([heading containsString:@"clear"] || [heading containsString:@"recent searches"])) {
        card(cell, NO);
        hairline(cell, row, 0, NO);
        cell.backgroundColor = UIColor.blackColor;
        cell.opaque = YES;
        if (![title.textColor isEqual:SGRPrimary()]) title.textColor = SGRPrimary();
        return;
    }

    SGRClearCellPaint(cell);
    roundCover(cover);
    SGRApplyRowCoverSize(cover);
    if (cover) SGRUpgradeArtworkInPlace(cover);
    if (![title.textColor isEqual:SGRPrimary()]) title.textColor = SGRPrimary();
    if (subtitle && ![subtitle.textColor isEqual:SGRSecondary()]) subtitle.textColor = SGRSecondary();

    BOOL recents = recentsShowing();
    card(cell, recents);
    CGFloat leading = SGRSideMargin;
    if (cover) {
        CGRect frame = [row convertRect:cover.bounds fromView:cover];
        BOOL rtl = row.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
        leading = rtl ? MAX(0, row.bounds.size.width - CGRectGetMinX(frame) + kHairlineGap)
                      : CGRectGetMaxX(frame) + kHairlineGap;
        BOOL paused = NO;
        // A result subtitle reads "Song - SZA": the artist is the last part, and that
        // is what the playing check compares (album rows pass the artist alone).
        NSString *artist = subtitle.text;
        for (NSString *sep in @[@" \u00b7 ", @" \u2022 ", @" - "]) {
            NSRange cut = [artist rangeOfString:sep options:NSBackwardsSearch];
            if (cut.location != NSNotFound && cut.location > 0) {
                artist = [artist substringFromIndex:cut.location + cut.length];
                break;
            }
        }
        BOOL playing = SGRRowIsPlaying(title.text, artist, &paused);
        NSInteger item = itemOf(cell);
        SGRDecorateTrackRow(cell, &kDecorKey, row, frame, 0, playing, paused, title,
                            item >= 0 && item <= 11 ? item : -1);
    }
    hairline(cell, row, leading, !recents);
    logOnce([NSString stringWithFormat:@"%@ row styled: cell %@, row %@, cover %@, title \"%@\", subtitle \"%@\"",
             recents ? @"recent searches card" : @"result", NSStringFromClass(cell.class),
             row.accessibilityIdentifier ?: NSStringFromClass(row.class),
             cover ? NSStringFromCGSize(cover.bounds.size) : @"none", title.text ?: @"", subtitle.text ?: @""]);
}

static void press(UIView *cell, BOOL highlighted) {
    if (!SGRSearchRedesignOn() || !searchContext(cell)) return;
    if (highlighted) SGRTapHaptic();
    if (SGRReduceMotion()) return;
    SGRAnimate(SGRMotionPress, ^{
        cell.transform = highlighted ? CGAffineTransformMakeScale(kPressScale, kPressScale)
                                     : CGAffineTransformIdentity;
    }, nil);
}

static void unstyle(UIView *cell) {
    cell.alpha = 1;
    cell.transform = CGAffineTransformIdentity;
    SGRRowDecorRestore(cell, &kDecorKey);
    card(cell, NO);
    CALayer *line = objc_getAssociatedObject(cell, &kLineKey);
    if (line) line.hidden = YES;
}

%hook _TtC12Element_List18CollectionViewCell
- (void)layoutSubviews {
    SGRRowDecorRestore((UIView *)self, &kDecorKey);
    %orig;
    styleRow((UIView *)self);
}

- (void)didMoveToWindow {
    %orig;
    if (SGRSearchRedesignOn() && ((UIView *)self).window && searchContext((UIView *)self)) [(UIView *)self setNeedsLayout];
}

- (void)setHighlighted:(BOOL)highlighted {
    %orig;
    press((UIView *)self, highlighted);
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
    if (SGRSearchRedesignOn() && ((UIView *)self).window && searchContext((UIView *)self)) [(UIView *)self setNeedsLayout];
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    %orig;
    press((UIView *)self, highlighted);
}

- (void)prepareForReuse {
    unstyle((UIView *)self);
    %orig;
}
%end

%hook UITextField
- (void)layoutSubviews {
    %orig;
    styleField((UITextField *)self);
}

- (void)didMoveToWindow {
    %orig;
    if (!((UITextField *)self).window && (UITextField *)self == sg_field) chromeForKeyboard(NO);
    styleField((UITextField *)self);
}

- (BOOL)becomeFirstResponder {
    BOOL became = %orig;
    if (became) {
        styleField((UITextField *)self);
        if ((UITextField *)self == sg_field) chromeForKeyboard(YES);
    }
    return became;
}

- (BOOL)resignFirstResponder {
    BOOL resigned = %orig;
    if (resigned && (UITextField *)self == sg_field) chromeForKeyboard(NO);
    return resigned;
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC12Element_List18CollectionViewCell"]);
}
