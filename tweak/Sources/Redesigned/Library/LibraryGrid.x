// Library redesign: the Library redesign switch's work on the page (LibrarySettings.m, on until switched off;
// off, none of this runs and the Library is as it was). Three things, all of them over Spotify's own page:
//
// The grid/list toggle, a glass circle in the header before Spotify's trailing controls, and the layout it
// picks. The list is Spotify's collection view (id=YourLibraryContent.collectionView) and its cells are
// Spotify's either way, so a tap, a swipe and a long press are the ones the Library always had; only the
// section the items sit in is the redesign's, given by wrapping the compositional layout's section provider
// the way Home wraps it (Redesigned/Home/HomeSections.x). Which sections hold items is read off the cells on
// screen -- a section whose cells carry a library row or card artwork -- so a sort row or an empty state in
// its own section keeps Spotify's section, and a section not yet seen keeps it until its cells show. In the
// grid the section is two columns of big-cover cards (three where the page is wide enough for three to stay
// big); LibraryRows.x draws a row's cell as that card. In the list it is full-width rows, and a card's cell
// is drawn as a row there. The choice is stored (SGRKeyLibraryGrid, grid until switched) and read as the
// layout is asked, so the toggle and the Library page's layout row both apply at once, no restart.
//
// The shortcut row at the top of the root list: Liked Songs, Recents where Spotify shows its recents button
// in the header (hidden where the account has none, issue #21, and then no Recents card rather than a dead
// one), Downloads and Albums. The library's own pinned items are not reachable from here -- nothing in the
// trees or the code names them -- so these are shortcuts to places Spotify already routes to: Liked Songs,
// Downloads and Albums by the URIs the tab bar presets use (Redesigned/Navbar/NavbarSettings.m), Recents by
// firing the header's own recents button. The row scrolls with the list: the first section's top inset grows
// by its height and the row sits in the band that leaves, a subview of the list. Where the layout is not a
// compositional one the provider never runs, no band is left and the row stays hidden rather than covering
// the first items; the log says so once.
//
// The filter chips under the header row, Spotify's own on their glass (LibraryHeader.x): a wash and a rim
// over each, the chosen one in the accent with its label to match. Which chip is chosen is read the way
// Home reads its filter chips (selected, or its glass hidden where Spotify draws it solid); where neither
// says, the last chip tapped is the one highlighted, so a tap always moves the highlight. The chips' own
// taps, order and filtering stay Spotify's: the wash takes no touches and the tap watcher cancels nothing.
//
// Top edge, accent, theme and font are the redesign's own already: the header and its scroll edge are
// LibraryHeader.x and Kit/SGREdgeEffect.x, the accent is SGRAccent, the labels take SGRFont (which the
// app font, Minecraft included, is applied to in Shared/Fonts), and the springs are SGRAnimate's, still
// under Reduce Motion.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Library.h"
#import "Shared/LocalFiles/LocalPlayer.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"

// The shortcut row's band: a 64pt card with 12pt clear above and below it.
static const CGFloat kStripHeight = 88;
static const CGFloat kShortcutHeight = 64;
static const CGFloat kToggleSide = 40;
static const CGFloat kRowHeight = 80;   // Spotify's library row (trees/clean/library/03.txt:30)

static char kRootKey, kItemSectionsKey, kBaseTopKey, kStripAppliedKey;
static char kToggleKey, kToggleGlassKey, kStripKey, kStripStateKey;
static char kChipFillKey, kChipTapKey, kLastChipKey, kRecentsKey, kListCacheKey, kToggleStateKey, kStripRetryKey, kStripQueryKey;

// Every library list seen, weakly, so the toggle can lay them all out again (the root, a folder's, the
// search's). A list that goes away leaves the set on its own.
static NSHashTable<UICollectionView *> *sg_lists;

static void logOnce(NSString *what) {
    static NSMutableSet<NSString *> *logged;
    if (!logged) logged = [NSMutableSet set];
    if ([logged containsObject:what]) return;
    [logged addObject:what];
    SGLog(@"redesign library: %@", what);
}

#pragma mark - the layout the toggle picks

@interface SGRLibraryLayoutBox : NSObject
@property (nonatomic, weak) UICollectionViewCompositionalLayout *layout;
@end
@implementation SGRLibraryLayoutBox
@end

// The section the items sit in, in the layout the toggle picks. `inner` is Spotify's section for it, kept
// whole where it is not an items section, and its supplementaries (a sort header, say) carried over where
// it is. The first section of the root list also leaves the shortcut row's band above it, whatever kind of
// section it is: the inset it had is remembered, since Spotify's provider may hand back the same section
// object with the band already in it.
static NSCollectionLayoutSection *librarySection(UICollectionViewCompositionalLayout *layout, NSInteger section,
                                                 NSCollectionLayoutSection *inner, id<NSCollectionLayoutEnvironment> environment) {
    NSNumber *root = objc_getAssociatedObject(layout, &kRootKey);
    if (!root || !inner || section < 0) return inner;
    BOOL strip = root.boolValue && section == 0;
    CGFloat baseTop = inner.contentInsets.top;
    if (strip) {
        NSNumber *stored = objc_getAssociatedObject(layout, &kBaseTopKey);
        if (stored && fabs(baseTop - (stored.doubleValue + kStripHeight)) < 0.5) baseTop = stored.doubleValue;
        else objc_setAssociatedObject(layout, &kBaseTopKey, @(baseTop), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    NSIndexSet *items = objc_getAssociatedObject(layout, &kItemSectionsKey);
    BOOL itemSection = [items containsIndex:(NSUInteger)section];
    if (!itemSection || inner.orthogonalScrollingBehavior != UICollectionLayoutSectionOrthogonalScrollingBehaviorNone) {
        if (strip) {
            NSDirectionalEdgeInsets insets = inner.contentInsets;
            insets.top = baseTop + kStripHeight;
            inner.contentInsets = insets;
            objc_setAssociatedObject(layout, &kStripAppliedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return inner;
    }

    BOOL grid = SGRLibraryGridMode();
    CGFloat width = environment.container.effectiveContentSize.width;
    if (!isfinite(width) || width < 100) width = 402;
    NSCollectionLayoutSection *made;
    NSDirectionalEdgeInsets insets = inner.contentInsets;
    insets.top = baseTop + (strip ? kStripHeight : 0);
    if (grid) {
        NSInteger columns = width >= 700 ? 3 : 2;
        CGFloat gap = 14;
        CGFloat margin = 18;
        CGFloat cardWidth = floor((width - margin * 2 - gap * (columns - 1)) / columns);
        CGFloat cardHeight = cardWidth + 48;   // the cover, then the title and its kind under it
        NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:
            [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension absoluteDimension:cardWidth]
                                           heightDimension:[NSCollectionLayoutDimension absoluteDimension:cardHeight]]];
        NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:
            [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1]
                                           heightDimension:[NSCollectionLayoutDimension absoluteDimension:cardHeight]]
            subitem:item count:columns];
        group.interItemSpacing = [NSCollectionLayoutSpacing fixedSpacing:gap];
        made = [NSCollectionLayoutSection sectionWithGroup:group];
        made.interGroupSpacing = 18;
        insets.leading = insets.trailing = margin;
        insets.bottom = MAX(insets.bottom, 24);
        logOnce([NSString stringWithFormat:@"grid section %ld, %ld columns of %.0fx%.0f cards",
                 (long)section, (long)columns, cardWidth, cardHeight]);
    } else {
        NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:
            [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1]
                                           heightDimension:[NSCollectionLayoutDimension absoluteDimension:kRowHeight]]];
        NSCollectionLayoutGroup *group = [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:
            [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1]
                                           heightDimension:[NSCollectionLayoutDimension absoluteDimension:kRowHeight]]
            subitem:item count:1];
        made = [NSCollectionLayoutSection sectionWithGroup:group];
        made.interGroupSpacing = 0;
        insets.leading = insets.trailing = 0;
        insets.bottom = MAX(insets.bottom, 16);
        logOnce([NSString stringWithFormat:@"list section %ld, rows %.0f tall", (long)section, kRowHeight]);
    }
    made.contentInsets = insets;
    made.boundarySupplementaryItems = inner.boundarySupplementaryItems;
    made.supplementariesFollowContentInsets = inner.supplementariesFollowContentInsets;
    made.decorationItems = inner.decorationItems;
    if (strip) objc_setAssociatedObject(layout, &kStripAppliedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return made;
}

static UICollectionViewCompositionalLayoutSectionProvider wrapped(UICollectionViewCompositionalLayoutSectionProvider inner,
                                                                    SGRLibraryLayoutBox *box) {
    return ^NSCollectionLayoutSection *(NSInteger section, id<NSCollectionLayoutEnvironment> environment) {
        NSCollectionLayoutSection *made = inner(section, environment);
        UICollectionViewCompositionalLayout *layout = box.layout;
        if (!layout || !SGRLibraryRedesignOn()) return made;
        return librarySection(layout, section, made, environment);
    };
}

%hook UICollectionViewCompositionalLayout
- (instancetype)initWithSectionProvider:(UICollectionViewCompositionalLayoutSectionProvider)provider
                          configuration:(UICollectionViewCompositionalLayoutConfiguration *)configuration {
    if (!provider) return %orig;
    SGRLibraryLayoutBox *box = [SGRLibraryLayoutBox new];
    UICollectionViewCompositionalLayout *layout = %orig(wrapped(provider, box), configuration);
    box.layout = layout;
    return layout;
}
- (instancetype)initWithSectionProvider:(UICollectionViewCompositionalLayoutSectionProvider)provider {
    if (!provider) return %orig;
    SGRLibraryLayoutBox *box = [SGRLibraryLayoutBox new];
    UICollectionViewCompositionalLayout *layout = %orig(wrapped(provider, box));
    box.layout = layout;
    return layout;
}
%end

// A weak reference in a retained box (the SGRWeakBox pattern, Kit/SGRRestyle.m): an
// NSValue nonretainedObjectValue dangles once the list goes, and messaging it then is
// a use-after-free; a weak box reads nil instead.
@interface SGRLibraryWeakBox : NSObject
@property (nonatomic, weak) UICollectionView *value;
@end
@implementation SGRLibraryWeakBox
@end

// The page's list, found by its identifier and remembered weakly on the page (the list is the
// page's own subview); nil where this page has none yet. The walk is the whole page, cells included, so
// it runs once per page rather than once per layout pass.
static UICollectionView *listIn(UIView *page) {
    if (!page) return nil;
    SGRLibraryWeakBox *box = objc_getAssociatedObject(page, &kListCacheKey);
    UICollectionView *cached = box.value;
    if (cached && [cached isDescendantOfView:page] &&
        [cached.accessibilityIdentifier isEqualToString:SGRLibraryListIdentifier]) return cached;
    __block UICollectionView *found = nil;
    SGForEachView(page, ^(UIView *view) {
        if (!found && [view isKindOfClass:UICollectionView.class] &&
            [view.accessibilityIdentifier isEqualToString:SGRLibraryListIdentifier]) found = (UICollectionView *)view;
    });
    if (found) {
        if (!box) {
            box = [SGRLibraryWeakBox new];
            objc_setAssociatedObject(page, &kListCacheKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        box.value = found;
    } else if (box) {
        box.value = nil;   // a stale entry never answers for a later list
    }
    return found;
}

// Whether a cell holds a library item: a row's or a card's artwork, the two shapes LibraryRows.x styles.
static BOOL isItemCell(UIView *cell) {
    __block BOOL found = NO;
    SGForEachView(cell, ^(UIView *view) {
        NSString *identifier = view.accessibilityIdentifier;
        if ([identifier isEqualToString:@"Artwork.Row.Library"] ||
            [identifier isEqualToString:@"Components.UI.CardLibrary.Artwork"]) found = YES;
    });
    return found;
}

// Marks the list for the layout above and reads which of its sections hold items off the cells on screen.
// A section seen holding items stays marked for this layout: its cells scroll away and come back, and the
// section's place in the list is Spotify's to keep. A new layout (Spotify's own grid switch, a filter)
// starts unmarked and is read again, and either change lays the list out again so the provider is asked
// with the marks in place.
static void markList(UICollectionView *list, BOOL root) {
    if (!list) return;
    if (!sg_lists) sg_lists = [NSHashTable weakObjectsHashTable];
    [sg_lists addObject:list];
    UICollectionViewLayout *layout = list.collectionViewLayout;
    if (!layout) return;
    BOOL changed = NO;
    NSNumber *marked = objc_getAssociatedObject(layout, &kRootKey);
    if (!marked || marked.boolValue != root) {
        objc_setAssociatedObject(layout, &kRootKey, @(root), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        changed = YES;
        if (![layout isKindOfClass:UICollectionViewCompositionalLayout.class]) {
            logOnce([NSString stringWithFormat:@"the list's layout is %@, not compositional: grid, list and the "
                     @"shortcut row are left to Spotify", NSStringFromClass(layout.class)]);
        }
    }
    NSMutableIndexSet *items = [objc_getAssociatedObject(layout, &kItemSectionsKey) mutableCopy] ?: [NSMutableIndexSet indexSet];
    for (UICollectionViewCell *cell in list.visibleCells) {
        if (!isItemCell(cell)) continue;
        NSIndexPath *path = [list indexPathForCell:cell];
        if (path && ![items containsIndex:(NSUInteger)path.section]) {
            [items addIndex:(NSUInteger)path.section];
            changed = YES;
        }
    }
    if (changed) {
        objc_setAssociatedObject(layout, &kItemSectionsKey, [items copy], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        __weak UICollectionViewLayout *weakLayout = layout;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakLayout invalidateLayout]; });
        logOnce([NSString stringWithFormat:@"list marked, %@, item sections %@, layout %@",
                 root ? @"root" : @"folder or search", items, NSStringFromClass(layout.class)]);
    }
}

#pragma mark - the toggle

static void refreshToggle(UIButton *toggle) {
    BOOL grid = SGRLibraryGridMode();
    toggle.tintColor = SGRAccent();
    NSNumber *shown = objc_getAssociatedObject(toggle, &kToggleStateKey);
    if (shown && shown.boolValue == grid && toggle.currentImage) return;
    objc_setAssociatedObject(toggle, &kToggleStateKey, @(grid), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // The symbol is the layout a tap brings, the way Spotify's own view switch reads.
    UIImage *symbol = [UIImage systemImageNamed:grid ? @"list.bullet" : @"square.grid.2x2.fill"
                              withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17
                                                                                                weight:UIImageSymbolWeightSemibold]];
    [toggle setImage:symbol forState:UIControlStateNormal];
    toggle.accessibilityLabel = grid ? @"Switch to list view" : @"Switch to grid view";
    toggle.accessibilityValue = grid ? @"Grid" : @"List";
}

static void toggleTapped(UIButton *toggle) {
    BOOL grid = !SGRLibraryGridMode();
    SGSetEnabled(SGRKeyLibraryGrid, grid);
    refreshToggle(toggle);
    SGLog(@"redesign library: layout switched to %@", grid ? @"grid" : @"list");
    for (UICollectionView *list in sg_lists.allObjects) {
        if (!objc_getAssociatedObject(list.collectionViewLayout, &kRootKey)) continue;
        SGRAnimateLayout(list, ^{
            [list.collectionViewLayout invalidateLayout];
            [list layoutIfNeeded];
        }, nil);
    }
}

// The toggle in the header, before Spotify's trailing controls: a glass circle with the other layout's
// symbol in the accent, giving a little under a press. Answers the edge the title may run to.
CGFloat SGRLibraryPlaceToggle(UIView *header, CGFloat trailing, CGFloat middle) {
    if (!SGRLibraryRedesignOn()) return trailing;
    UIButton *toggle = objc_getAssociatedObject(header, &kToggleKey);
    if (!toggle) {
        toggle = [UIButton buttonWithType:UIButtonTypeCustom];
        toggle.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        toggle.accessibilityTraits = UIAccessibilityTraitButton;
        __weak UIButton *weakToggle = toggle;
        [toggle addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            if (weakToggle) toggleTapped(weakToggle);
        }] forControlEvents:UIControlEventTouchUpInside];
        [toggle addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            if (!SGRReduceMotion()) SGRAnimate(SGRMotionPress, ^{ weakToggle.transform = CGAffineTransformMakeScale(0.92, 0.92); }, nil);
        }] forControlEvents:UIControlEventTouchDown];
        [toggle addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            SGRAnimate(SGRMotionPress, ^{ weakToggle.transform = CGAffineTransformIdentity; }, nil);
        }] forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        objc_setAssociatedObject(header, &kToggleKey, toggle, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (toggle.superview != header) [header addSubview:toggle];
    CGRect frame = CGRectMake(trailing - kToggleSide - SGRGrid, round(middle - kToggleSide / 2), kToggleSide, kToggleSide);
    if (!CGRectEqualToRect(toggle.frame, frame)) toggle.frame = frame;
    SGRGlassInside(toggle, &kToggleGlassKey, kToggleSide);
    refreshToggle(toggle);
    return frame.origin.x;
}

#pragma mark - the shortcut row

// One shortcut: a glass pill with its symbol in an accent disc, its title and a line under it. A control
// of the redesign's own, so its press is its own spring and its tap is the action it was built with.
@interface SGRLibraryShortcut : UIControl
@property (nonatomic, strong) UIImageView *disc;
@property (nonatomic, strong) UIImageView *glyph;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UILabel *subtitle;
@property (nonatomic, copy) void (^onTap)(void);
- (instancetype)initWithSymbol:(NSString *)symbol title:(NSString *)title subtitle:(NSString *)subtitle;
@end

@implementation SGRLibraryShortcut
- (instancetype)initWithSymbol:(NSString *)symbol title:(NSString *)title subtitle:(NSString *)subtitle {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityLabel = title;
        _disc = [UIImageView new];
        _disc.backgroundColor = [SGRAccent() colorWithAlphaComponent:0.18];
        _disc.userInteractionEnabled = NO;
        [self addSubview:_disc];
        _glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold]]];
        _glyph.tintColor = SGRAccent();
        _glyph.contentMode = UIViewContentModeCenter;
        _glyph.userInteractionEnabled = NO;
        [self addSubview:_glyph];
        _title = [UILabel new];
        _title.text = title;
        _title.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryExtraLarge);
        _title.textColor = SGRPrimary();
        _title.lineBreakMode = NSLineBreakByTruncatingTail;
        _title.userInteractionEnabled = NO;
        [self addSubview:_title];
        _subtitle = [UILabel new];
        _subtitle.text = subtitle;
        _subtitle.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightRegular, UIContentSizeCategoryExtraLarge);
        _subtitle.textColor = SGRSecondary();
        _subtitle.lineBreakMode = NSLineBreakByTruncatingTail;
        _subtitle.userInteractionEnabled = NO;
        [self addSubview:_subtitle];
        __weak SGRLibraryShortcut *weakSelf = self;
        [self addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            if (weakSelf.onTap) weakSelf.onTap();
        }] forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}
- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    if (highlighted) SGRTapHaptic();
    if (SGRReduceMotion()) return;
    SGRAnimate(SGRMotionPress, ^{
        self.transform = highlighted ? CGAffineTransformMakeScale(0.96, 0.96) : CGAffineTransformIdentity;
    }, nil);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    static char glassKey;
    SGRGlassCapsuleInside(self, &glassKey, self.bounds.size, NO);
    CGFloat disc = 40;
    self.disc.frame = CGRectMake(12, (self.bounds.size.height - disc) / 2, disc, disc);
    self.disc.layer.cornerRadius = disc / 2;
    self.disc.layer.cornerCurve = kCACornerCurveContinuous;
    self.disc.backgroundColor = [SGRAccent() colorWithAlphaComponent:0.18];
    self.glyph.frame = self.disc.frame;
    self.glyph.tintColor = SGRAccent();
    CGFloat textX = CGRectGetMaxX(self.disc.frame) + 10;
    CGFloat textWidth = MAX(0, self.bounds.size.width - textX - 14);
    CGFloat titleHeight = ceil(self.title.font.lineHeight);
    CGFloat subtitleHeight = ceil(self.subtitle.font.lineHeight);
    CGFloat top = (self.bounds.size.height - titleHeight - subtitleHeight) / 2;
    self.title.frame = CGRectMake(textX, top, textWidth, titleHeight);
    self.subtitle.frame = CGRectMake(textX, top + titleHeight, textWidth, subtitleHeight);
}
@end

static void openURI(NSString *uri) {
    NSURL *url = [NSURL URLWithString:uri];
    if (url) [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
}

// Whether Spotify shows its recents button in this header (issue #21: hidden where the account has none).
static UIView *recentsButton(UIView *header) {
    UIView *button = SGRFindByIdentifier(header, @"YourLibraryHeader.recents", &kRecentsKey);
    if (!button || button.hidden || button.alpha <= 0.01 || button.bounds.size.width <= 1) return nil;
    return button;
}

// The row itself, in the band the first section's inset leaves: a scroller of shortcut pills, rebuilt only
// where Recents has come or gone. Hidden until the provider has left the band, so it never covers an item.
static void layoutStrip(UICollectionView *list, UIView *header) {
    if (!list) return;
    UICollectionViewLayout *layout = list.collectionViewLayout;
    BOOL applied = [objc_getAssociatedObject(layout, &kStripAppliedKey) boolValue];
    UIScrollView *strip = objc_getAssociatedObject(list, &kStripKey);
    if (!applied) {
        strip.hidden = YES;
        logOnce(@"shortcut row waiting on the layout leaving its band");
        return;
    }
    BOOL recents = recentsButton(header) != nil;
    NSNumber *state = objc_getAssociatedObject(list, &kStripStateKey);
    if (!strip || !state || state.boolValue != recents) {
        [strip removeFromSuperview];
        strip = [[UIScrollView alloc] initWithFrame:CGRectZero];
        strip.showsHorizontalScrollIndicator = NO;
        strip.alwaysBounceHorizontal = YES;
        strip.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        __weak UIView *weakHeader = header;
        NSMutableArray<SGRLibraryShortcut *> *cards = [NSMutableArray array];
        SGRLibraryShortcut *liked = [[SGRLibraryShortcut alloc] initWithSymbol:@"heart.fill"
            title:@"Liked Songs" subtitle:@"Your liked tracks"];
        liked.onTap = ^{ openURI(@"spotify:collection:tracks"); };
        [cards addObject:liked];
        if (recents) {
            SGRLibraryShortcut *recent = [[SGRLibraryShortcut alloc] initWithSymbol:@"clock.arrow.circlepath"
                title:@"Recents" subtitle:@"Recently played"];
            recent.onTap = ^{
                UIView *button = recentsButton(weakHeader);
                if (button) SGRActivate(button);
            };
            [cards addObject:recent];
        }
        SGRLibraryShortcut *downloads = [[SGRLibraryShortcut alloc] initWithSymbol:@"arrow.down.circle.fill"
            title:@"Downloads" subtitle:@"Downloaded music"];
        downloads.onTap = ^{ openURI(@"spotify:collection:downloads"); };
        [cards addObject:downloads];
        SGRLibraryShortcut *albums = [[SGRLibraryShortcut alloc] initWithSymbol:@"square.stack.fill"
            title:@"Albums" subtitle:@"Your saved albums"];
        albums.onTap = ^{ openURI(@"spotify:collection:albums"); };
        [cards addObject:albums];
        SGRLibraryShortcut *local = [[SGRLibraryShortcut alloc] initWithSymbol:@"folder.fill"
            title:@"Local files" subtitle:@"Music you own"];
        local.onTap = ^{
            UIViewController *top = SGTopController();
            if (top) SGShowPage(top, SGLocalFilesPage());
        };
        [cards addObject:local];

        CGFloat x = SGRSideMargin;
        for (SGRLibraryShortcut *card in cards) {
            card.frame = CGRectMake(x, 0, 168, kShortcutHeight);
            [strip addSubview:card];
            x += 168 + 12;
        }
        strip.contentSize = CGSizeMake(x - 12 + SGRSideMargin, kShortcutHeight);
        objc_setAssociatedObject(list, &kStripKey, strip, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(list, &kStripStateKey, @(recents), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        logOnce([NSString stringWithFormat:@"shortcut row built, %lu cards, Recents %@",
                 (unsigned long)cards.count, recents ? @"offered" : @"not offered by Spotify"]);
    }
    if (strip.superview != list) [list addSubview:strip];
    // The band sits above the first item, wherever the layout put it. Read off the visible
    // first cell, never by querying the layout for attributes: this runs inside the page's
    // layout pass, where the layout's counts can disagree with the data source's and an
    // attribute query for an item it does not have yet raises. The first cell off screen
    // (scrolled past) leaves the strip where it was placed; never placed and not at the
    // top, one guarded attribute query is queued for after this pass to place it.
    CGFloat width = list.bounds.size.width;
    if (!isfinite(width) || width <= 0) { strip.hidden = YES; return; }
    CGFloat top = 0;
    BOOL placed = YES;
    if (list.numberOfSections > 0 && [list numberOfItemsInSection:0] > 0) {
        placed = NO;
        for (UICollectionViewCell *cell in list.visibleCells) {
            NSIndexPath *path = [list indexPathForCell:cell];
            if (path && path.section == 0 && path.item == 0 && isfinite(CGRectGetMinY(cell.frame))) {
                top = CGRectGetMinY(cell.frame) - kStripHeight;
                placed = YES;
                break;
            }
        }
        if (!placed && strip.frame.size.height > 0 && isfinite(strip.frame.origin.y)) {
            top = strip.frame.origin.y - (kStripHeight - kShortcutHeight) / 2;
            placed = YES;
        }
    }
    if (!placed || !isfinite(top)) {
        strip.hidden = YES;
        if (!objc_getAssociatedObject(list, &kStripQueryKey)) {
            objc_setAssociatedObject(list, &kStripQueryKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            __weak UICollectionView *weakList = list;
            __weak UIScrollView *weakStrip = strip;
            dispatch_async(dispatch_get_main_queue(), ^{
                UICollectionView *strongList = weakList;
                UIScrollView *strongStrip = weakStrip;
                if (!strongList) return;
                objc_setAssociatedObject(strongList, &kStripQueryKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                if (!strongStrip || objc_getAssociatedObject(strongList, &kStripKey) != strongStrip
                    || strongStrip.superview != strongList) return;
                @try {
                    if (strongList.numberOfSections < 1 || [strongList numberOfItemsInSection:0] < 1) return;
                    UICollectionViewLayoutAttributes *first = [strongList.collectionViewLayout
                        layoutAttributesForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
                    CGFloat stripWidth = strongList.bounds.size.width;
                    if (!first || !isfinite(CGRectGetMinY(first.frame)) || !isfinite(stripWidth) || stripWidth <= 0) return;
                    CGRect placedFrame = CGRectMake(0, CGRectGetMinY(first.frame) - kStripHeight
                                                    + (kStripHeight - kShortcutHeight) / 2, stripWidth, kShortcutHeight);
                    if (placedFrame.origin.y < 0) return;
                    for (UICollectionViewCell *cell in strongList.visibleCells)
                        if (CGRectIntersectsRect(placedFrame, cell.frame)) return;
                    for (UICollectionReusableView *supplementary in
                         [strongList visibleSupplementaryViewsOfKind:UICollectionElementKindSectionHeader])
                        if (CGRectIntersectsRect(placedFrame, supplementary.frame)) return;
                    if (!CGRectEqualToRect(strongStrip.frame, placedFrame)) strongStrip.frame = placedFrame;
                    strongStrip.hidden = NO;
                    if (strongList.subviews.lastObject != strongStrip) [strongList bringSubviewToFront:strongStrip];
                } @catch (NSException *exception) {
                    logOnce([NSString stringWithFormat:@"shortcut row placement skipped, the list changed under it (%@)", exception.name]);
                }
            });
        }
        return;
    }
    CGRect frame = CGRectMake(0, top + (kStripHeight - kShortcutHeight) / 2, width, kShortcutHeight);
    // Never over the list's own furniture: where the band the provider left
    // does not actually clear the first cells or a section header (the
    // Recents/sort header the pills used to sit on), the row stands down
    // instead of overlapping. It returns on a pass where the band is real.
    BOOL overlaps = top < 0;
    if (!overlaps) {
        for (UICollectionViewCell *cell in list.visibleCells) {
            if (CGRectIntersectsRect(frame, cell.frame)) { overlaps = YES; break; }
        }
    }
    if (!overlaps) {
        for (UICollectionReusableView *supplementary in
             [list visibleSupplementaryViewsOfKind:UICollectionElementKindSectionHeader]) {
            if (CGRectIntersectsRect(frame, supplementary.frame)) { overlaps = YES; break; }
        }
    }
    if (overlaps) {
        strip.hidden = YES;
        logOnce(@"shortcut row standing down, its band overlaps the list's own header or cells");
        return;
    }
    if (!CGRectEqualToRect(strip.frame, frame)) strip.frame = frame;
    strip.hidden = NO;
    if (list.subviews.lastObject != strip) [list bringSubviewToFront:strip];
}

#pragma mark - the filter chips

static UIView *childNamed(UIView *host, NSString *marker) {
    for (UIView *sub in host.subviews) {
        if ([NSStringFromClass(sub.class) containsString:marker]) return sub;
    }
    return nil;
}

// The chips: the outermost controls of the filters view of a chip's size, in the order they read.
static NSArray<UIControl *> *chipsIn(UIView *filters) {
    NSMutableArray<UIControl *> *found = [NSMutableArray array];
    SGForEachView(filters, ^(UIView *view) {
        if (![view isKindOfClass:UIControl.class] || view == filters) return;
        CGSize size = view.bounds.size;
        if (size.width < 36 || size.width > 220 || size.height < 26 || size.height > 48) return;
        for (UIView *ancestor = view.superview; ancestor && ancestor != filters; ancestor = ancestor.superview) {
            if ([found containsObject:(UIControl *)ancestor]) return;
        }
        [found addObject:(UIControl *)view];
    });
    return [found sortedArrayUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat xa = [a convertRect:a.bounds toView:filters].origin.x;
        CGFloat xb = [b convertRect:b.bounds toView:filters].origin.x;
        return xa < xb ? NSOrderedAscending : xa > xb ? NSOrderedDescending : NSOrderedSame;
    }];
}

// The chosen chip the way Home reads its filter chips: selected, or drawn solid with its glass hidden.
static BOOL chipChosen(UIControl *chip) {
    if (chip.selected) return YES;
    __block BOOL solid = NO;
    SGForEachView(chip, ^(UIView *view) {
        if ([NSStringFromClass(view.class) containsString:@"ChipGlassView"] && view.hidden) solid = YES;
    });
    return solid;
}

// The tap watcher's target, kept on the filters view beside the recognizer: a recognizer's target is weak.
@interface SGRLibraryChipTap : NSObject
@property (nonatomic, weak) UIView *filters;
@property (nonatomic, weak) UIView *header;
- (void)tapped:(UITapGestureRecognizer *)tap;
@end

static void styleChips(UIView *header);

@implementation SGRLibraryChipTap
- (void)tapped:(UITapGestureRecognizer *)tap {
    UIView *host = self.filters;
    if (!host) return;
    CGPoint point = [tap locationInView:host];
    for (UIControl *chip in chipsIn(host)) {
        if (CGRectContainsPoint([chip convertRect:chip.bounds toView:host], point)) {
            objc_setAssociatedObject(host, &kLastChipKey, chip, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            break;
        }
    }
    __weak UIView *weakHeader = self.header;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weakHeader) styleChips(weakHeader);
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weakHeader) styleChips(weakHeader);
    });
}
@end

static void styleChips(UIView *header) {
    UIView *filters = childNamed(header, @"YourLibraryHeaderContentFiltersView");
    if (!filters) return;
    NSArray<UIControl *> *chips = chipsIn(filters);
    if (!chips.count) {
        logOnce(@"filter chips not found in the header");
        return;
    }
    // A tap watcher that cancels nothing: the chip tapped is remembered, so where Spotify's own chosen
    // state cannot be read the highlight still moves to the chip that was tapped.
    if (!objc_getAssociatedObject(filters, &kChipTapKey)) {
        SGRLibraryChipTap *watcher = [SGRLibraryChipTap new];
        watcher.filters = filters;
        watcher.header = header;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:watcher action:@selector(tapped:)];
        tap.cancelsTouchesInView = NO;
        tap.delaysTouchesBegan = NO;
        tap.delaysTouchesEnded = NO;
        [filters addGestureRecognizer:tap];
        objc_setAssociatedObject(filters, &kChipTapKey, watcher, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    UIControl *chosen = nil;
    for (UIControl *chip in chips) if (chipChosen(chip)) chosen = chip;
    if (!chosen) {
        UIControl *last = objc_getAssociatedObject(filters, &kLastChipKey);
        if (last && [chips containsObject:last]) chosen = last;
    }
    UIColor *accent = SGRAccent();
    for (UIControl *chip in chips) {
        BOOL isChosen = chip == chosen;
        UIView *wash = objc_getAssociatedObject(chip, &kChipFillKey);
        if (!wash) {
            wash = [UIView new];
            wash.userInteractionEnabled = NO;
            wash.accessibilityElementsHidden = YES;
            objc_setAssociatedObject(chip, &kChipFillKey, wash, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (wash.superview != chip) [chip addSubview:wash];
        wash.frame = chip.bounds;
        wash.layer.cornerRadius = chip.bounds.size.height / 2;
        wash.layer.cornerCurve = kCACornerCurveContinuous;
        // The chosen chip solid in the accent, its label dark or white by the accent's
        // lightness; the rest a flat dark gray, the mockup's chips.
        wash.backgroundColor = isChosen ? accent : [UIColor colorWithWhite:1 alpha:0.10];
        wash.layer.borderWidth = isChosen ? 0 : 1;
        wash.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.10].CGColor;
        CGFloat r = 0, g = 0, b = 0, a = 0;
        [accent getRed:&r green:&g blue:&b alpha:&a];
        UIColor *chosenText = (0.299 * r + 0.587 * g + 0.114 * b) > 0.55
            ? [UIColor colorWithRed:0x1A / 255.0 green:0x04 / 255.0 blue:0x0C / 255.0 alpha:1]
            : UIColor.whiteColor;
        SGForEachView(chip, ^(UIView *view) {
            if ([view isKindOfClass:UILabel.class] && ((UILabel *)view).text.length) {
                ((UILabel *)view).textColor = isChosen ? chosenText : SGRPrimary();
            }
        });
    }
    logOnce([NSString stringWithFormat:@"filter chips styled, %lu chips, chosen %@",
             (unsigned long)chips.count, chosen ? @"found" : @"not read yet"]);
}

#pragma mark - the page

void SGRLibraryLayoutPage(UIView *page, UIView *header, BOOL root) {
    UICollectionView *list = listIn(page);
    // The skeleton is the root page's first load only. The search page and a
    // folder share this path, and watching them put a skeleton grid over the
    // library the moment its search was tapped, standing there after the
    // keyboard went and ending in a false empty state. A nil list clears any
    // overlay a page is somehow carrying.
    SGRSkeletonWatch(page, root ? list : nil, @"library");
    if (!SGRLibraryRedesignOn()) return;
    markList(list, root);
    styleChips(header);
    if (root) {
        layoutStrip(list, header);
        // The band is left by the provider on the layout pass markList queued, which no page pass
        // follows: look again once it has run, and once more for a slow first load.
        // One pair of retries at a time: page passes can come many times a second while
        // the band is missing, and each used to queue two more layoutStrip calls.
        if (list && ![objc_getAssociatedObject(list.collectionViewLayout, &kStripAppliedKey) boolValue]
            && !objc_getAssociatedObject(list, &kStripRetryKey)) {
            objc_setAssociatedObject(list, &kStripRetryKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            __weak UICollectionView *weakList = list;
            __weak UIView *weakHeader = header;
            for (NSNumber *wait in @[@0.15, @0.6]) {
                BOOL last = [wait isEqualToNumber:@0.6];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait.doubleValue * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    UICollectionView *strongList = weakList;
                    if (last && strongList)
                        objc_setAssociatedObject(strongList, &kStripRetryKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    if (strongList && weakHeader) layoutStrip(strongList, weakHeader);
                });
            }
        }
    }
}

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
}
