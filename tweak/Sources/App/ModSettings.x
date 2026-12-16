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
#import "App/Onboarding/Onboarding.h"
#import "Redesigned/Album/Album.h"
#import "Redesigned/Artist/Artist.h"
#import "Redesigned/Search/Search.h"
#import "Redesigned/Library/Library.h"
#import "Redesigned/ContextMenu/ContextMenu.h"
#import "Redesigned/Queue/Queue.h"
#import "Pages.h"

static const CGFloat kRowHeight = 56;
static char kRowKey, kInsetKey, kPlanRowKey, kPlanStateKey, kExtraKey;

// A page row with its SF Symbol icon and a line saying what the page does.
static SGModRow *pageRow(NSString *title, NSString *subtitle, NSString *symbol, UIViewController *(^page)(void)) {
    SGModRow *row = SGWithTile(SGPageRow(title, page), symbol, UIColor.systemGrayColor);
    row.subtitle = subtitle;
    return row;
}

// The home header over Mod Settings' sections: the title and version, a search field that
// filters the sections under it, Redesigned UI as a hero card with its switch, and a
// quick-access grid for the four pages people open most. Every icon is an SF Symbol on a
// monochrome tile; the accent color is kept for the switch and the status chip.
@interface SGModHomeHeader : UIView <UITextFieldDelegate>
@property (nonatomic, copy) void (^onSearch)(NSString *text);
@property (nonatomic, copy) void (^onHero)(BOOL on);
@property (nonatomic, copy) void (^onInfo)(void);
@property (nonatomic, copy) void (^onQuick)(NSInteger index);
- (void)refreshHeroOn:(BOOL)on;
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
    // The same dark card the sections below sit on, so the header and the menus are one design.
    card.backgroundColor = SGCardBackground();
    card.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.07].CGColor;
    card.layer.borderWidth = 1;
    card.layer.cornerRadius = 18;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    return card;
}

// An SF Symbol centered on a rounded tile: white on glass, or black on white for the hero.
static UIView *homeIconTile(NSString *symbol, CGFloat side, BOOL filled) {
    UIView *tile = [[UIView alloc] initWithFrame:CGRectMake(0, 0, side, side)];
    tile.backgroundColor = filled ? UIColor.whiteColor : [UIColor colorWithWhite:1 alpha:0.10];
    tile.layer.cornerRadius = side * 0.3;
    tile.layer.cornerCurve = kCACornerCurveContinuous;
    UIImageSymbolConfiguration *config =
        [UIImageSymbolConfiguration configurationWithPointSize:side * 0.46 weight:UIImageSymbolWeightSemibold];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:config]];
    icon.tintColor = filled ? UIColor.blackColor : UIColor.whiteColor;
    icon.contentMode = UIViewContentModeCenter;
    icon.frame = tile.bounds;
    [tile addSubview:icon];
    return tile;
}

@implementation SGModHomeHeader {
    UILabel *_eyebrow, *_title, *_subtitle, *_version, *_heroTitle, *_heroSubtitle, *_quickLabel;
    UITextField *_search;
    UIView *_heroCard, *_heroTile;
    UISwitch *_heroSwitch;
    UIButton *_infoButton;
    NSArray<UILabel *> *_chips;
    NSArray<UIView *> *_gridCards;
    NSArray<UILabel *> *_gridTitles, *_gridSubtitles;
    NSArray<UIView *> *_gridTiles;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    UIColor *secondary = [UIColor colorWithWhite:1 alpha:0.55];
    _eyebrow = homeLabel(@"FLYTIFY", [UIFont systemFontOfSize:11 weight:UIFontWeightHeavy], SGGreen());
    _title = homeLabel(@"Mod Settings", [UIFont systemFontOfSize:30 weight:UIFontWeightBold], UIColor.whiteColor);
    _subtitle = homeLabel(@"Everything the mod changes, in one place.",
                          [UIFont systemFontOfSize:13], secondary);
    _version = homeLabel([NSString stringWithFormat:@"v%s", SG_VERSION],
                         [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold],
                         [UIColor colorWithWhite:1 alpha:0.75]);
    _version.textAlignment = NSTextAlignmentCenter;
    _version.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    _version.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.10].CGColor;
    _version.layer.borderWidth = 1;
    _version.clipsToBounds = YES;

    _search = [UITextField new];
    _search.backgroundColor = [UIColor colorWithWhite:1 alpha:0.07];
    _search.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.08].CGColor;
    _search.layer.borderWidth = 1;
    _search.layer.cornerRadius = 13;
    _search.layer.cornerCurve = kCACornerCurveContinuous;
    _search.textColor = UIColor.whiteColor;
    _search.font = [UIFont systemFontOfSize:15];
    _search.tintColor = SGGreen();
    _search.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"Search settings"
        attributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.42]}];
    _search.returnKeyType = UIReturnKeySearch;
    _search.autocorrectionType = UITextAutocorrectionTypeNo;
    _search.spellCheckingType = UITextSpellCheckingTypeNo;
    _search.clearButtonMode = UITextFieldViewModeWhileEditing;
    _search.delegate = self;
    UIImageView *magnifier = [[UIImageView alloc] initWithImage:
        [UIImage systemImageNamed:@"magnifyingglass"
                withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold]]];
    magnifier.tintColor = [UIColor colorWithWhite:1 alpha:0.42];
    magnifier.contentMode = UIViewContentModeCenter;
    magnifier.frame = CGRectMake(0, 0, 38, 20);
    _search.leftView = magnifier;
    _search.leftViewMode = UITextFieldViewModeAlways;
    [_search addTarget:self action:@selector(searchChanged) forControlEvents:UIControlEventEditingChanged];

    _heroCard = homeCard();
    _heroTile = homeIconTile(@"sparkles", 42, YES);
    _heroTitle = homeLabel(@"Redesigned UI", [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold], UIColor.whiteColor);
    _heroSubtitle = homeLabel(@"Liquid Glass screens and player.",
                              [UIFont systemFontOfSize:12], secondary);
    _heroSubtitle.numberOfLines = 2;
    _heroSwitch = [UISwitch new];
    _heroSwitch.onTintColor = SGGreen();
    _heroSwitch.accessibilityLabel = @"Redesigned UI";
    [_heroSwitch addTarget:self action:@selector(heroToggled) forControlEvents:UIControlEventValueChanged];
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
        [_heroCard addSubview:chip];
    }
    _chips = chips;
    for (UIView *view in @[_heroTile, _heroTitle, _heroSubtitle, _infoButton, _heroSwitch])
        [_heroCard addSubview:view];

    _quickLabel = homeLabel(@"QUICK ACCESS", [UIFont systemFontOfSize:11 weight:UIFontWeightBold],
                            [UIColor colorWithWhite:1 alpha:0.42]);
    NSArray<NSString *> *titles = @[@"Appearance", @"Tab bar", @"Player", @"Lyrics"];
    NSArray<NSString *> *subtitles = @[@"Accent, AMOLED", @"Choose your tabs",
                                       @"Controls, gestures", @"Sources and Sing"];
    NSArray<NSString *> *symbols = @[@"paintpalette.fill", @"rectangle.bottomthird.inset.filled",
                                     @"play.fill", @"quote.bubble.fill"];
    NSMutableArray<UIView *> *cards = [NSMutableArray array];
    NSMutableArray<UILabel *> *gridTitles = [NSMutableArray array];
    NSMutableArray<UILabel *> *gridSubtitles = [NSMutableArray array];
    NSMutableArray<UIView *> *gridTiles = [NSMutableArray array];
    [titles enumerateObjectsUsingBlock:^(NSString *title, NSUInteger i, BOOL *stop) {
        UIView *card = homeCard();
        UIView *tile = homeIconTile(symbols[i], 34, NO);
        UILabel *name = homeLabel(title, [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold], UIColor.whiteColor);
        UILabel *note = homeLabel(subtitles[i], [UIFont systemFontOfSize:12], secondary);
        note.numberOfLines = 2;
        UIButton *tap = [UIButton buttonWithType:UIButtonTypeCustom];
        tap.tag = (NSInteger)i;
        tap.accessibilityLabel = title;
        [tap addTarget:self action:@selector(quickTapped:) forControlEvents:UIControlEventTouchUpInside];
        for (UIView *view in @[tile, name, note, tap]) [card addSubview:view];
        [cards addObject:card];
        [gridTitles addObject:name];
        [gridSubtitles addObject:note];
        [gridTiles addObject:tile];
        [self addSubview:card];
    }];
    _gridCards = cards;
    _gridTitles = gridTitles;
    _gridSubtitles = gridSubtitles;
    _gridTiles = gridTiles;

    for (UIView *view in @[_eyebrow, _title, _subtitle, _version, _search, _heroCard, _quickLabel])
        [self addSubview:view];
    return self;
}

- (CGSize)sizeThatFits:(CGSize)size {
    return CGSizeMake(size.width, 528);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat x = 16, width = self.bounds.size.width - 32;
    [_version sizeToFit];
    CGFloat versionWidth = _version.bounds.size.width + 18;
    _version.frame = CGRectMake(x + width - versionWidth, 10, versionWidth, 24);
    _version.layer.cornerRadius = 12;
    _eyebrow.frame = CGRectMake(x, 10, width - versionWidth - 8, 14);
    _title.frame = CGRectMake(x, 26, width, 36);
    _subtitle.frame = CGRectMake(x, 64, width, 18);
    _search.frame = CGRectMake(x, 94, width, 44);

    _heroCard.frame = CGRectMake(x, 150, width, 112);
    _heroTile.frame = CGRectMake(16, 16, 42, 42);
    CGFloat switchWidth = 51;
    _heroSwitch.frame = CGRectMake(width - 16 - switchWidth, 20, switchWidth, 31);
    _infoButton.frame = CGRectMake(width - 16 - switchWidth - 38, 20, 30, 31);
    CGFloat textWidth = width - 70 - switchWidth - 54;
    _heroTitle.frame = CGRectMake(70, 18, textWidth, 22);
    _heroSubtitle.frame = CGRectMake(70, 42, textWidth, 32);
    CGFloat chipX = 16;
    for (UILabel *chip in _chips) {
        [chip sizeToFit];
        CGFloat chipWidth = chip.bounds.size.width + 16;
        chip.frame = CGRectMake(chipX, 112 - 16 - 24, chipWidth, 24);
        chip.layer.cornerRadius = 12;
        chipX += chipWidth + 6;
    }

    _quickLabel.frame = CGRectMake(x, 280, width, 16);
    CGFloat cardWidth = (width - 10) / 2, cardHeight = 104;
    [_gridCards enumerateObjectsUsingBlock:^(UIView *card, NSUInteger i, BOOL *stop) {
        CGFloat cardX = x + (i % 2) * (cardWidth + 10);
        CGFloat cardY = 304 + (i / 2) * (cardHeight + 10);
        card.frame = CGRectMake(cardX, cardY, cardWidth, cardHeight);
        self->_gridTiles[i].frame = CGRectMake(14, 14, 34, 34);
        self->_gridTitles[i].frame = CGRectMake(14, 58, cardWidth - 28, 20);
        self->_gridSubtitles[i].frame = CGRectMake(14, 79, cardWidth - 28, 16);
        card.subviews.lastObject.frame = card.bounds;
    }];
}

- (void)refreshHeroOn:(BOOL)on {
    _heroSwitch.on = on;
    UILabel *chip = _chips.firstObject;
    chip.text = on ? @"On" : @"Off";
    chip.textColor = on ? SGGreen() : [UIColor colorWithWhite:1 alpha:0.72];
    chip.backgroundColor = on ? [SGGreen() colorWithAlphaComponent:0.16]
                              : [UIColor colorWithWhite:1 alpha:0.08];
    [self setNeedsLayout];
}

- (void)heroToggled {
    [self refreshHeroOn:_heroSwitch.isOn];
    if (_onHero) _onHero(_heroSwitch.isOn);
}

- (void)infoTapped {
    if (_onInfo) _onInfo();
}

- (void)quickTapped:(UIButton *)button {
    if (_onQuick) _onQuick(button.tag);
}

- (void)searchChanged {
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
        ]),
        SGSection(nil, @[mod]),
    ]];
    SGModPage *page = [[SGModPage alloc] initWithTitle:@"Flytify" intro:nil sections:sections footer:nil];
    page.tiles = YES;

    // The header drives the same rows the Look section carries: the hero switch stores and
    // restarts the way the row's does, and the grid opens the same pages.
    SGModRow *hero = SGRedesignedUIRow();
    SGModHomeHeader *header = [SGModHomeHeader new];
    __weak SGModPage *weakPage = page;
    __weak SGModHomeHeader *weakHeader = header;
    header.onSearch = ^(NSString *text) { [weakPage applySearchText:text]; };
    header.onHero = ^(BOOL on) {
        SGSetEnabled(hero.key, on);
        if (hero.changed) hero.changed(on);
        [weakHeader refreshHeroOn:SGFlag(hero.key, hero.defaultOn)];
        [weakPage refreshVisibility];
    };
    header.onInfo = ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:hero.title
            message:hero.info preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [weakPage presentViewController:alert animated:YES completion:nil];
    };
    header.onQuick = ^(NSInteger index) {
        UIViewController *target = nil;
        switch (index) {
            case 0: target = SGAppearancePage(); break;
            case 1: target = SGNavbarPage(); break;
            case 2: target = SGPlayerSettingsPage(); break;
            default: target = SGLyricsSettingsPage(); break;
        }
        if (weakPage.navigationController)
            [weakPage.navigationController pushViewController:target animated:YES];
        else SGShowPage(weakPage, target);
    };
    page.refreshHeader = ^{ [header refreshHeroOn:SGFlag(hero.key, hero.defaultOn)]; };
    [header refreshHeroOn:SGFlag(hero.key, hero.defaultOn)];
    page.homeHeader = header;
    return page;
}

#pragma mark - row in the settings list and the side drawer

// The last row of Spotify's settings list, chevron and all, or the first of the side drawer's,
// drawn like the drawer's own rows: no chevron, icon and title 4pt further in.
@interface SGModSettingsRow : UIControl
@property (nonatomic) BOOL drawer;
@end

@implementation SGModSettingsRow {
    UIImageView *_icon;
    UILabel *_title;
    UIImageView *_chevron;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _icon = SGSymbolView(@"slider.horizontal.3", 20, UIImageSymbolWeightRegular, 24);
    _title = [UILabel new];
    _title.text = @"Mod Settings";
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
    UIViewController *presenting = self.drawer ? owner.presentingViewController : nil;
    if (!presenting) {
        SGShowPage(owner, modSettingsPage());
        return;
    }
    [presenting dismissViewControllerAnimated:YES completion:^{
        SGShowPage(navigationIn(presenting).topViewController ?: presenting, modSettingsPage());
    }];
}

@end

// Flytify's own Your plan row, for Spotify versions whose drawer and settings no longer show
// one to relabel (9.2.x): the drawer's row is an icon, "Your plan" and a gray Flytify pill, the
// settings row an icon tile, "Flytify" over "Your plan" and a chevron, both drawn like the rows
// around them. Display only: tapping says the account keeps its own plan, nothing is faked.
@interface SGPlanRow : UIControl
@property (nonatomic) BOOL drawer;
@end

@implementation SGPlanRow {
    UIView *_tile;
    UIImageView *_icon;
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
    _pill.layer.cornerRadius = 13;
    _pill.layer.masksToBounds = YES;
    _chevron = SGSymbolView(@"chevron.right", 11, UIImageSymbolWeightSemibold, 12);
    for (UIView *v in @[_tile, _icon, _title, _subtitle, _pill, _chevron]) [self addSubview:v];
    [self addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _title.font = SGSpotifyListFont();
    _pill.font = SGSpotifyListFont();
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    if (self.drawer) {
        _title.text = @"Your plan";
        _tile.hidden = _subtitle.hidden = _chevron.hidden = YES;
        _pill.hidden = NO;
        _icon.frame = CGRectMake(16, (height - 24) / 2, 24, 24);
        _title.frame = CGRectMake(52, 0, width - 180, height);
        _pill.frame = CGRectMake(width - 116, (height - 26) / 2, 92, 26);
    } else {
        _title.text = @"Flytify";
        _tile.hidden = _subtitle.hidden = _chevron.hidden = NO;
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

// The Mod Settings row and, where Spotify shows no Your plan row of its own, Flytify's: above
// the drawer's first row (Mod Settings, then Your plan), or at the top of the settings list with
// Mod Settings at its end. Insets make room for both, added again whenever Spotify resets them,
// and taken back when Spotify's own plan row turns up and ours goes away.
static void placeRows(UICollectionView *list) {
    SGModSettingsRow *row = objc_getAssociatedObject(list, &kRowKey);
    SGPlanRow *plan = objc_getAssociatedObject(list, &kPlanRowKey);
    if (!row && !plan) return;
    BOOL drawer = row ? row.drawer : plan.drawer;
    CGFloat width = list.bounds.size.width, bottom = list.contentSize.height;
    if (row) {
        SGAdoptFonts(list, row);
        row.hidden = !drawer && bottom <= 0;
        row.frame = CGRectMake(0, drawer ? -(plan ? 2 : 1) * kRowHeight : bottom, width, kRowHeight);
    }
    if (plan) {
        SGAdoptFonts(list, plan);
        plan.hidden = !drawer && bottom <= 0;
        plan.frame = CGRectMake(0, -kRowHeight, width, kRowHeight);
    }

    CGFloat top = (drawer && row ? kRowHeight : 0) + (plan ? kRowHeight : 0);
    CGFloat below = !drawer && row ? kRowHeight : 0;
    UIEdgeInsets inset = list.contentInset;
    NSValue *applied = objc_getAssociatedObject(list, &kInsetKey);
    NSValue *extra = objc_getAssociatedObject(list, &kExtraKey);
    if (applied && extra && UIEdgeInsetsEqualToEdgeInsets(inset, applied.UIEdgeInsetsValue)) {
        if (extra.CGPointValue.x == top && extra.CGPointValue.y == below) return;
        inset.top -= extra.CGPointValue.x;
        inset.bottom -= extra.CGPointValue.y;
    }
    inset.top += top;
    inset.bottom += below;
    objc_setAssociatedObject(list, &kInsetKey, [NSValue valueWithUIEdgeInsets:inset], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(list, &kExtraKey, [NSValue valueWithCGPoint:CGPointMake(top, below)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    list.contentInset = inset;
}

// Whether Spotify's own Your plan row is in this hierarchy, by its labels, ignoring the mod's
// rows. "Flytify" counts: a badge the relabel already rewrote is Spotify's row still.
static BOOL spotifyPlanRowIn(UIView *hierarchy) {
    __block BOOL found = NO;
    SGForEachView(hierarchy, ^(UIView *v) {
        if (found || ![v isKindOfClass:UILabel.class]) return;
        for (UIView *up = v; up; up = up.superview) {
            if ([up isKindOfClass:SGPlanRow.class] || [up isKindOfClass:SGModSettingsRow.class]) return;
        }
        NSString *text = ((UILabel *)v).text;
        found = [text isEqualToString:@"Your plan"] || [text isEqualToString:@"Spotify Free"] ||
                [text isEqualToString:@"Spotify Premium"] || [text isEqualToString:@"Flytify"];
    });
    return found;
}

// Keeps exactly one Your plan row in a list: Spotify's where it renders one (relabeled Flytify),
// Flytify's own where it does not. Cells fill and recycle, so this runs on every layout; once
// Spotify's row has been seen the list keeps that verdict even when the cell scrolls away.
static void syncPlanRow(UICollectionView *list, BOOL drawer) {
    NSNumber *state = objc_getAssociatedObject(list, &kPlanStateKey);
    if (state.intValue != 1 && spotifyPlanRowIn(list)) {
        objc_setAssociatedObject(list, &kPlanStateKey, @1, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        SGPlanRow *plan = objc_getAssociatedObject(list, &kPlanRowKey);
        [plan removeFromSuperview];
        objc_setAssociatedObject(list, &kPlanRowKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (state.intValue == 1) return;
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

// The plan is named in two places: the drawer's Your plan pill badge and the Your plan row at
// the top of Spotify's settings list. Both read Flytify instead: the app running is the mod,
// whatever the plan. Display text only; the account and its plan are untouched. Cells are
// recycled and Spotify rewrites the label when it fills one, so this runs on every layout and
// only writes when the text is not already Flytify. The walk is limited to the hierarchy handed
// in (the drawer's list, a settings screen's own view), so the same words elsewhere in the app
// are left alone.
static void relabelPlanBadge(UIView *hierarchy) {
    SGForEachView(hierarchy, ^(UIView *v) {
        if (![v isKindOfClass:UILabel.class]) return;
        UILabel *label = (UILabel *)v;
        if ([label.text isEqualToString:@"Spotify Free"] || [label.text isEqualToString:@"Spotify Premium"])
            label.text = @"Flytify";
    });
}

%hook _TtC21Settings_PlatformImpl26SettingsListViewController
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
        syncPlanRow((UICollectionView *)sub, NO);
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
static void attachDrawerRow(UICollectionView *list) {
    relabelPlanBadge(list);
    SGModSettingsRow *row = objc_getAssociatedObject(list, &kRowKey);
    if (!row) {
        row = [[SGModSettingsRow alloc] initWithFrame:CGRectZero];
        row.drawer = YES;
        objc_setAssociatedObject(list, &kRowKey, row, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (row.superview != list) [list addSubview:row];
    syncPlanRow(list, YES);
}

%hook _TtC23SideDrawer_ListPageImpl18ListViewController
- (void)viewDidLayoutSubviews {
    %orig;
    SGForEachView(((UIViewController *)self).view, ^(UIView *v) {
        if (![v isKindOfClass:UICollectionView.class] || ![NSStringFromClass(v.class) containsString:@"SideDrawerListCollectionView"]) return;
        sg_drawerList = v.class;
        attachDrawerRow((UICollectionView *)v);
    });
}
%end

// The lists lay out after their controllers and again whenever their content changes. The drawer's
// can fill after its controller laid out, so its row is made or put back there too. Either list's row
// that Spotify took away with the list's subviews is put back before it is placed.
%hook UICollectionView
- (void)layoutSubviews {
    %orig;
    if (sg_drawerList && [self isKindOfClass:sg_drawerList]) attachDrawerRow(self);
    SGModSettingsRow *row = objc_getAssociatedObject(self, &kRowKey);
    if (!row) return;
    if (row.superview != self) [self addSubview:row];
    if (!row.drawer) syncPlanRow(self, NO);
    placeRows(self);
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
