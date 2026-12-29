// Settings: a Mod Settings row at the end of Spotify's settings list opens the mod's own page, its rows
// grouped by what they are as the system Settings app groups its own, in cards with no headings: what the
// app looks like (Redesigned UI's switch, Appearance, Tab bar), the screens a page of its own changes
// (Home & Library in the native look, Player, Lyrics, and Home, Search, Library, Context menus, Queue, Albums and Artists in the redesign), the features
// that work under either look (Sing, Spatial voice, Audio effects, AutoMix, Live Activity, AirPods gestures, Listening
// stats), the system's side (Lock screen, Vibrations; Premium, ads & privacy), the advanced pages (Labs, All flags, a
// searchable list of every flag with an override per flag) and Mod, the build, its updates and links. The
// same row leads the side drawer's list (trees/test6.txt), above Your plan, so the page is a tap from
// Home, and holding Home on the tab bar opens it too. The tweaks read the switches when they run, so a
// change shows after Spotify restarts; the tab editor on the Tab bar page applies as soon as the bar lays
// out again.
//
// Tree (trees/settings.txt): SettingsListViewController.view > SettingsListCollectionView of
//   Element_List cells 402x56: 24pt icon at x 12, 13pt white title and 11pt gray subtitle at
//   x 48, 12pt chevron on the right. A pushed page (trees/settings notifications opened.txt) is a
//   UITableView bg #121212: header with an 11pt gray description at (16, 24), 53pt cells with the
#import <objc/message.h>
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import "Settings/SGModPage.h"
#import "Native/Home/Home.h"
#import "Redesigned/Home/Home.h"
#import "Shared/AdBlock/AdBlock.h"
#import "Shared/Flags/Flags.h"
#import "Shared/AudioEffects/AudioEffectsPage.h"
#import "Shared/AutoMix/AutoMix.h"
#import "Shared/LiveActivity/LiveActivity.h"
#import "Shared/ListeningStats/ListeningStats.h"
#import "Shared/LocalFiles/LocalPlayer.h"
#import "Shared/HeadGestures/HeadGestures.h"
#import "Shared/Player/PlayerSettings.h"
#import "Shared/Sing/Sing.h"
#import "Shared/Haptics/Haptics.h"
#import "App/About/About.h"
#import "App/WhatsNew/WhatsNew.h"
#import "App/DevMode.h"
#import "App/Mods/SGMods.h"
#import "Redesigned/Album/Album.h"
#import "Redesigned/Artist/Artist.h"
#import "Redesigned/Search/Search.h"
#import "Redesigned/Library/Library.h"
#import "Redesigned/ContextMenu/ContextMenu.h"
#import "Redesigned/Queue/Queue.h"
#import "Pages.h"

static const CGFloat kRowHeight = 56;
static char kRowKey, kInsetKey, kPlanRowKey, kPlanStateKey, kExtraKey, kMarketRowKey;
static char kPlanFirstKey, kPlanAnchorKey, kPlanRetryKey;
static char kPlanScanKey, kPlanGenKey, kPlanPendingKey;
static BOOL sg_inDrawerLayout;

// A page row with its SF Symbol icon and a line saying what the page does.
static SGModRow *pageRow(NSString *title, NSString *subtitle, NSString *symbol, UIViewController *(^page)(void)) {
    SGModRow *row = SGWithTile(SGPageRow(title, page), symbol, UIColor.systemGrayColor);
    row.subtitle = subtitle;
    return row;
}

// Dev Mode's card: warning-orange seal, DEV pill (the value pill, not NEW).
static SGModRow *devModeRow(void) {
    SGModRow *row = SGWithTile(SGPageRow(@"Dev Mode",
        ^UIViewController *{ return SGDevModePage(); }),
        @"hammer.fill", UIColor.systemOrangeColor);
    row.subtitle = @"Diagnostics, breadcrumbs and recovery tools";
    row.value = ^NSString *{ return @"DEV"; };
    row.color = UIColor.systemOrangeColor;
    return row;
}

// The Mod Settings home, Flytify seal: logo seal + name + BETA pill (What's new), hero card
// "Make Spotify yours" with real stats and quick-toggle chips, Redesigned UI hero row with a
// seal toggle, pill search, then every page as a 2-column seal-badge card. Searching collapses
// hero and cards so results (the table below, section-labeled) own the screen.
@interface SGSearchField : UITextField
@end
@implementation SGSearchField
- (CGRect)textRectForBounds:(CGRect)b { return CGRectMake(48, 0, MAX(0, b.size.width - 48 - 44), b.size.height); }
- (CGRect)editingRectForBounds:(CGRect)b { return [self textRectForBounds:b]; }
- (CGRect)placeholderRectForBounds:(CGRect)b { return [self textRectForBounds:b]; }
- (CGRect)leftViewRectForBounds:(CGRect)b { return CGRectMake(17, (b.size.height - 20) / 2, 20, 20); }
- (CGRect)rightViewRectForBounds:(CGRect)b { return CGRectMake(b.size.width - 44, (b.size.height - 42) / 2, 42, 42); }
@end

@interface SGModHomeHeader : UIView <UITextFieldDelegate, SGStickySearchHeader>
@property (nonatomic, copy) void (^onSearch)(NSString *text);
@property (nonatomic, copy) void (^onHero)(BOOL on);
@property (nonatomic, copy) void (^onInfo)(void);
@property (nonatomic, copy) void (^onCard)(NSInteger index);
@property (nonatomic, copy) void (^onChip)(NSString *title);
@property (nonatomic, copy) void (^onBeta)(void);
@property (nonatomic, copy) void (^onWarning)(NSInteger index);
// Warning dictionaries: title, subtitle, symbol. They lead the page, above the hero.
@property (nonatomic, copy) NSArray<NSDictionary *> *warnings;
// Card dictionaries: title, subtitle, symbol, pill (may be nil), pillNew.
@property (nonatomic, copy) NSArray<NSDictionary *> *cards;
// Real counts for the hero stats: features on, sections, changed.
@property (nonatomic, copy) NSArray<NSNumber *> *(^stats)(void);
- (void)refreshHeroOn:(BOOL)on;
- (void)refreshCards;
@end

static UILabel *homeLabel(NSString *text, UIFont *font, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    return label;
}

static UIView *homeCard(void) {
    UIView *card = [UIView new];
    card.backgroundColor = SGCardBackground();
    card.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.09].CGColor;
    card.layer.borderWidth = 1;
    card.layer.cornerRadius = 26;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.shadowColor = UIColor.blackColor.CGColor;
    card.layer.shadowOpacity = 0.35;
    card.layer.shadowRadius = 16;
    card.layer.shadowOffset = CGSizeMake(0, 8);
    return card;
}

static void homeHaptic(void) {
    if (SGEnabled(@"spotifyglass.haptics.controls"))
        [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
}

static CGFloat homeTextHeight(NSString *text, UIFont *font, CGFloat width) {
    if (!text.length) return 0;
    return ceil([text boundingRectWithSize:CGSizeMake(MAX(1, width), CGFLOAT_MAX)
                                   options:NSStringDrawingUsesLineFragmentOrigin
                                attributes:@{NSFontAttributeName: font} context:nil].size.height);
}

static UIFont *homeFont(CGFloat size, UIFontWeight weight) {
    UIFont *font = [UIFont systemFontOfSize:size weight:weight];
    return [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:font];
}

@implementation SGModHomeHeader {
    UIImageView *_logo;
    UILabel *_name, *_sub, *_heroHead, *_heroSub, *_statOn, *_statSections, *_statChanged;
    UILabel *_heroTitle, *_heroSubtitle;
    UIButton *_betaPill, *_infoButton;
    UITextField *_search;
    UIView *_heroCard, *_lookCard;
    SGSealToggle *_heroToggle;
    NSArray<UILabel *> *_chips;          // status chips in the look card
    NSArray<UIButton *> *_quickChips;    // real toggles in the hero
    NSArray<UIView *> *_cardViews;
    NSArray<UIView *> *_warningViews;
    CAGradientLayer *_wash;
    UIImageView *_ghost;
    UIImageView *_magnifier;
    UIButton *_clearSearch;
    CGFloat _searchBaseY;
    CGFloat _stickyShift;
    BOOL _searching;
    BOOL _didStagger;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    UIColor *secondary = [UIColor colorWithWhite:1 alpha:0.58];

    _logo = [[UIImageView alloc] initWithImage:SGTileImage(@"sparkles")];
    _logo.contentMode = UIViewContentModeScaleAspectFit;
    _logo.isAccessibilityElement = NO;
    _name = homeLabel(@"Flytify", homeFont(21, UIFontWeightHeavy), UIColor.whiteColor);
    _sub = homeLabel([NSString stringWithFormat:@"Mod settings \u00b7 version %s", SG_VERSION],
                     homeFont(12.5, UIFontWeightRegular), secondary);
    _betaPill = [UIButton buttonWithType:UIButtonTypeSystem];
    NSString *version = @(SG_VERSION);
    NSString *beta = [version containsString:@"beta."]
        ? [@"BETA " stringByAppendingString:[version componentsSeparatedByString:@"beta."].lastObject]
        : @"WHAT'S NEW";
    [_betaPill setTitle:beta forState:UIControlStateNormal];
    _betaPill.titleLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightHeavy];
    [_betaPill setTitleColor:SGPink() forState:UIControlStateNormal];
    _betaPill.backgroundColor = [SGPink() colorWithAlphaComponent:0.1];
    _betaPill.layer.borderColor = [SGPink() colorWithAlphaComponent:0.45].CGColor;
    _betaPill.layer.borderWidth = 1;
    _betaPill.layer.cornerRadius = 18;
    _betaPill.accessibilityLabel = @"What's new";
    [_betaPill addTarget:self action:@selector(betaTapped) forControlEvents:UIControlEventTouchUpInside];

    _wash = [CAGradientLayer layer];
    _wash.colors = @[(id)[SGPink() colorWithAlphaComponent:0.16].CGColor,
                     (id)[SGPink() colorWithAlphaComponent:0.05].CGColor,
                     (id)UIColor.clearColor.CGColor];
    _wash.locations = @[@0, @0.45, @1];
    [self.layer insertSublayer:_wash atIndex:0];

    _heroCard = homeCard();
    _heroCard.clipsToBounds = YES;
    _ghost = [[UIImageView alloc] initWithImage:SGTileImage(@"sparkles")];
    _ghost.contentMode = UIViewContentModeScaleAspectFit;
    _ghost.alpha = 0.10;
    _ghost.isAccessibilityElement = NO;
    [_heroCard addSubview:_ghost];
    NSMutableAttributedString *head = [[NSMutableAttributedString alloc]
        initWithString:@"Make Spotify " attributes:@{NSForegroundColorAttributeName: UIColor.whiteColor}];
    [head appendAttributedString:[[NSAttributedString alloc] initWithString:@"yours."
        attributes:@{NSForegroundColorAttributeName: SGPink()}]];
    _heroHead = [UILabel new];
    _heroHead.attributedText = head;
    _heroHead.font = homeFont(27, UIFontWeightHeavy);
    _heroHead.numberOfLines = 2;
    _heroSub = homeLabel(@"Accent colours, cleaner screens, lyrics your way. Every setting below is live.",
                         homeFont(13, UIFontWeightRegular), secondary);
    _heroSub.numberOfLines = 0;
    _statOn = homeLabel(@"0", homeFont(19, UIFontWeightHeavy), SGPink());
    _statSections = homeLabel(@"0", homeFont(19, UIFontWeightHeavy), UIColor.whiteColor);
    _statChanged = homeLabel(@"0", homeFont(19, UIFontWeightHeavy), UIColor.whiteColor);
    for (UIView *view in @[_heroHead, _heroSub, _statOn, _statSections, _statChanged])
        [_heroCard addSubview:view];
    for (NSString *text in @[@"features on", @"pages", @"changed"]) {
        UILabel *label = homeLabel(text, homeFont(11, UIFontWeightSemibold),
                                   [UIColor colorWithWhite:1 alpha:0.45]);
        label.tag = 41;
        [_heroCard addSubview:label];
    }
    // Quick chips: real redesign toggles, stored the moment they are tapped.
    NSArray<NSArray<NSString *> *> *quick = @[
        @[@"Home", @"spotifyglass.redesign.home.redesign"],
        @[@"Search", @"spotifyglass.redesign.search.redesign"],
        @[@"Library", @"spotifyglass.redesign.library.redesign"],
        @[@"Menu rows", SGKeyModMenuRows],
    ];
    NSMutableArray<UIButton *> *quickChips = [NSMutableArray array];
    for (NSArray<NSString *> *chip in quick) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        [button setTitle:chip[0] forState:UIControlStateNormal];
        button.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
        button.layer.cornerRadius = 20;
        button.titleLabel.lineBreakMode = NSLineBreakByClipping;
        button.layer.borderWidth = 1;
        button.accessibilityLabel = chip[0];
        objc_setAssociatedObject(button, @selector(quickChipTapped:), chip[1],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [button addTarget:self action:@selector(quickChipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [quickChips addObject:button];
        [_heroCard addSubview:button];
    }
    _quickChips = quickChips;
    [self refreshQuickChips];

    _lookCard = homeCard();
    UIImageView *lookBadge = [[UIImageView alloc] initWithImage:SGTileImage(@"sparkles")];
    lookBadge.contentMode = UIViewContentModeScaleAspectFit;
    lookBadge.tag = 42;
    _heroTitle = homeLabel(@"Redesigned UI", homeFont(17, UIFontWeightBold), UIColor.whiteColor);
    _heroSubtitle = homeLabel(@"Home, Search, Library, player and more.",
                              homeFont(12.5, UIFontWeightRegular), secondary);
    _heroSubtitle.numberOfLines = 2;
    _heroToggle = [SGSealToggle new];
    _heroToggle.accessibilityLabel = @"Redesigned UI";
    [_heroToggle addTarget:self action:@selector(heroToggled) forControlEvents:UIControlEventValueChanged];
    _infoButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_infoButton setImage:[UIImage systemImageNamed:@"info.circle"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightRegular]]
                 forState:UIControlStateNormal];
    _infoButton.tintColor = secondary;
    _infoButton.accessibilityLabel = @"About Redesigned UI";
    [_infoButton addTarget:self action:@selector(infoTapped) forControlEvents:UIControlEventTouchUpInside];
    NSMutableArray<UILabel *> *chips = [NSMutableArray array];
    for (NSString *text in @[@"Off",
                             [NSString stringWithFormat:@"iOS %@", UIDevice.currentDevice.systemVersion],
                             @"Restart to apply"]) {
        UILabel *chip = homeLabel(text, [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold],
                                  [UIColor colorWithWhite:1 alpha:0.72]);
        chip.textAlignment = NSTextAlignmentCenter;
        chip.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
        chip.clipsToBounds = YES;
        [chips addObject:chip];
        [_lookCard addSubview:chip];
    }
    _chips = chips;
    for (UIView *view in @[lookBadge, _heroTitle, _heroSubtitle, _infoButton, _heroToggle])
        [_lookCard addSubview:view];

    _search = [SGSearchField new];
    _search.backgroundColor = SGCardBackground();
    _search.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.08].CGColor;
    _search.layer.borderWidth = 1;
    _search.layer.cornerRadius = 26;
    _search.layer.cornerCurve = kCACornerCurveContinuous;
    _search.textColor = UIColor.whiteColor;
    _search.font = [UIFont systemFontOfSize:16];
    _search.tintColor = SGPink();
    _search.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"Search every setting"
        attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.42]}];
    _search.returnKeyType = UIReturnKeySearch;
    _search.autocorrectionType = UITextAutocorrectionTypeNo;
    _search.spellCheckingType = UITextSpellCheckingTypeNo;
    _search.clearButtonMode = UITextFieldViewModeNever;
    _clearSearch = [UIButton buttonWithType:UIButtonTypeSystem];
    [_clearSearch setImage:[UIImage systemImageNamed:@"xmark.circle.fill"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightRegular]]
                  forState:UIControlStateNormal];
    _clearSearch.tintColor = [UIColor colorWithWhite:1 alpha:0.45];
    _clearSearch.frame = CGRectMake(0, 0, 42, 42);
    _clearSearch.accessibilityLabel = @"Clear search";
    _clearSearch.hidden = YES;
    [_clearSearch addTarget:self action:@selector(clearSearchTapped) forControlEvents:UIControlEventTouchUpInside];
    _search.rightView = _clearSearch;
    _search.rightViewMode = UITextFieldViewModeWhileEditing;
    _search.delegate = self;
    _magnifier = [[UIImageView alloc] initWithImage:
        [UIImage systemImageNamed:@"magnifyingglass"
                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold]]];
    _magnifier.tintColor = [UIColor colorWithWhite:1 alpha:0.42];
    _magnifier.contentMode = UIViewContentModeCenter;
    _magnifier.frame = CGRectMake(0, 0, 20, 20);
    _search.leftView = _magnifier;
    _search.leftViewMode = UITextFieldViewModeAlways;
    [_search addTarget:self action:@selector(searchChanged) forControlEvents:UIControlEventEditingChanged];

    for (UIView *view in @[_logo, _name, _sub, _betaPill, _heroCard, _lookCard, _search])
        [self addSubview:view];
    return self;
}

- (void)setWarnings:(NSArray<NSDictionary *> *)warnings {
    _warnings = [warnings copy];
    for (UIView *view in _warningViews) [view removeFromSuperview];
    NSMutableArray<UIView *> *views = [NSMutableArray array];
    [_warnings enumerateObjectsUsingBlock:^(NSDictionary *warning, NSUInteger i, BOOL *stop) {
        UIView *view = homeCard();
        view.layer.borderColor = [UIColor.systemOrangeColor colorWithAlphaComponent:0.45].CGColor;
        UIImageView *badge = [[UIImageView alloc] initWithImage:SGTileImage(warning[@"symbol"] ?: @"exclamationmark.triangle.fill")];
        badge.contentMode = UIViewContentModeScaleAspectFit;
        badge.tag = 51;
        UILabel *title = homeLabel(warning[@"title"], homeFont(15.5, UIFontWeightBold), UIColor.systemOrangeColor);
        title.numberOfLines = 0;
        title.tag = 52;
        UILabel *sub = homeLabel(warning[@"subtitle"], homeFont(12.5, UIFontWeightRegular),
                                 [UIColor colorWithWhite:1 alpha:0.62]);
        sub.numberOfLines = 0;
        sub.tag = 53;
        UIImageView *chevron = [[UIImageView alloc] initWithImage:
            [UIImage systemImageNamed:@"chevron.right"
                    withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]]];
        chevron.tintColor = [UIColor colorWithWhite:1 alpha:0.35];
        chevron.contentMode = UIViewContentModeCenter;
        chevron.tag = 54;
        UIButton *tap = [UIButton buttonWithType:UIButtonTypeCustom];
        tap.tag = (NSInteger)i;
        tap.accessibilityLabel = warning[@"title"];
        tap.accessibilityHint = warning[@"subtitle"];
        [tap addTarget:self action:@selector(warningTapped:) forControlEvents:UIControlEventTouchUpInside];
        for (UIView *part in @[badge, title, sub, chevron, tap]) [view addSubview:part];
        [views addObject:view];
        [self addSubview:view];
    }];
    _warningViews = views;
    [self setNeedsLayout];
}

- (void)warningTapped:(UIButton *)button {
    homeHaptic();
    if (_onWarning) _onWarning(button.tag);
}

- (CGFloat)warningHeight:(NSDictionary *)warning width:(CGFloat)width {
    CGFloat textWidth = width - 74 - 34;
    CGFloat title = homeTextHeight(warning[@"title"], homeFont(15.5, UIFontWeightBold), textWidth);
    CGFloat sub = homeTextHeight(warning[@"subtitle"], homeFont(12.5, UIFontWeightRegular), textWidth);
    return MAX(76, 16 + title + (sub ? 3 + sub : 0) + 16);
}

- (NSInteger)quickChipRowsForWidth:(CGFloat)width {
    CGFloat x = 20;
    NSInteger rows = 1;
    for (UIButton *chip in _quickChips) {
        CGFloat chipWidth = ceil([[chip titleForState:UIControlStateNormal]
            sizeWithAttributes:@{NSFontAttributeName: chip.titleLabel.font}].width) + 36;
        if (x > 20 && x + chipWidth > width - 16) { rows++; x = 20; }
        x += chipWidth + 8;
    }
    return rows;
}

- (CGFloat)heroHeightForWidth:(CGFloat)width {
    CGFloat head = homeTextHeight(@"Make Spotify yours.", homeFont(27, UIFontWeightHeavy), width - 40);
    CGFloat sub = homeTextHeight(_heroSub.text, homeFont(13, UIFontWeightRegular), width - 60);
    CGFloat chips = [self quickChipRowsForWidth:width] * 40 + ([self quickChipRowsForWidth:width] - 1) * 9;
    return 18 + head + 6 + sub + 16 + 44 + 14 + chips + 16;
}

- (CGFloat)lookHeightForWidth:(CGFloat)width {
    CGFloat textWidth = width - 74 - 44 - 44;
    CGFloat title = homeTextHeight(_heroTitle.text, homeFont(17, UIFontWeightBold), textWidth);
    CGFloat sub = homeTextHeight(_heroSubtitle.text, homeFont(12.5, UIFontWeightRegular), textWidth);
    return MAX(104, 16 + title + 3 + sub + 12 + 24 + 14);
}

- (void)refreshQuickChips {
    for (UIButton *button in _quickChips) {
        NSString *key = objc_getAssociatedObject(button, @selector(quickChipTapped:));
        BOOL on = SGFlag(key, YES);
        button.backgroundColor = on ? SGPink() : [UIColor colorWithWhite:1 alpha:0.07];
        [button setTitleColor:on ? SGOnAccent() : [UIColor colorWithWhite:1 alpha:0.62]
                     forState:UIControlStateNormal];
        button.layer.borderColor = on ? UIColor.clearColor.CGColor
                                      : [UIColor colorWithWhite:1 alpha:0.1].CGColor;
        button.accessibilityValue = on ? @"On" : @"Off";
        button.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
    }
}

- (void)quickChipTapped:(UIButton *)button {
    homeHaptic();
    if (!UIAccessibilityIsReduceMotionEnabled()) {
        button.transform = CGAffineTransformMakeScale(0.92, 0.92);
        [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.45 initialSpringVelocity:0.6
                            options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ button.transform = CGAffineTransformIdentity; } completion:nil];
    }
    NSString *key = objc_getAssociatedObject(button, @selector(quickChipTapped:));
    SGSetEnabled(key, !SGFlag(key, YES));
    [self refreshQuickChips];
    [self refreshStats];
    if (_onChip) _onChip([button titleForState:UIControlStateNormal]);
}

- (void)refreshStats {
    NSArray<NSNumber *> *stats = _stats ? _stats() : nil;
    if (stats.count < 3) return;
    _statOn.text = stats[0].stringValue;
    _statSections.text = stats[1].stringValue;
    _statChanged.text = stats[2].stringValue;
}

- (void)setCards:(NSArray<NSDictionary *> *)cards {
    _cards = [cards copy];
    [self refreshCards];
}

- (void)refreshCards {
    for (UIView *view in _cardViews) [view removeFromSuperview];
    NSMutableArray<UIView *> *views = [NSMutableArray array];
    [_cards enumerateObjectsUsingBlock:^(NSDictionary *card, NSUInteger i, BOOL *stop) {
        UIView *view = homeCard();
        UIImageView *badge = [[UIImageView alloc] initWithImage:SGTileImage(card[@"symbol"])];
        badge.contentMode = UIViewContentModeScaleAspectFit;
        badge.tag = 43;
        UILabel *title = homeLabel(card[@"title"], homeFont(16.5, UIFontWeightBold), UIColor.whiteColor);
        title.numberOfLines = 2;
        title.tag = 44;
        UILabel *sub = homeLabel(card[@"subtitle"], homeFont(12.5, UIFontWeightRegular),
                                 [UIColor colorWithWhite:1 alpha:0.58]);
        sub.numberOfLines = 2;
        sub.tag = 45;
        UIButton *tap = [UIButton buttonWithType:UIButtonTypeCustom];
        tap.tag = (NSInteger)i;
        tap.accessibilityLabel = card[@"title"];
        tap.accessibilityHint = card[@"subtitle"];
        [tap addTarget:self action:@selector(cardTapped:) forControlEvents:UIControlEventTouchUpInside];
        [tap addTarget:self action:@selector(cardDown:) forControlEvents:UIControlEventTouchDown];
        [tap addTarget:self action:@selector(cardUp:) forControlEvents:
            UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        for (UIView *part in @[badge, title, sub, tap]) [view addSubview:part];
        NSString *pillText = card[@"pill"];
        if (pillText.length) {
            UILabel *pill = homeLabel(pillText, [UIFont systemFontOfSize:10.5 weight:UIFontWeightHeavy],
                                      [card[@"pillNew"] boolValue] ? SGOnAccent() : SGPink());
            pill.textAlignment = NSTextAlignmentCenter;
            pill.backgroundColor = [card[@"pillNew"] boolValue] ? SGPink()
                                                                : [UIColor colorWithWhite:1 alpha:0.08];
            pill.clipsToBounds = YES;
            pill.tag = 46;
            [view addSubview:pill];
        }
        [views addObject:view];
        [self addSubview:view];
    }];
    _cardViews = views;
    [self refreshStats];
    [self setNeedsLayout];
    if (!_didStagger && views.count && !UIAccessibilityIsReduceMotionEnabled()) {
        _didStagger = YES;
        [views enumerateObjectsUsingBlock:^(UIView *view, NSUInteger i, BOOL *stop) {
            view.alpha = 0;
            view.transform = CGAffineTransformMakeTranslation(0, 14);
            [UIView animateWithDuration:0.38 delay:MIN(i, 10) * 0.035
                                options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                             animations:^{
                                 view.alpha = 1;
                                 view.transform = CGAffineTransformIdentity;
                             } completion:nil];
        }];
    }
}

- (NSInteger)columnsForWidth:(CGFloat)width {
    return (width < 340 || SGAccessibilityTextSize()) ? 1 : 2;
}

- (CGFloat)cardHeight {
    return 122 * MIN(1.45, MAX(1, SGTextScale()));
}

- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat width = size.width > 0 ? size.width : 390;
    CGFloat inner = width - 32;
    CGFloat height = 8 + 54 + 16;                    // logo row
    if (!_searching) {
        for (NSDictionary *warning in _warnings) height += [self warningHeight:warning width:inner] + 12;
        height += [self heroHeightForWidth:inner] + 12 + [self lookHeightForWidth:inner] + 12;
    }
    height += 52 + 14;                               // search
    if (!_searching && _cardViews.count) {
        NSInteger columns = [self columnsForWidth:width];
        NSInteger rows = (_cardViews.count + columns - 1) / columns;
        height += rows * [self cardHeight] + (rows - 1) * 12 + 18;
    }
    return CGSizeMake(width, height);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat x = 16, width = self.bounds.size.width - 32;
    _wash.frame = CGRectMake(0, 0, self.bounds.size.width, 340);
    _logo.frame = CGRectMake(x, 8, 54, 54);
    [_betaPill sizeToFit];
    CGFloat pillWidth = _betaPill.bounds.size.width + 26;
    _betaPill.frame = CGRectMake(x + width - pillWidth, 17, pillWidth, 36);
    _name.frame = CGRectMake(x + 66, 14, width - 66 - pillWidth - 8, 26);
    _sub.frame = CGRectMake(x + 66, 40, width - 66 - pillWidth - 8, 18);

    __block CGFloat y = 8 + 54 + 16;
    _heroCard.hidden = _searching;
    _lookCard.hidden = _searching;
    [_warningViews enumerateObjectsUsingBlock:^(UIView *view, NSUInteger i, BOOL *stop) {
        view.hidden = self->_searching;
        if (self->_searching) return;
        CGFloat height = [self warningHeight:self->_warnings[i] width:width];
        view.frame = CGRectMake(x, y, width, height);
        [view viewWithTag:51].frame = CGRectMake(16, 15, 46, 46);
        CGFloat textWidth = width - 74 - 34;
        UILabel *title = (UILabel *)[view viewWithTag:52];
        CGFloat titleHeight = homeTextHeight(title.text, title.font, textWidth);
        title.frame = CGRectMake(74, 16, textWidth, titleHeight);
        UILabel *sub = (UILabel *)[view viewWithTag:53];
        sub.frame = CGRectMake(74, 16 + titleHeight + 3, textWidth,
                               homeTextHeight(sub.text, sub.font, textWidth));
        [view viewWithTag:54].frame = CGRectMake(width - 34, (height - 20) / 2, 20, 20);
        for (UIView *part in view.subviews)
            if ([part isKindOfClass:UIButton.class]) part.frame = view.bounds;
        y += height + 12;
    }];
    if (!_searching) {
        CGFloat heroHeight = [self heroHeightForWidth:width];
        _heroCard.frame = CGRectMake(x, y, width, heroHeight);
        _ghost.frame = CGRectMake(width - 124, 10, 104, 104);
        CGFloat headHeight = homeTextHeight(@"Make Spotify yours.", homeFont(27, UIFontWeightHeavy), width - 40);
        _heroHead.frame = CGRectMake(20, 18, width - 40, headHeight);
        CGFloat subHeight = homeTextHeight(_heroSub.text, homeFont(13, UIFontWeightRegular), width - 60);
        _heroSub.frame = CGRectMake(20, 18 + headHeight + 6, width - 60, subHeight);
        CGFloat statY = 18 + headHeight + 6 + subHeight + 16, statWidth = (width - 40) / 3;
        NSArray<UILabel *> *stats = @[_statOn, _statSections, _statChanged];
        NSMutableArray<UILabel *> *statLabels = [NSMutableArray array];
        for (UIView *view in _heroCard.subviews) if (view.tag == 41) [statLabels addObject:(UILabel *)view];
        [stats enumerateObjectsUsingBlock:^(UILabel *label, NSUInteger i, BOOL *stop) {
            label.frame = CGRectMake(20 + i * statWidth, statY, statWidth - 8, 24);
            if (i < statLabels.count)
                statLabels[i].frame = CGRectMake(20 + i * statWidth, statY + 24, statWidth - 8, 15);
        }];
        CGFloat chipX = 20, chipY = statY + 44 + 14;
        for (UIButton *chip in _quickChips) {
            CGFloat chipWidth = ceil([[chip titleForState:UIControlStateNormal]
                sizeWithAttributes:@{NSFontAttributeName: chip.titleLabel.font}].width) + 36;
            if (chipX > 20 && chipX + chipWidth > width - 16) { chipX = 20; chipY += 49; }
            chip.frame = CGRectMake(chipX, chipY, MIN(chipWidth, width - 40), 40);
            chipX += chipWidth + 9;
        }
        y += heroHeight + 12;

        CGFloat lookHeight = [self lookHeightForWidth:width];
        _lookCard.frame = CGRectMake(x, y, width, lookHeight);
        [_lookCard viewWithTag:42].frame = CGRectMake(16, 16, 46, 46);
        _heroToggle.frame = CGRectMake(width - 16 - 44, 18, 44, 44);
        _infoButton.frame = CGRectMake(width - 16 - 44 - 36, 24, 30, 31);
        CGFloat textWidth = width - 74 - 44 - 44;
        CGFloat titleHeight = homeTextHeight(_heroTitle.text, homeFont(17, UIFontWeightBold), textWidth);
        _heroTitle.frame = CGRectMake(74, 16, textWidth, titleHeight);
        _heroSubtitle.frame = CGRectMake(74, 16 + titleHeight + 3, textWidth,
                                         homeTextHeight(_heroSubtitle.text, homeFont(12.5, UIFontWeightRegular), textWidth));
        CGFloat lookChipX = 16;
        for (UILabel *chip in _chips) {
            [chip sizeToFit];
            CGFloat chipWidth = chip.bounds.size.width + 16;
            chip.frame = CGRectMake(lookChipX, lookHeight - 14 - 24, chipWidth, 24);
            chip.layer.cornerRadius = 12;
            lookChipX += chipWidth + 6;
        }
        y += lookHeight + 12;
    }
    _searchBaseY = y;
    _search.bounds = CGRectMake(0, 0, width, 52);
    _search.center = CGPointMake(x + width / 2, y + 26 + _stickyShift);
    [self bringSubviewToFront:_search];
    y += 52 + 14;

    NSInteger columns = [self columnsForWidth:self.bounds.size.width];
    CGFloat gap = 12, cardWidth = (width - (columns - 1) * gap) / columns;
    CGFloat cardHeight = [self cardHeight];
    [_cardViews enumerateObjectsUsingBlock:^(UIView *card, NSUInteger i, BOOL *stop) {
        card.hidden = self->_searching;
        if (self->_searching) return;
        CGFloat cardX = x + (i % columns) * (cardWidth + gap);
        CGFloat cardY = y + (i / columns) * (cardHeight + gap);
        card.frame = CGRectMake(cardX, cardY, cardWidth, cardHeight);
        [card viewWithTag:43].frame = CGRectMake(15, 14, 40, 40);
        UILabel *pill = (UILabel *)[card viewWithTag:46];
        if (pill) {
            [pill sizeToFit];
            CGFloat pillWidth = MIN(cardWidth - 90, pill.bounds.size.width + 18);
            pill.frame = CGRectMake(cardWidth - 14 - pillWidth, 14, pillWidth, 22);
            pill.layer.cornerRadius = 11;
        }
        UILabel *cardTitle = (UILabel *)[card viewWithTag:44];
        CGFloat titleHeight = MIN(46, ceil([cardTitle sizeThatFits:CGSizeMake(cardWidth - 30, CGFLOAT_MAX)].height));
        cardTitle.frame = CGRectMake(15, 64, cardWidth - 30, titleHeight);
        [card viewWithTag:45].frame = CGRectMake(15, 64 + titleHeight + 3, cardWidth - 30,
                                                 MAX(0, cardHeight - 64 - titleHeight - 10));
        for (UIView *part in card.subviews)
            if ([part isKindOfClass:UIButton.class]) part.frame = card.bounds;
    }];
}

- (void)refreshHeroOn:(BOOL)on {
    [_heroToggle setOn:on animated:NO];
    UILabel *chip = _chips.firstObject;
    chip.text = on ? @"On" : @"Off";
    chip.textColor = on ? SGPink() : [UIColor colorWithWhite:1 alpha:0.72];
    chip.backgroundColor = on ? [SGPink() colorWithAlphaComponent:0.16]
                              : [UIColor colorWithWhite:1 alpha:0.08];
    [self refreshQuickChips];
    [self refreshStats];
    [self setNeedsLayout];
}

- (void)heroToggled {
    if (_onHero) _onHero(_heroToggle.on);
}

- (void)infoTapped { if (_onInfo) _onInfo(); }
- (void)betaTapped { homeHaptic(); if (_onBeta) _onBeta(); }
- (void)cardTapped:(UIButton *)button { homeHaptic(); if (_onCard) _onCard(button.tag); }

- (void)cardDown:(UIButton *)button {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    [UIView animateWithDuration:0.16 animations:^{
        button.superview.transform = CGAffineTransformMakeScale(0.965, 0.965);
    }];
}

- (void)cardUp:(UIButton *)button {
    [UIView animateWithDuration:0.22 delay:0 usingSpringWithDamping:0.6 initialSpringVelocity:0.4
                        options:UIViewAnimationOptionAllowUserInteraction
                     animations:^{ button.superview.transform = CGAffineTransformIdentity; }
                     completion:nil];
}

- (void)applyStickySearchForOffset:(CGFloat)offset insetTop:(CGFloat)insetTop {
    // Stick under the nav bar once scrolled past; the pill is opaque, so cards pass under it.
    CGFloat shift = MAX(0, offset + insetTop + 8 - _searchBaseY);
    if (fabs(shift - _stickyShift) < 0.5) return;
    _stickyShift = shift;
    _search.layer.shadowColor = UIColor.blackColor.CGColor;
    _search.layer.shadowOpacity = shift > 0 ? 0.45 : 0;
    _search.layer.shadowRadius = 14;
    _search.layer.shadowOffset = CGSizeMake(0, 6);
    [self setNeedsLayout];
}

- (void)clearSearchTapped {
    _search.text = @"";
    [self searchChanged];
}

- (void)textFieldDidBeginEditing:(UITextField *)field {
    _search.layer.borderColor = [SGPink() colorWithAlphaComponent:0.65].CGColor;
    _search.layer.borderWidth = 1.5;
    _magnifier.tintColor = SGPink();
}

- (void)textFieldDidEndEditing:(UITextField *)field {
    _search.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.08].CGColor;
    _search.layer.borderWidth = 1;
    _magnifier.tintColor = [UIColor colorWithWhite:1 alpha:0.42];
}

- (void)searchChanged {
    _clearSearch.hidden = !_search.text.length;
    _searching = _search.text.length > 0;
    [self setNeedsLayout];
    if (_onSearch) _onSearch(_search.text ?: @"");
}

- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [field resignFirstResponder];
    return YES;
}

@end


static UIViewController *modSettingsPage(void) {
    // Opening the page is the only thing that asks; the cache keeps it to once every six hours.
    SGCheckForUpdate(NO);
    NSMutableArray<SGModSection *> *sections = [NSMutableArray array];
    // A build the lock screen cannot open leads the page, above the tweaks: it is the one thing here
    // that no switch can put right, and it is worth reading before anything else.
    SGModRow *signing = SGSigningWarningRow();
    NSMutableArray<SGModRow *> *warnings = [NSMutableArray arrayWithArray:SGEnvironmentWarningRows()];
    if (signing) [warnings insertObject:signing atIndex:0];
    // A free Apple ID's week runs out with no warning from iOS, so its date waits here too, not only under Mod.
    if (SGSigningWeekLong()) [warnings addObject:SGWithSymbol(SGSigningExpiryRow(), @"clock.badge.exclamationmark")];
    if (warnings.count) [sections addObject:SGSection(nil, warnings)];

    // The rows of one look are asked again as Redesigned UI is flipped, so the page shows what the restart brings.
    BOOL (^redesigned)(void) = ^BOOL { return SGRedesignedUIStored(); };
    BOOL (^native)(void) = ^BOOL { return !SGRedesignedUIStored(); };

    // The header's hero card and quick-access grid lead to these, so the section itself only
    // shows while searching, where every row has to be findable by name.
    SGModSection *look = SGNotedSection(@"Look", @[
        SGRedesignedUIRow(),
        pageRow(@"Appearance", @"Accent, AMOLED, font and icon", @"paintpalette.fill",
                ^UIViewController *{ return SGAppearancePage(); }),
        pageRow(@"Tab bar", @"Choose and order your tabs", @"rectangle.bottomthird.inset.filled",
                ^UIViewController *{ return SGNavbarPage(); }),
        pageRow(@"Player", @"Controls, artwork and gestures", @"play.fill",
                ^UIViewController *{ return SGPlayerSettingsPage(); }),
        pageRow(@"Lyrics", @"Sources, translation and Sing", @"quote.bubble.fill",
                ^UIViewController *{ return SGLyricsSettingsPage(); }),
    ], SGRestartNote);
    look.searchOnly = YES;
    [sections addObject:look];

    // Home & Library holds only the native look's switches; the redesign has a page per screen instead.
    SGModRow *albums = pageRow(@"Albums", @"Album pages in the redesign", @"square.stack.fill",
                               ^UIViewController *{ return SGRAlbumSettingsPage(); });
    albums.visible = redesigned;
    SGModRow *artists = pageRow(@"Artists", @"Artist pages in the redesign", @"music.mic",
                                ^UIViewController *{ return SGRArtistSettingsPage(); });
    artists.visible = redesigned;
    SGModRow *home = pageRow(@"Home & Library", @"Home and library in the native look", @"house.fill",
                             ^UIViewController *{ return SGHomeSettingsPage(); });
    home.visible = native;
    SGModRow *redesignedHome = pageRow(@"Home", @"Home in the redesign", @"house.fill",
                                       ^UIViewController *{ return SGRHomeSettingsPage(); });
    redesignedHome.visible = redesigned;
    SGModRow *search = pageRow(@"Search", @"Search in the redesign", @"magnifyingglass",
                               ^UIViewController *{ return SGRSearchSettingsPage(); });
    search.visible = redesigned;
    search.isNew = YES;
    SGModRow *library = pageRow(@"Library", @"Your Library in the redesign", @"books.vertical.fill",
                                ^UIViewController *{ return SGRLibrarySettingsPage(); });
    library.visible = redesigned;
    library.isNew = YES;
    SGModRow *contextMenus = pageRow(@"Context menus", @"Long-press menus in the redesign", @"ellipsis.circle.fill",
                                     ^UIViewController *{ return SGRContextMenuSettingsPage(); });
    contextMenus.visible = redesigned;
    contextMenus.isNew = YES;
    SGModRow *queue = pageRow(@"Queue", @"The queue sheet in the redesign", @"text.line.first.and.arrowtriangle.forward",
                              ^UIViewController *{ return SGRQueueSettingsPage(); });
    queue.visible = redesigned;
    queue.isNew = YES;
    [sections addObject:SGSection(@"Screens", @[redesignedHome, search, library, contextMenus, queue, home, albums, artists])];

    // Sing and the audio effects work on the sound, so both looks have them; Audio effects says how many are on.
    SGModRow *sing = pageRow(@"Karaoke", @"Vocals turned down while a song plays", @"mic.fill",
                             ^UIViewController *{ return SGSingSettingsPage(); });
    SGModRow *audioEffects = pageRow(@"Audio effects", @"EQ, speed and pitch", @"slider.vertical.3",
                                     ^UIViewController *{ return SGDSPSettingsPage(); });
    audioEffects.value = ^NSString *{ return SGDSPSummary(); };
    // Spatial voice is Sing's too, and shows where the iPhone reads headphone motion, as on Sing's page.
    SGModRow *spatial = pageRow(@"Spatial voice", @"Vocals held in front as your head turns", @"person.wave.2.fill",
                                ^UIViewController *{ return SGSpatialVoiceSettingsPage(); });
    spatial.visible = ^BOOL { return SGSingSpatialAvailable(); };
    // AutoMix sets Spotify's own Automix and Crossfade, which its player does under either look.
    SGModRow *autoMix = pageRow(@"AutoMix", @"Crossfade between songs", @"arrow.triangle.merge",
                                ^UIViewController *{ return SGAutoMixSettingsPage(); });
    autoMix.value = ^NSString *{ return SGAutoMixSummary(); };
    NSMutableArray<SGModRow *> *features = [NSMutableArray arrayWithObjects:sing, spatial, audioEffects, autoMix, nil];
    // The Live Activity works under both looks, where ActivityKit's card does.
    if (@available(iOS 17.0, *)) {
        SGModRow *liveActivity = pageRow(@"Live Activity", @"Player on the lock screen", @"iphone",
                                         ^UIViewController *{ return SGLiveActivitySettingsPage(); });
        [features addObject:liveActivity];
    }
    SGModRow *localFiles = pageRow(@"Local files", @"Play music files you own", @"folder.fill",
                ^UIViewController *{ return SGLocalFilesPage(); });
    localFiles.isNew = YES;
    [features addObject:localFiles];
    SGModRow *mods = pageRow(@"Mods", @"Marketplace, My Mods and Create your own", @"puzzlepiece.extension.fill",
                ^UIViewController *{ return SGModsPage(); });
    mods.isNew = YES;
    [features addObject:mods];
    [features addObjectsFromArray:@[
        pageRow(@"AirPods gestures", @"Nod and shake to control playback", @"airpods",
                ^UIViewController *{ return SGHeadGesturesSettingsPage(); }),
        pageRow(@"Listening stats", @"Top songs, artists and albums", @"chart.bar.fill",
                ^UIViewController *{ return SGListeningStatsPage(); }),
    ]];
    [sections addObject:SGSection(@"Features", features)];

    SGModRow *mod = pageRow(@"Mod", @"Updates, backup and links", @"info.circle",
                            ^UIViewController *{ return SGAboutPage(); });
    mod.value = ^NSString *{ return @(SG_VERSION); };
    [sections addObjectsFromArray:@[
        SGSection(@"System", @[
            pageRow(@"Lock screen", @"Widgets and lock screen lyrics", @"lock.iphone",
                    ^UIViewController *{ return SGLockScreenWidgetPage(); }),
            // Vibrations hook Spotify's own controls and its audio, so they answer under either look.
            pageRow(@"Vibrations", @"Haptics that follow the music", @"waveform",
                    ^UIViewController *{ return SGVibrationsSettingsPage(); }),
            pageRow(@"Premium, ads & privacy", @"Premium spoof, ads, upsells and tracking", @"hand.raised.fill",
                    ^UIViewController *{ return SGAdsSettingsPage(); }),
        ]),
        SGSection(@"Advanced", @[
            pageRow(@"Labs", @"Unfinished tweaks", @"testtube.2",
                    ^UIViewController *{ return SGLabsPage(); }),
            pageRow(@"All flags", @"Every Spotify flag, searchable", @"flag.fill",
                    ^UIViewController *{ return SGAllFlagsPage(); }),
            devModeRow(),
        ]),
        SGSection(nil, @[mod]),
    ]];
    // Flytify home: the header's cards are the sections. The table below only joins while
    // searching (every row findable, section-labeled), except warnings, which always show.
    // Warnings lead in the header itself (above the hero); their table section only
    // joins while searching, so they never repeat under the cards.
    for (SGModSection *section in sections) section.searchOnly = YES;
    SGModPage *page = [[SGModPage alloc] initWithTitle:@"Flytify" intro:nil sections:sections footer:nil];
    page.tiles = YES;
    page.showsDone = NO;   // the root: no Done pill

    // Cards are the same page rows the sections carry, in section order, minus the
    // Redesigned UI row (the hero card is that switch). Visibility follows the stored look.
    NSMutableArray<SGModRow *> *cardRows = [NSMutableArray array];
    for (SGModSection *section in sections) {
        for (SGModRow *row in section.rows)
            if (row.page && ![row.title isEqualToString:@"Redesigned UI"]) [cardRows addObject:row];
    }
    NSArray<SGModRow *> *allCardRows = [cardRows copy];
    NSArray<SGModRow *> *(^visibleCards)(void) = ^NSArray<SGModRow *> *{
        NSMutableArray<SGModRow *> *visible = [NSMutableArray array];
        for (SGModRow *row in allCardRows)
            if (!row.visible || row.visible()) [visible addObject:row];
        return visible;
    };

    SGModRow *hero = SGRedesignedUIRow();
    SGModHomeHeader *header = [SGModHomeHeader new];
    __weak SGModPage *weakPage = page;
    __weak SGModHomeHeader *weakHeader = header;
    void (^refreshCards)(void) = ^{
        NSMutableArray<NSDictionary *> *cards = [NSMutableArray array];
        for (SGModRow *row in visibleCards()) {
            NSString *pill = row.isNew ? @"NEW" : (row.value ? row.value() : nil);
            [cards addObject:@{
                @"title": row.title ?: @"",
                @"subtitle": row.subtitle ?: @"",
                @"symbol": row.symbol ?: SGSymbolForTitle(row.title),
                @"pill": pill ?: @"",
                @"pillNew": @(row.isNew),
            }];
        }
        weakHeader.cards = cards;
    };
    header.stats = ^NSArray<NSNumber *> *{
        __block NSInteger on = 0, changed = 0;
        NSMutableSet<NSString *> *seen = [NSMutableSet set];
        void (^count)(NSString *, BOOL, BOOL) = ^(NSString *key, BOOL fallback, BOOL inverted) {
            if (!key || [seen containsObject:key]) return;
            [seen addObject:key];
            BOOL shown = SGFlag(key, fallback) != inverted;
            BOOL shownDefault = fallback != inverted;
            if (shown) on++;
            if (shown != shownDefault) changed++;
        };
        for (SGModSection *section in sections) for (SGModRow *row in section.rows) {
            if (!row.key || row.page || row.flag) continue;
            if (row.visible && !row.visible()) continue;
            count(row.key, row.defaultOn, row.inverted);
        }
        // The hero quick chips are real toggles too, default on, not in the sections above.
        for (NSString *key in @[@"spotifyglass.redesign.home.redesign",
                                @"spotifyglass.redesign.search.redesign",
                                @"spotifyglass.redesign.library.redesign", SGKeyModMenuRows])
            count(key, YES, NO);
        return @[@(on), @(visibleCards().count), @(changed)];
    };
    header.onSearch = ^(NSString *text) {
        [weakPage applySearchText:text];
        [weakPage.view setNeedsLayout];
    };
    header.onHero = ^(BOOL on) {
        SGSetEnabled(hero.key, on);
        if (hero.changed) hero.changed(on);
        [weakHeader refreshHeroOn:SGFlag(hero.key, hero.defaultOn)];
        refreshCards();
        [weakPage refreshVisibility];
        [weakPage.view setNeedsLayout];
    };
    header.onInfo = ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:hero.title
            message:hero.info preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [weakPage presentViewController:alert animated:YES completion:nil];
    };
    header.onBeta = ^{ SGShowWhatsNew(); };
    {
        NSMutableArray<NSDictionary *> *warningCards = [NSMutableArray array];
        for (SGModRow *row in warnings)
            [warningCards addObject:@{@"title": row.title ?: @"", @"subtitle": row.subtitle ?: @"",
                                      @"symbol": row.symbol ?: @"exclamationmark.triangle.fill"}];
        header.warnings = warningCards;
    }
    header.onWarning = ^(NSInteger index) {
        if (index < 0 || index >= (NSInteger)warnings.count) return;
        SGModRow *row = warnings[(NSUInteger)index];
        if (row.action) row.action();
        else if (row.page) SGShowPage(weakPage, row.page());
    };
    header.onChip = ^(NSString *title) { [weakPage noteRestartChange:title]; };
    header.onCard = ^(NSInteger index) {
        NSArray<SGModRow *> *visible = visibleCards();
        if (index < 0 || index >= (NSInteger)visible.count) return;
        UIViewController *target = visible[(NSUInteger)index].page();
        if ([target isKindOfClass:SGModPage.class]) {
            ((SGModPage *)target).pageIndex = index + 1;
            ((SGModPage *)target).pageTotal = (NSInteger)visible.count;
        }
        if (weakPage.navigationController)
            [weakPage.navigationController pushViewController:target animated:YES];
        else SGShowPage(weakPage, target);
    };
    page.refreshHeader = ^{
        [header refreshHeroOn:SGFlag(hero.key, hero.defaultOn)];
        refreshCards();
    };
    refreshCards();
    [header refreshHeroOn:SGFlag(hero.key, hero.defaultOn)];
    page.homeHeader = header;
    return page;
}

#pragma mark - row in the settings list and the side drawer

// The last row of Spotify's settings list, chevron and all, or the first of the side drawer's,
// drawn like the drawer's own rows: no chevron, icon and title 4pt further in.
@interface SGModSettingsRow : UIControl
@property (nonatomic) BOOL drawer;
// The Marketplace row under Mod Settings in the drawer: same row, bag icon, opens
// the Mod tab Marketplace directly.
@property (nonatomic, readonly) BOOL marketplace;
- (instancetype)initWithMarketplace:(BOOL)marketplace;
@end

@implementation SGModSettingsRow {
    UIImageView *_icon;
    UILabel *_title;
    UIImageView *_chevron;
}

- (instancetype)initWithFrame:(CGRect)frame {
    return [self initWithMarketplace:NO];
}

- (instancetype)initWithMarketplace:(BOOL)marketplace {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _marketplace = marketplace;
    _icon = SGSymbolView(marketplace ? @"bag" : @"slider.horizontal.3", 20,
                         UIImageSymbolWeightRegular, 24);
    _title = [UILabel new];
    _title.text = marketplace ? @"Marketplace" : @"Mod Settings";
    _title.textColor = UIColor.whiteColor;
    _chevron = SGSymbolView(@"chevron.right", 11, UIImageSymbolWeightSemibold, 12);
    for (UIView *v in @[_icon, _title, _chevron]) [self addSubview:v];
    [self addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _title.font = SGSpotifyListFont();
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height, lead = self.drawer ? 4 : 0;
    _icon.frame = CGRectMake(12 + lead, (height - 24) / 2, 24, 24);
    _title.frame = CGRectMake(48 + lead, 0, width - 96, height);
    _chevron.frame = CGRectMake(width - 24, (height - 12) / 2, 12, 12);
    _chevron.hidden = self.drawer;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.5 : 1;
}

static UINavigationController *navigationIn(UIViewController *page) {
    if ([page isKindOfClass:UINavigationController.class]) return (UINavigationController *)page;
    for (UIViewController *child in page.childViewControllers) {
        UINavigationController *found = navigationIn(child);
        if (found) return found;
    }
    return nil;
}

// The drawer is presented over the app, so its row closes it first and pushes onto the stack it
// was covering, the way the drawer's own rows open their pages.
- (void)open {
    UIViewController *owner = nil;
    for (UIResponder *r = self; r && !owner; r = r.nextResponder) {
        if ([r isKindOfClass:UIViewController.class]) owner = (UIViewController *)r;
    }
    if (!owner) owner = SGTopController();
    if (!owner) return;
    UIViewController *page = self.marketplace ? SGModsPage() : modSettingsPage();
    UIViewController *presenting = self.drawer ? owner.presentingViewController : nil;
    if (!presenting) {
        SGShowPage(owner, page);
        return;
    }
    [presenting dismissViewControllerAnimated:YES completion:^{
        SGShowPage(navigationIn(presenting).topViewController ?: presenting, page);
    }];
}

@end

// Flytify's own Your plan row, for Spotify versions whose drawer and settings no longer show
// one to relabel (9.2.x): the drawer's row is an icon, "Your plan" and a gray Flytify pill, the
// settings row an icon tile, "Flytify" over "Your plan" and a chevron, both drawn like the rows
// around them. Display only: tapping says the account keeps its own plan, nothing is faked.
// The drawer's own plan row carries Spotify's mark, a white disc with three black arcs, drawn
// here because no SF Symbol is that mark and the bundle ships no logo asset.
@interface SGPlanIcon : UIView
@end

@implementation SGPlanIcon
- (void)drawRect:(CGRect)rect {
    CGFloat side = MIN(rect.size.width, rect.size.height);
    CGRect disc = CGRectMake((rect.size.width - side) / 2, (rect.size.height - side) / 2, side, side);
    [UIColor.whiteColor setFill];
    [[UIBezierPath bezierPathWithOvalInRect:disc] fill];
    [UIColor.blackColor setStroke];
    CGPoint center = CGPointMake(CGRectGetMidX(disc), CGRectGetMidY(disc) + side * 0.16);
    for (NSInteger i = 0; i < 3; i++) {
        CGFloat radius = side * (0.34 - i * 0.11);
        UIBezierPath *arc = [UIBezierPath bezierPathWithArcCenter:center radius:radius
            startAngle:M_PI * 1.18 endAngle:M_PI * 1.82 clockwise:YES];
        arc.lineWidth = MAX(1.4, side * 0.075);
        arc.lineCapStyle = kCGLineCapRound;
        [arc stroke];
    }
}
@end

@interface SGPlanRow : UIControl
@property (nonatomic) BOOL drawer;
@end

@implementation SGPlanRow {
    UIView *_tile;
    UIImageView *_icon;
    SGPlanIcon *_planIcon;
    UILabel *_title;
    UILabel *_subtitle;
    UILabel *_pill;
    UIImageView *_chevron;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _tile = [UIView new];
    _tile.backgroundColor = [UIColor colorWithWhite:0.16 alpha:1];
    _tile.layer.cornerRadius = 8;
    _icon = SGSymbolView(@"music.note", 20, UIImageSymbolWeightRegular, 24);
    _planIcon = [SGPlanIcon new];
    _planIcon.backgroundColor = UIColor.clearColor;
    _title = [UILabel new];
    _title.textColor = UIColor.whiteColor;
    _subtitle = [UILabel new];
    _subtitle.text = @"Your plan";
    _subtitle.textColor = UIColor.systemGrayColor;
    _subtitle.font = [UIFont systemFontOfSize:11];
    _pill = [UILabel new];
    _pill.text = @"Flytify";
    _pill.textColor = UIColor.blackColor;
    _pill.backgroundColor = [UIColor colorWithWhite:0.72 alpha:1];
    _pill.textAlignment = NSTextAlignmentCenter;
    _pill.layer.cornerRadius = 7;
    _pill.layer.masksToBounds = YES;
    _chevron = SGSymbolView(@"chevron.right", 11, UIImageSymbolWeightSemibold, 12);
    for (UIView *v in @[_tile, _icon, _planIcon, _title, _subtitle, _pill, _chevron]) [self addSubview:v];
    [self addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _title.font = SGSpotifyListFont();
    _pill.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    if (self.drawer) {
        _title.text = @"Your plan";
        _tile.hidden = _subtitle.hidden = _chevron.hidden = _icon.hidden = YES;
        _pill.hidden = _planIcon.hidden = NO;
        _planIcon.frame = CGRectMake(16, (height - 24) / 2, 24, 24);
        _title.frame = CGRectMake(52, 0, width - 140, height);
        // The small gray pill Spotify's own row carries, not a wide capsule.
        _pill.frame = CGRectMake(width - 84, (height - 24) / 2, 68, 24);
    } else {
        _title.text = @"Flytify";
        _tile.hidden = _subtitle.hidden = _chevron.hidden = _icon.hidden = NO;
        _planIcon.hidden = YES;
        _pill.hidden = YES;
        _tile.frame = CGRectMake(12, (height - 40) / 2, 40, 40);
        _icon.frame = CGRectMake(20, (height - 24) / 2, 24, 24);
        _title.frame = CGRectMake(64, 8, width - 112, 22);
        _subtitle.frame = CGRectMake(64, 30, width - 112, 16);
        _chevron.frame = CGRectMake(width - 24, (height - 12) / 2, 12, 12);
    }
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.5 : 1;
}

- (void)open {
    UIViewController *owner = nil;
    for (UIResponder *r = self; r && !owner; r = r.nextResponder) {
        if ([r isKindOfClass:UIViewController.class]) owner = (UIViewController *)r;
    }
    if (!owner) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Flytify"
        message:@"Your Spotify account keeps its own plan." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [owner presentViewController:alert animated:YES completion:nil];
}

@end

// The tab bar's controller holds no stack itself; the selected tab's sits among its parent's children.
void SGOpenModSettings(UIView *source) {
    UIViewController *owner = nil;
    for (UIResponder *r = source; r && !owner; r = r.nextResponder) {
        if ([r isKindOfClass:UIViewController.class]) owner = (UIViewController *)r;
    }
    UINavigationController *nav = nil;
    for (UIViewController *page = owner; page && !nav; page = page.parentViewController) nav = navigationIn(page);
    SGShowPage(nav.topViewController ?: SGTopController(), modSettingsPage());
}

// The plan pill's own words, and the words a plan row may carry beside its title. Display text
// only: the account and its plan are untouched, whatever the pill reads.
static NSString *planTrimmed(NSString *text) {
    return [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static BOOL isSpotifyPlanText(NSString *text) {
    NSString *trimmed = planTrimmed(text);
    return [trimmed isEqualToString:@"Spotify Free"] || [trimmed isEqualToString:@"Spotify Premium"] ||
           [trimmed hasPrefix:@"Spotify Premium "] || [trimmed hasPrefix:@"Spotify Free "];
}

static BOOL isPlanPillText(NSString *text) {
    NSString *trimmed = planTrimmed(text);
    return isSpotifyPlanText(trimmed) || [trimmed isEqualToString:@"Free"] ||
           [trimmed isEqualToString:@"Premium"] || [trimmed hasPrefix:@"Premium "];
}

// What a view says, however Spotify drew it: a label's text or attributed text, a button's
// title, an accessibility label (a cell may carry "Your plan, Spotify Free" as one), or a
// text-bearing Element/Encore view that is no UILabel at all. The old scan read UILabel.text
// only, inside the list only, on layout only; a cell filled after the last layout, or drawn
// by a non-label, left both rows standing and the pill still reading Spotify Free.
static NSString *planTextOf(UIView *view) {
    if ([view isKindOfClass:UILabel.class]) {
        UILabel *label = (UILabel *)view;
        return label.text.length ? label.text : label.attributedText.string;
    }
    if ([view isKindOfClass:UIButton.class]) return ((UIButton *)view).currentTitle;
    NSString *name = NSStringFromClass(view.class);
    if ([name containsString:@"Label"] || [name containsString:@"Text"] ||
        [name containsString:@"Encore"] || [name containsString:@"Element"]) {
        if ([view respondsToSelector:@selector(text)]) {
            NSMethodSignature *signature = [view methodSignatureForSelector:@selector(text)];
            if (signature && signature.numberOfArguments == 2 &&
                signature.methodReturnType[0] == '@') {
                @try {
                    id text = ((id (*)(id, SEL))objc_msgSend)(view, @selector(text));
                    if ([text isKindOfClass:NSString.class]) return text;
                } @catch (NSException *e) { return nil; }
            }
        }
    }
    if (view.isAccessibilityElement || [view isKindOfClass:UICollectionViewCell.class] ||
        [view isKindOfClass:UITableViewCell.class] || [view isKindOfClass:UIControl.class])
        return view.accessibilityLabel;
    return nil;
}

static BOOL inOwnPlanRow(UIView *view) {
    for (UIView *up = view; up; up = up.superview) {
        if ([up isKindOfClass:SGPlanRow.class] || [up isKindOfClass:SGModSettingsRow.class]) return YES;
    }
    return NO;
}

static void setPlanText(UIView *view) {
    if ([view isKindOfClass:UILabel.class]) {
        UILabel *label = (UILabel *)view;
        if (label.attributedText.length && !label.text.length) {
            NSMutableAttributedString *text = [label.attributedText mutableCopy];
            [text replaceCharactersInRange:NSMakeRange(0, text.length) withString:@"Flytify"];
            label.attributedText = text;
        } else {
            label.text = @"Flytify";
        }
        return;
    }
    if ([view respondsToSelector:@selector(setText:)]) {
        NSMethodSignature *signature = [view methodSignatureForSelector:@selector(setText:)];
        // Argument must really be an object: a setText: taking a BOOL/number would
        // receive a truncated pointer. Guarded, so a foreign Element view that
        // throws on the send cannot take the drawer down with it.
        if (signature && signature.numberOfArguments == 3 &&
            signature.methodReturnType[0] == 'v' &&
            [signature getArgumentTypeAtIndex:2][0] == '@') {
            @try {
                ((void (*)(id, SEL, id))objc_msgSend)(view, @selector(setText:), @"Flytify");
            } @catch (NSException *e) {}
        }
    }
}

// The plan is named in the drawer's pill and in Settings. Both read Flytify instead: the app
// running is the mod, whatever the plan. A bare "Free"/"Premium" is rewritten only inside a
// cell that also says "Your plan", so the same words elsewhere are left alone; the Spotify-
// prefixed pill is rewritten wherever this walk reaches. Cells recycle and Spotify rewrites
// the label when it fills one, so this runs on layout, on appear and on the retries below,
// and the UILabel hook further down catches the text before it is ever drawn.
static void relabelPlanBadge(UIView *hierarchy) {
    if (!hierarchy) return;
    NSMutableArray<UIView *> *cells = [NSMutableArray array];
    SGForEachView(hierarchy, ^(UIView *v) {
        if (inOwnPlanRow(v)) return;
        if ([v isKindOfClass:UICollectionViewCell.class] || [v isKindOfClass:UITableViewCell.class])
            [cells addObject:v];
        if (isSpotifyPlanText(planTextOf(v))) setPlanText(v);
    });
    for (UIView *cell in cells) {
        __block BOOL titled = NO;
        SGForEachView(cell, ^(UIView *v) {
            if ([planTrimmed(planTextOf(v)) isEqualToString:@"Your plan"]) titled = YES;
        });
        if (!titled) continue;
        SGForEachView(cell, ^(UIView *v) {
            if (!inOwnPlanRow(v) && isPlanPillText(planTextOf(v))) setPlanText(v);
        });
    }
}

// Whether Spotify's own Your plan row is in this hierarchy, by whatever its views say,
// ignoring the mod's rows. A bare "Flytify" no longer counts: the mod's own row and other
// Flytify text proved nothing about Spotify's row being there.
static BOOL spotifyPlanRowIn(UIView *hierarchy) {
    if (!hierarchy) return NO;
    __block BOOL found = NO;
    SGForEachView(hierarchy, ^(UIView *v) {
        if (found || inOwnPlanRow(v)) return;
        NSString *text = planTrimmed(planTextOf(v));
        found = [text isEqualToString:@"Your plan"] || [text hasPrefix:@"Your plan,"] ||
                [text hasPrefix:@"Your plan "] || isSpotifyPlanText(text);
    });
    return found;
}

// Where the drawer's own plan row belongs when Spotify shows none: under the profile card,
// above Listening stats, the place Spotify's row sits. Found by that row's title among the
// visible cells; the cells from there down are shifted a row's height to make room.
static CGFloat planAnchorIn(UICollectionView *list) {
    for (UICollectionViewCell *cell in list.visibleCells) {
        __block BOOL stats = NO;
        SGForEachView(cell, ^(UIView *v) {
            if ([planTrimmed(planTextOf(v)) isEqualToString:@"Listening stats"]) stats = YES;
        });
        if (stats) return cell.frame.origin.y;
    }
    NSNumber *cached = objc_getAssociatedObject(list, &kPlanAnchorKey);
    return cached ? cached.doubleValue : -1;
}

static void resetPlanShift(UICollectionView *list) {
    for (UICollectionViewCell *cell in list.visibleCells) {
        if (cell.transform.ty == kRowHeight && cell.transform.a == 1 && cell.transform.d == 1)
            cell.transform = CGAffineTransformIdentity;
    }
}

// The Mod Settings row and, where Spotify shows no Your plan row of its own, Flytify's: at
// the top of the drawer with the plan row anchored under the profile card, or at the top of
// the settings list with Mod Settings at its end. Insets make room, added again whenever
// Spotify resets them, and taken back when Spotify's own plan row turns up and ours goes.
static void placeRows(UICollectionView *list) {
    SGModSettingsRow *row = objc_getAssociatedObject(list, &kRowKey);
    SGModSettingsRow *market = objc_getAssociatedObject(list, &kMarketRowKey);
    SGPlanRow *plan = objc_getAssociatedObject(list, &kPlanRowKey);
    if (!row && !plan && !market) {
        resetPlanShift(list);
        return;
    }
    BOOL drawer = row ? row.drawer : plan.drawer;
    CGFloat width = list.bounds.size.width, bottom = list.contentSize.height;
    if (!isfinite(width) || !isfinite(bottom) || width <= 0) return;
    CGFloat anchor = drawer && plan ? planAnchorIn(list) : -1;
    if (anchor >= 0)
        objc_setAssociatedObject(list, &kPlanAnchorKey, @(anchor), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    BOOL anchored = anchor >= 0;
    if (row) {
        SGAdoptFonts(list, row);
        BOOL hidden = !drawer && bottom <= 0;
        if (row.hidden != hidden) row.hidden = hidden;
        // Drawer order from the top: Mod Settings, Marketplace under it, then the
        // plan row where Spotify shows none of its own, then the profile card.
        CGFloat rowsAbove = (market ? 2 : 1) + (plan && !anchored ? 1 : 0);
        CGRect frame = CGRectMake(0, drawer ? -rowsAbove * kRowHeight : bottom,
                                  width, kRowHeight);
        if (!CGRectEqualToRect(row.frame, frame)) row.frame = frame;
    }
    if (market && drawer) {
        SGAdoptFonts(list, market);
        market.hidden = NO;
        CGFloat rowsAbove = 1 + (plan && !anchored ? 1 : 0);
        CGRect frame = CGRectMake(0, -rowsAbove * kRowHeight, width, kRowHeight);
        if (!CGRectEqualToRect(market.frame, frame)) market.frame = frame;
    }
    if (plan) {
        SGAdoptFonts(list, plan);
        BOOL hidden = !drawer && bottom <= 0;
        if (plan.hidden != hidden) plan.hidden = hidden;
        CGRect frame = CGRectMake(0, anchored ? anchor : -kRowHeight, width, kRowHeight);
        if (!CGRectEqualToRect(plan.frame, frame)) plan.frame = frame;
    }
    if (drawer && plan && anchored) {
        for (UICollectionViewCell *cell in list.visibleCells) {
            BOOL shift = cell.frame.origin.y >= anchor - 1;
            if (shift && cell.transform.ty == 0 && cell.transform.a == 1 && cell.transform.d == 1)
                cell.transform = CGAffineTransformMakeTranslation(0, kRowHeight);
            else if (!shift && cell.transform.ty == kRowHeight && cell.transform.a == 1 &&
                     cell.transform.d == 1)
                cell.transform = CGAffineTransformIdentity;
        }
    } else {
        resetPlanShift(list);
    }

    CGFloat top = (drawer && row ? kRowHeight : 0) + (drawer && market ? kRowHeight : 0)
        + (plan && !anchored ? kRowHeight : 0);
    CGFloat below = (!drawer && row ? kRowHeight : 0) + (anchored && plan ? kRowHeight : 0);
    // Inset accounting by delta, never by re-adding: during the drawer animation
    // Spotify adjusts contentInset on layout passes of its own, and the old code
    // treated any inset that differed from the one it last applied as fresh --
    // adding the rows' height again on every pass, growing the inset without
    // bound until layout never settled. Now Spotify's own change is folded into
    // the base and only the difference in our extra is ever written, once.
    UIEdgeInsets inset = list.contentInset;
    if (!isfinite(inset.top) || !isfinite(inset.bottom)) return;
    NSValue *applied = objc_getAssociatedObject(list, &kInsetKey);
    NSValue *extra = objc_getAssociatedObject(list, &kExtraKey);
    UIEdgeInsets base = inset;
    if (applied && extra) {
        UIEdgeInsets was = applied.UIEdgeInsetsValue;
        if (UIEdgeInsetsEqualToEdgeInsets(inset, was)) {
            // Spotify left the inset alone: the base is applied minus our extra.
            base.top = was.top - extra.CGPointValue.x;
            base.bottom = was.bottom - extra.CGPointValue.y;
        } else if (extra.CGPointValue.x == top && extra.CGPointValue.y == below) {
            // Spotify moved the inset itself (the open animation does) and our
            // extra is unchanged: accept where it stands and record it, rather
            // than adding the rows' height on top again every pass.
            objc_setAssociatedObject(list, &kInsetKey,
                [NSValue valueWithUIEdgeInsets:inset], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return;
        } else {
            base.top = inset.top - extra.CGPointValue.x;
            base.bottom = inset.bottom - extra.CGPointValue.y;
        }
    }
    UIEdgeInsets desired = base;
    desired.top += top;
    desired.bottom += below;
    objc_setAssociatedObject(list, &kInsetKey, [NSValue valueWithUIEdgeInsets:desired], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(list, &kExtraKey, [NSValue valueWithCGPoint:CGPointMake(top, below)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!UIEdgeInsetsEqualToEdgeInsets(list.contentInset, desired))
        list.contentInset = desired;
}

static void syncPlanRow(UICollectionView *list, BOOL drawer, UIView *root);

// Spotify fills the drawer's and settings' cells after the first layout, sometimes after
// the drawer is already on screen, so one scan at layout time can miss its row entirely.
// These retries re-scan and re-place for the first second; the UILabel hook below covers
// the pill text itself from the moment Spotify sets it.
static void schedulePlanRetries(UICollectionView *list, BOOL drawer, UIView *root) {
    if (objc_getAssociatedObject(list, &kPlanRetryKey)) return;
    objc_setAssociatedObject(list, &kPlanRetryKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSInteger gen = [objc_getAssociatedObject(list, &kPlanGenKey) integerValue];
    __weak UICollectionView *weakList = list;
    __weak UIView *weakRoot = root;
    NSArray<NSNumber *> *delays = @[@0.05, @0.15, @0.3, @0.65, @1.2];
    for (NSNumber *delay in delays) {
        BOOL last = delay == delays.lastObject;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UICollectionView *strongList = weakList;
            if (!strongList) return;
            // Cancelled by the drawer closing (generation bumped) or the list
            // leaving its window: a retry must never mutate a closed drawer.
            if ([objc_getAssociatedObject(strongList, &kPlanGenKey) integerValue] != gen) return;
            if (last)
                objc_setAssociatedObject(strongList, &kPlanRetryKey, nil,
                                         OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (!strongList.window) return;
            syncPlanRow(strongList, drawer, weakRoot ?: strongList);
            placeRows(strongList);
        });
    }
}

// Keeps exactly one Your plan row in a list: Spotify's where it renders one (relabeled
// Flytify), Flytify's own where it does not. Flytify's row is held back until the retries
// have had their chance to find Spotify's, so the two never stand together; once Spotify's
// row has been seen the list keeps that verdict even when the cell scrolls away.
static void syncPlanRow(UICollectionView *list, BOOL drawer, UIView *root) {
    if (!list) return;
    UIView *scan = root ?: list;
    relabelPlanBadge(scan);
    NSNumber *state = objc_getAssociatedObject(list, &kPlanStateKey);
    if (state.intValue != 1 && spotifyPlanRowIn(scan)) {
        objc_setAssociatedObject(list, &kPlanStateKey, @1, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        SGPlanRow *plan = objc_getAssociatedObject(list, &kPlanRowKey);
        [plan removeFromSuperview];
        objc_setAssociatedObject(list, &kPlanRowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        resetPlanShift(list);
        placeRows(list);
        return;
    }
    if (state.intValue == 1) return;
    NSDate *first = objc_getAssociatedObject(list, &kPlanFirstKey);
    if (!first) {
        first = [NSDate date];
        objc_setAssociatedObject(list, &kPlanFirstKey, first, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        schedulePlanRetries(list, drawer, scan);
    }
    NSTimeInterval waited = -first.timeIntervalSinceNow;
    BOOL settled = state.intValue == 2 || waited >= 0.65 ||
                   (waited >= 0.25 && list.visibleCells.count >= 4);
    if (!settled) return;
    objc_setAssociatedObject(list, &kPlanStateKey, @2, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SGPlanRow *plan = objc_getAssociatedObject(list, &kPlanRowKey);
    if (!plan) {
        plan = [[SGPlanRow alloc] initWithFrame:CGRectZero];
        plan.drawer = drawer;
        objc_setAssociatedObject(list, &kPlanRowKey, plan, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (plan.superview != list) [list addSubview:plan];
}

// Media quality, Playback, Account and most of the rest of settings are the same controller class
// as the list they were opened from, which is why the row turned up at the end of all of them.
// What is on the navigation stack is not that controller though: every page in the app is wrapped
// in a MusicAppPageHostingViewController (trees/settings notifications opened.txt), and Spotify
// pushes a settings sub page as a page of its own, leaving the list it came from on the stack
// underneath. So the settings list inside the lowest wrapper that holds one is the list the row
// belongs at the end of, and a controller with no stack to be found on keeps the row rather than
// losing it.
static UIViewController *settingsListIn(UIViewController *page, Class kind) {
    if ([page isKindOfClass:kind]) return page;
    for (UIViewController *child in page.childViewControllers) {
        UIViewController *found = settingsListIn(child, kind);
        if (found) return found;
    }
    return nil;
}

static BOOL isSettingsRoot(UIViewController *list) {
    for (UIViewController *page in list.navigationController.viewControllers) {
        UIViewController *found = settingsListIn(page, list.class);
        if (found) return found == list;
    }
    return YES;
}

// The pill text is rewritten before it is drawn, not after a layout finds it: "Spotify Free"
// must never be on screen, even for the frames between Spotify filling the cell and the next
// layout. Those exact words are the plan badge wherever Spotify sets them, so the rewrite is
// not scoped to a hierarchy the label may not have joined yet. A "Your plan" title landing
// also wakes the dedupe for the list it landed in.
static void planTextLanded(UILabel *label) {
    UICollectionView *list = nil;
    for (UIView *up = label.superview; up; up = up.superview) {
        if ([up isKindOfClass:UICollectionView.class] &&
            (objc_getAssociatedObject(up, &kRowKey) || objc_getAssociatedObject(up, &kPlanStateKey))) {
            list = (UICollectionView *)up;
            break;
        }
    }
    if (!list || objc_getAssociatedObject(list, &kPlanPendingKey)) return;
    objc_setAssociatedObject(list, &kPlanPendingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak UICollectionView *weakList = list;
    dispatch_async(dispatch_get_main_queue(), ^{
        UICollectionView *strongList = weakList;
        if (!strongList) return;
        objc_setAssociatedObject(strongList, &kPlanPendingKey, nil,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!strongList.window) return;
        SGModSettingsRow *row = objc_getAssociatedObject(strongList, &kRowKey);
        syncPlanRow(strongList, row ? row.drawer : NO, strongList);
        placeRows(strongList);
    });
}

%hook UILabel
- (void)setText:(NSString *)text {
    BOOL plan = isSpotifyPlanText(text);
    if (plan) text = @"Flytify";
    %orig(text);
    if (plan || [planTrimmed(text) isEqualToString:@"Your plan"]) planTextLanded((UILabel *)self);
}
- (void)setAttributedText:(NSAttributedString *)text {
    BOOL plan = isSpotifyPlanText(text.string);
    if (plan && text.length) {
        NSMutableAttributedString *rewritten = [text mutableCopy];
        [rewritten replaceCharactersInRange:NSMakeRange(0, rewritten.length) withString:@"Flytify"];
        text = rewritten;
    }
    %orig(text);
    if (plan || [planTrimmed(text.string) isEqualToString:@"Your plan"])
        planTextLanded((UILabel *)self);
}
%end

%hook _TtC21Settings_PlatformImpl26SettingsListViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    relabelPlanBadge(((UIViewController *)self).view);
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    relabelPlanBadge(((UIViewController *)self).view);
    [((UIViewController *)self).view setNeedsLayout];
}
- (void)viewDidLayoutSubviews {
    %orig;
    // Every settings page, not only the root: the Your plan row is on the root, and the page it
    // opens names the plan again. The walk stays inside this screen's own view.
    relabelPlanBadge(((UIViewController *)self).view);
    BOOL root = isSettingsRoot((UIViewController *)self);
    for (UIView *sub in ((UIViewController *)self).view.subviews) {
        if (![sub isKindOfClass:UICollectionView.class]) continue;
        SGModSettingsRow *row = objc_getAssociatedObject(sub, &kRowKey);
        // A page that laid itself out before it was on the stack looked like the list for as long
        // as that took; the row goes again as soon as it can be seen for what it is.
        if (!root) {
            [row removeFromSuperview];
            objc_setAssociatedObject(sub, &kRowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            SGPlanRow *plan = objc_getAssociatedObject(sub, &kPlanRowKey);
            [plan removeFromSuperview];
            objc_setAssociatedObject(sub, &kPlanRowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            continue;
        }
        if (!row) {
            row = [[SGModSettingsRow alloc] initWithFrame:CGRectZero];
            objc_setAssociatedObject(sub, &kRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [sub addSubview:row];
        }
        syncPlanRow((UICollectionView *)sub, NO, ((UIViewController *)self).view);
    }
}
%end

// The drawer's list (trees/test6.txt: SideDrawerListCollectionView under the profile header, Your
// plan its first cell) is one of several collection views on the page, so it is found by name, and
// its class is kept for the list's own layout below to know it by. Spotify 9.1.78's private class is
// looked up at launch, so the list gets its row on its first layout, even before its controller's.
static NSString *const kDrawerList = @"_TtC23SideDrawer_ListPageImplP33_1D8CA7A9CC41E8D184AF8B9AAE4E684E28SideDrawerListCollectionView";
static Class sg_drawerList;

// Spotify can take the list's subviews away and fill it again while keeping the list itself, so a
// row that has lost its place is put back rather than a second one made.
static void attachDrawerRow(UICollectionView *list, UIView *root) {
    // Layout passes arrive thick during the open animation; walking the whole
    // drawer on every one is the hang. The scan runs at most four times a
    // second -- the retries and the label hook cover a cell filling between.
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    NSNumber *lastScan = objc_getAssociatedObject(list, &kPlanScanKey);
    BOOL scan = !lastScan || now - lastScan.doubleValue >= 0.25;
    if (scan) {
        objc_setAssociatedObject(list, &kPlanScanKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        relabelPlanBadge(root ?: list);
    }
    SGModSettingsRow *row = objc_getAssociatedObject(list, &kRowKey);
    if (!row) {
        row = [[SGModSettingsRow alloc] initWithFrame:CGRectZero];
        row.drawer = YES;
        objc_setAssociatedObject(list, &kRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (row.superview != list) [list addSubview:row];
    SGModSettingsRow *market = objc_getAssociatedObject(list, &kMarketRowKey);
    if (!market) {
        market = [[SGModSettingsRow alloc] initWithMarketplace:YES];
        market.drawer = YES;
        objc_setAssociatedObject(list, &kMarketRowKey, market, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (market.superview != list) [list addSubview:market];
    if (scan) syncPlanRow(list, YES, root ?: list);
}

%hook _TtC23SideDrawer_ListPageImpl18ListViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    SGBreadcrumbThrottled(@"drawer.open", 2);
    relabelPlanBadge(((UIViewController *)self).view);
}
- (void)viewWillDisappear:(BOOL)animated {
    %orig;
    // Closing cancels the plan retries: bump every drawer list's generation
    // and forget the scan clock, so the next open starts clean.
    SGForEachView(((UIViewController *)self).view, ^(UIView *v) {
        if (![v isKindOfClass:UICollectionView.class]) return;
        NSInteger gen = [objc_getAssociatedObject(v, &kPlanGenKey) integerValue];
        objc_setAssociatedObject(v, &kPlanGenKey, @(gen + 1), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, &kPlanRetryKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(v, &kPlanScanKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    });
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    relabelPlanBadge(((UIViewController *)self).view);
    [((UIViewController *)self).view setNeedsLayout];
}
- (void)viewDidLayoutSubviews {
    %orig;
    SGForEachView(((UIViewController *)self).view, ^(UIView *v) {
        if (![v isKindOfClass:UICollectionView.class] || ![NSStringFromClass(v.class) containsString:@"SideDrawerListCollectionView"]) return;
        sg_drawerList = v.class;
        attachDrawerRow((UICollectionView *)v, ((UIViewController *)self).view);
    });
}
%end

// The lists lay out after their controllers and again whenever their content changes. The drawer's
// can fill after its controller laid out, so its row is made or put back there too. Either list's row
// that Spotify took away with the list's subviews is put back before it is placed.
%hook UICollectionView
- (void)layoutSubviews {
    %orig;
    // Placing rows writes frames, transforms and the inset, each of which can
    // schedule another layout of this same list; a nested pass must not walk
    // and mutate the drawer again from inside the first.
    if (sg_inDrawerLayout) return;
    sg_inDrawerLayout = YES;
    @try {
    if (sg_drawerList && [self isKindOfClass:sg_drawerList]) {
        // The whole drawer, not only the list: Spotify's plan row may sit in a header or a
        // sibling list beside the one the mod's rows ride in.
        UIView *root = self;
        for (UIResponder *r = self; r; r = r.nextResponder) {
            if ([r isKindOfClass:UIViewController.class] &&
                [NSStringFromClass(r.class) containsString:@"SideDrawer"]) {
                root = ((UIViewController *)r).view;
                break;
            }
        }
        attachDrawerRow(self, root);
    }
    SGModSettingsRow *row = objc_getAssociatedObject(self, &kRowKey);
    if (!row) return;
    if (row.superview != self) [self addSubview:row];
    SGModSettingsRow *market = objc_getAssociatedObject(self, &kMarketRowKey);
    if (market && market.superview != self) [self addSubview:market];
    if (!row.drawer) syncPlanRow(self, NO, self);
    placeRows(self);
    } @finally {
        sg_inDrawerLayout = NO;
    }
}
%end

%ctor {
    sg_drawerList = NSClassFromString(kDrawerList);
    %init;
    SGRequireClasses(@[@"_TtC21Settings_PlatformImpl26SettingsListViewController", @"_TtC23SideDrawer_ListPageImpl18ListViewController"]);
    SGRegisterPages();
    SGCheckSigningOnce();
    SGWatchForUpdates();
}
