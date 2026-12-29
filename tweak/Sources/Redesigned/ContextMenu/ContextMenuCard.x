// The long-press menu (a song, album, artist or playlist held down) drawn the redesign's way, while the
// Context menu redesign switch is on (ContextMenuSettings.m): Spotify's own sheet restyled in place, never
// rebuilt, so every action it offers stays Spotify's and none can be dropped or go dead. The header Spotify
// puts over the rows (the cover, the title, the artist or kind under it) sits on a flat card of its own with
// the cover at the Kit's thumbnail radius; each row's glyph gets a monochrome tile with an SF Symbol picked
// from the row's title (the settings rows' way, Settings/SGPageStyle), a destructive row (remove, delete,
// block) is red in tile and title alike, and the sheet itself is glass over the page, or the Mod Settings
// card color flat where Reduce Transparency asks for no glass. The ⋯ menus are ContextMenu.x's system menu
// and are not touched here: a sheet that takeover has hidden (its container at alpha 0) is left alone, and
// one it shows again after a pick is styled like any other. Off, the sheet is exactly as it was before this
// switch existed, system menu included. Type is left at Spotify's sizes, so the chosen font (Minecraft by
// default) reaches the rows through Shared/Fonts; nothing here animates, so Reduce Motion has nothing to
// still, and the soft top edge is Kit/SGREdgeEffect.x's, untouched.
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Settings/SGPageStyle.h"
#import "ContextMenu.h"
#import "Redesigned/Home/HomePins.h"

static char kBackdropKey, kHeaderCardKey, kTileKey, kTileSymbolKey, kLineKey, kPinButtonKey, kPinItemKey;

static void logOnce(NSString *what) {
    static NSMutableSet<NSString *> *logged;
    if (!logged) logged = [NSMutableSet set];
    if ([logged containsObject:what]) return;
    [logged addObject:what];
    SGLog(@"redesign context menu: %@", what);
}

// A sheet the ⋯ takeover is holding unseen, or one on its way out: not this file's to paint.
static BOOL sheetShown(UIView *view) {
    if (!view.window) return NO;
    for (UIView *v = view; v; v = v.superview) {
        if (v.hidden || v.alpha < 0.05) return NO;
    }
    return YES;
}

static UITableView *tableIn(UIView *root, int depth) {
    if ([root isKindOfClass:UITableView.class]) return (UITableView *)root;
    if (!root || depth > 5) return nil;
    for (UIView *child in root.subviews) {
        UITableView *table = tableIn(child, depth + 1);
        if (table) return table;
    }
    return nil;
}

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

#pragma mark - a row

// The symbol for a menu row, from its title: the menu's own actions first, in the order that keeps the
// specific phrase above the general word it contains, then the settings rows' mapper for anything else.
static NSString *symbolForRow(NSString *title) {
    NSString *name = title.lowercaseString ?: @"";
    static NSArray<NSArray<NSString *> *> *topics;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        topics = @[
            @[@"add to queue", @"text.line.last.and.arrowtriangle.forward"],
            @[@"add to playlist", @"text.badge.plus"],
            @[@"add to library", @"plus.circle.fill"],
            @[@"add to", @"plus.circle.fill"],
            @[@"remove from", @"trash.fill"],
            @[@"remove", @"trash.fill"],
            @[@"delete", @"trash.fill"],
            @[@"block", @"person.crop.circle.badge.xmark"],
            @[@"report", @"exclamationmark.bubble.fill"],
            @[@"share", @"square.and.arrow.up"],
            @[@"go to artist", @"music.mic"],
            @[@"go to album", @"square.stack.fill"],
            @[@"go to playlist", @"music.note.list"],
            @[@"view album", @"square.stack.fill"],
            @[@"view artist", @"music.mic"],
            @[@"artist", @"music.mic"],
            @[@"album", @"square.stack.fill"],
            @[@"playlist", @"music.note.list"],
            @[@"lyrics", @"quote.bubble.fill"],
            @[@"credits", @"doc.text.fill"],
            @[@"sleep timer", @"moon.zzz.fill"],
            @[@"radio", @"dot.radiowaves.left.and.right"],
            @[@"download", @"arrow.down.circle.fill"],
            @[@"liked songs", @"heart.fill"],
            @[@"like", @"heart.fill"],
            @[@"follow", @"person.badge.plus"],
            @[@"unfollow", @"person.badge.minus"],
            @[@"pin", @"pin.fill"],
            @[@"unpin", @"pin.slash.fill"],
            @[@"edit", @"pencil"],
            @[@"sort", @"arrow.up.arrow.down"],
            @[@"mix", @"shuffle"],
            @[@"shuffle", @"shuffle"],
            @[@"repeat", @"repeat"],
            @[@"play next", @"text.line.first.and.arrowtriangle.forward"],
            @[@"play", @"play.fill"],
            @[@"pause", @"pause.fill"],
            @[@"video", @"play.rectangle.fill"],
            @[@"canvas", @"photo.on.rectangle"],
            @[@"queue", @"text.line.first.and.arrowtriangle.forward"],
            @[@"hide", @"eye.slash.fill"],
            @[@"show", @"eye.fill"],
        ];
    });
    for (NSArray<NSString *> *topic in topics) {
        if ([name containsString:topic[0]]) return topic[1];
    }
    return SGSymbolForTitle(title);
}

static BOOL destructiveRow(NSString *title) {
    NSString *name = title.lowercaseString ?: @"";
    return [name hasPrefix:@"remove"] || [name hasPrefix:@"delete"] || [name hasPrefix:@"block"];
}

// Where Spotify drew the row's glyph: the small view at its leading edge, as ContextMenu.x reads it.
static CGRect glyphFrame(UIView *cell) {
    __block CGRect frame = CGRectZero;
    __block CGFloat bestX = CGFLOAT_MAX;
    SGForEachView(cell, ^(UIView *view) {
        if (view == cell || view.hidden || view.alpha < 0.05) return;
        CGSize size = view.bounds.size;
        if (size.width < 12 || size.width > 40 || size.height < 12 || size.height > 40) return;
        if ([view isKindOfClass:UILabel.class]) return;
        CGRect rect = [cell convertRect:view.bounds fromView:view];
        if (rect.origin.x < cell.bounds.size.width / 3 && rect.origin.x < bestX) {
            bestX = rect.origin.x;
            frame = rect;
        }
    });
    return frame;
}

static void styleRow(UIView *cell) {
    if (!SGRContextMenuRedesignOn() || !sheetShown(cell)) return;
    NSArray<UILabel *> *labels = labelsIn(cell);
    if (!labels.count) return;
    UILabel *title = labels[0];
    BOOL destructive = destructiveRow(title.text);
    BOOL enabled = cell.userInteractionEnabled && title.alpha > 0.5;

    SGRClearCellPaint(cell);
    if ([cell isKindOfClass:UITableViewCell.class]) {
        UITableViewCell *tableCell = (UITableViewCell *)cell;
        tableCell.backgroundColor = UIColor.clearColor;
        tableCell.contentView.backgroundColor = UIColor.clearColor;
        tableCell.selectedBackgroundView = nil;
    }
    title.textColor = !enabled ? SGRTertiary() : destructive ? SGRed() : SGRPrimary();
    if (labels.count > 1) labels[1].textColor = SGRSecondary();

    // The tile over Spotify's glyph: a rounded square of the settings rows' size, the symbol in white, or
    // in red on a red wash for a destructive row. Paint only; touches pass to the row under it.
    UIView *tile = objc_getAssociatedObject(cell, &kTileKey);
    if (!tile) {
        tile = [UIView new];
        tile.userInteractionEnabled = NO;
        tile.accessibilityElementsHidden = YES;
        tile.layer.cornerCurve = kCACornerCurveContinuous;
        UIImageView *symbol = [UIImageView new];
        symbol.contentMode = UIViewContentModeCenter;
        symbol.tag = 1;
        [tile addSubview:symbol];
        objc_setAssociatedObject(cell, &kTileKey, tile, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    tile.layer.cornerRadius = SGRRadiusCoverValue();
    CGRect glyph = glyphFrame(cell);
    CGRect titleFrame = [cell convertRect:title.bounds fromView:title];
    CGFloat side = 32;
    CGPoint center = CGRectIsEmpty(glyph)
        ? CGPointMake(SGRSideMargin + side / 2, cell.bounds.size.height / 2)
        : CGPointMake(CGRectGetMidX(glyph), CGRectGetMidY(glyph));
    // A row whose words start where the tile would sit keeps Spotify's own glyph rather than wearing both.
    BOOL room = titleFrame.origin.x >= center.x + side / 2 + 6;
    tile.hidden = !room;
    if (!room) return;
    if (tile.superview != cell) [cell addSubview:tile];
    else if (cell.subviews.lastObject != tile) [cell bringSubviewToFront:tile];
    tile.frame = CGRectMake(center.x - side / 2, center.y - side / 2, side, side);
    tile.backgroundColor = destructive
        ? [SGRed() colorWithAlphaComponent:SGRIncreaseContrast() ? 0.28 : 0.18]
        : [UIColor colorWithWhite:1 alpha:SGRIncreaseContrast() ? 0.16 : 0.10];
    tile.alpha = enabled ? 1 : 0.4;
    UIImageView *symbol = [tile viewWithTag:1];
    symbol.frame = tile.bounds;
    NSString *name = symbolForRow(title.text);
    if (![objc_getAssociatedObject(cell, &kTileSymbolKey) isEqualToString:name]) {
        objc_setAssociatedObject(cell, &kTileSymbolKey, name, OBJC_ASSOCIATION_COPY_NONATOMIC);
        UIImageSymbolConfiguration *config =
            [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold];
        symbol.image = [UIImage systemImageNamed:name withConfiguration:config]
            ?: [UIImage systemImageNamed:@"ellipsis" withConfiguration:config];
    }
    symbol.tintColor = destructive ? SGRed() : SGRPrimary();

    // A hairline from the title's leading edge, the album rows' way.
    CALayer *line = objc_getAssociatedObject(cell, &kLineKey);
    if (!line) {
        line = [CALayer layer];
        line.zPosition = 1;
        objc_setAssociatedObject(cell, &kLineKey, line, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    line.hidden = NO;
    line.backgroundColor = SGRHairline().CGColor;
    if (line.superlayer != cell.layer) [cell.layer addSublayer:line];
    BOOL rtl = cell.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat leading = rtl ? SGRSideMargin : MAX(SGRSideMargin, titleFrame.origin.x);
    CGRect frame = rtl ? CGRectMake(SGRSideMargin, cell.bounds.size.height - 0.5,
                                    MAX(0, cell.bounds.size.width - SGRSideMargin - (cell.bounds.size.width - titleFrame.origin.x)), 0.5)
                       : CGRectMake(leading, cell.bounds.size.height - 0.5,
                                    MAX(0, cell.bounds.size.width - leading - SGRSideMargin), 0.5);
    if (!CGRectEqualToRect(line.frame, frame)) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        line.frame = frame;
        [CATransaction commit];
    }
    logOnce([NSString stringWithFormat:@"row styled: \"%@\", symbol %@%@",
             title.text ?: @"", name, destructive ? @", destructive" : @""]);
}


#pragma mark - Pin to Home

// The pill in the sheet's header: Pin to Home, or Unpin from Home when it is pinned already.
// It sits over the header card's trailing edge; the sheet's own rows under it are untouched,
// so every Spotify action stays Spotify's. No URI named on the sheet, no pill.
@interface SGRPinButton : UIButton
@end
@implementation SGRPinButton
- (void)pinTapped {
    NSDictionary *item = objc_getAssociatedObject(self, &kPinItemKey);
    if (!item) return;
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:SGRKeyHomePinsOn];
    UIImageView *cover = item[@"coverView"];
    SGRHomePinResult result = SGRHomePinToggle(item[@"uri"], item[@"title"], item[@"subtitle"],
                                               item[@"artwork"], cover.image);
    if (result == SGRHomePinFull) {
        UIButtonConfiguration *config = self.configuration;
        config.title = @"Pin limit reached";
        self.configuration = config;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [self refreshPinTitle]; });
        return;
    }
    [self refreshPinTitle];
}
- (void)refreshPinTitle {
    NSDictionary *item = objc_getAssociatedObject(self, &kPinItemKey);
    BOOL pinned = SGRHomePinIsPinned(item[@"uri"]);
    UIButtonConfiguration *config = self.configuration;
    config.title = pinned ? @"Unpin from Home" : @"Pin to Home";
    config.image = [UIImage systemImageNamed:pinned ? @"pin.slash.fill" : @"pin.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13
            weight:UIImageSymbolWeightSemibold]];
    self.configuration = config;
    [self sizeToFit];
    CGRect frame = self.frame;
    frame.size.height = 34;
    self.frame = frame;
}
@end

static void layoutPinButton(UIViewController *sheet, UIView *view, CGRect cardFrame) {
    // The hunt walks the sheet's model objects; once a sheet has named its item, later
    // layout passes keep that answer instead of hunting again every frame.
    SGRPinButton *existing = objc_getAssociatedObject(view, &kPinButtonKey);
    NSDictionary *item = existing ? objc_getAssociatedObject(existing, &kPinItemKey) : nil;
    if (!item) item = SGRHomePinItemInSheet(sheet);
    SGRPinButton *button = objc_getAssociatedObject(view, &kPinButtonKey);
    if (!item) { button.hidden = YES; return; }
    if (!button) {
        button = [SGRPinButton buttonWithType:UIButtonTypeCustom];
        // The pill's look the configuration way: accent fill, white type, capsule ends. The old
        // image/title edge insets (-4/+4) put 8pt between glyph and words and pushed each 4pt into
        // the 14pt side padding the width used to add, so imagePadding 8 with 10pt content insets
        // either side lands the same total width and spacing.
        UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
        config.baseBackgroundColor = SGRAccent();
        config.baseForegroundColor = UIColor.whiteColor;
        config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        config.imagePadding = 8;
        config.contentInsets = NSDirectionalEdgeInsetsMake(0, 10, 0, 10);
        config.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
            NSMutableDictionary *styled = [attributes mutableCopy];
            styled[NSFontAttributeName] =
                SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryLarge);
            return styled;
        };
        button.configuration = config;
        [button addTarget:button action:@selector(pinTapped) forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(view, &kPinButtonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    objc_setAssociatedObject(button, &kPinItemKey, item, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (button.superview != view) [view addSubview:button];
    else [view bringSubviewToFront:button];
    button.hidden = NO;
    [button refreshPinTitle];
    CGRect frame = button.frame;
    frame.origin.x = CGRectGetMaxX(cardFrame) - frame.size.width - 10;
    frame.origin.y = CGRectGetMaxY(cardFrame) - frame.size.height - 10;
    button.frame = frame;
}

#pragma mark - the sheet and its header

static void styleSheet(UIViewController *sheet) {
    if (!SGRContextMenuRedesignOn()) return;
    UIView *view = sheet.viewIfLoaded;
    if (!view || !sheetShown(view)) return;
    view.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    // Glass over the page, flat where Reduce Transparency asks for none. The backdrop is paint only and
    // sits under everything Spotify drew; the table and its cells are cleared so it shows through.
    UIView *backdrop = objc_getAssociatedObject(view, &kBackdropKey);
    if (!backdrop) {
        if (SGRReduceTransparency()) {
            backdrop = [UIView new];
            backdrop.backgroundColor = SGCardBackground();
        } else {
            backdrop = [[UIVisualEffectView alloc]
                initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
        }
        backdrop.userInteractionEnabled = NO;
        backdrop.accessibilityElementsHidden = YES;
        backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(view, &kBackdropKey, backdrop, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (backdrop.superview != view) [view insertSubview:backdrop atIndex:0];
    backdrop.frame = view.bounds;
    // The card's top corners, where the sheet is a card and not the whole screen.
    if (view.bounds.size.height < view.window.bounds.size.height - 40) {
        view.layer.cornerRadius = 24 * SGRRadiusScale();
        view.layer.cornerCurve = kCACornerCurveContinuous;
        view.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
        view.layer.masksToBounds = YES;
    }

    UITableView *table = tableIn(view, 0);
    if (!table) return;
    table.backgroundColor = UIColor.clearColor;
    table.separatorStyle = UITableViewCellSeparatorStyleNone;
    for (UITableViewCell *cell in table.visibleCells) styleRow(cell);

    // The header: what Spotify drew above the table (the cover, the title, the line under it), on a flat
    // card of its own. Known by shape, as the search rows are: labels and square pictures above the
    // table's top and outside it, wherever in the sheet's containers they sit, never a control of the
    // mod's (those live in the table's header and footer, inside the table, and are left to their own).
    CGRect tableFrame = [view convertRect:table.bounds fromView:table];
    __block CGRect header = CGRectNull;
    NSMutableArray<UILabel *> *headerLabels = [NSMutableArray array];
    NSMutableArray<UIImageView *> *headerCovers = [NSMutableArray array];
    SGForEachView(view, ^(UIView *sub) {
        if (sub == view || sub == backdrop || sub.hidden || sub.alpha < 0.05) return;
        if ([sub isDescendantOfView:table]) return;
        if ([NSStringFromClass(sub.class) hasPrefix:@"SG"]) return;
        CGRect frame = [view convertRect:sub.bounds fromView:sub];
        if (CGRectGetMaxY(frame) > CGRectGetMinY(tableFrame) + 4 || frame.size.height < 8) return;
        BOOL isLabel = [sub isKindOfClass:UILabel.class] && ((UILabel *)sub).text.length;
        CGSize size = sub.bounds.size;
        BOOL isCover = [sub isKindOfClass:UIImageView.class] && size.width >= 36 && size.width <= 96
            && fabs(size.width - size.height) <= 2;
        if (!isLabel && !isCover) return;
        if (isLabel) [headerLabels addObject:(UILabel *)sub];
        if (isCover) [headerCovers addObject:(UIImageView *)sub];
        header = CGRectIsNull(header) ? frame : CGRectUnion(header, frame);
    });
    if (CGRectIsNull(header) || header.size.height < 24 || !headerLabels.count) return;
    UIView *card = objc_getAssociatedObject(view, &kHeaderCardKey);
    if (!card) {
        card = [UIView new];
        card.userInteractionEnabled = NO;
        card.accessibilityElementsHidden = YES;
        card.layer.cornerCurve = kCACornerCurveContinuous;
        objc_setAssociatedObject(view, &kHeaderCardKey, card, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    card.layer.cornerRadius = SGRRadiusCardValue();
    card.backgroundColor = [UIColor colorWithWhite:1 alpha:SGRIncreaseContrast() ? 0.14 : 0.08];
    if (card.superview != view) [view insertSubview:card aboveSubview:backdrop];
    CGRect cardFrame = CGRectInset(header, -12, -8);
    cardFrame.origin.x = MAX(8, cardFrame.origin.x);
    cardFrame.size.width = MIN(view.bounds.size.width - 16, cardFrame.size.width);
    if (!CGRectEqualToRect(card.frame, cardFrame)) card.frame = cardFrame;

    for (UIImageView *cover in headerCovers) {
        if (cover.layer.cornerRadius < cover.bounds.size.width / 2 - 0.5) {
            cover.layer.cornerRadius = SGRRadiusThumbValue();
            cover.layer.cornerCurve = kCACornerCurveContinuous;
            cover.layer.masksToBounds = YES;
        }
    }
    [headerLabels sortUsingComparator:^NSComparisonResult(UILabel *a, UILabel *b) {
        CGRect ra = [a convertRect:a.bounds toView:view], rb = [b convertRect:b.bounds toView:view];
        if (fabs(CGRectGetMinY(ra) - CGRectGetMinY(rb)) > 4)
            return CGRectGetMinY(ra) < CGRectGetMinY(rb) ? NSOrderedAscending : NSOrderedDescending;
        return CGRectGetMinX(ra) < CGRectGetMinX(rb) ? NSOrderedAscending : NSOrderedDescending;
    }];
    headerLabels[0].textColor = SGRPrimary();
    if (headerLabels.count > 1) headerLabels[1].textColor = SGRSecondary();
    layoutPinButton(sheet, view, cardFrame);
    logOnce([NSString stringWithFormat:@"sheet styled: header %@, %lu rows up",
             NSStringFromCGRect(header), (unsigned long)table.visibleCells.count]);
}

%hook _TtC24ContextMenu_InternalImpl25ContextMenuViewController
- (void)viewDidLayoutSubviews {
    %orig;
    styleSheet((UIViewController *)self);
}
%end

%hook _TtC24ContextMenu_InternalImpl24ContextMenuTableViewCell
- (void)layoutSubviews {
    %orig;
    styleRow((UIView *)self);
}

- (void)prepareForReuse {
    UIView *tile = objc_getAssociatedObject(self, &kTileKey);
    tile.hidden = YES;
    CALayer *line = objc_getAssociatedObject(self, &kLineKey);
    line.hidden = YES;
    %orig;
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC24ContextMenu_InternalImpl25ContextMenuViewController",
                       @"_TtC24ContextMenu_InternalImpl24ContextMenuTableViewCell"]);
}
