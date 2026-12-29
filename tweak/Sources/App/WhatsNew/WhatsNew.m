#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "WhatsNew.h"
#import "App/About/About.h"

// The What's new sheet, shown on the first load of every new version (WhatsNew.x decides when).
// Its rows are curated here, newest version first: EVERY release adds an entry at the top of
// SGWhatsNewEntries with its version and highlight rows (symbol, title, one-line subtitle), so the
// sheet always has something to say. A build whose version has no entry of its own (an unreleased
// build between versions) shows the newest entry instead of nothing. Only if the list were empty
// would it fall back to this build's CHANGELOG.md section, written by scripts/whats-new.sh.
#if __has_include("SGWhatsNewNotes.h")
#import "SGWhatsNewNotes.h"
#else
static NSString *const SGWhatsNewNotes = @"";
#endif

NSArray<SGUpdateChange *> *SGWhatsNewChanges(void) {
    static NSArray<SGUpdateChange *> *changes;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ changes = SGUpdateChangesIn(SGWhatsNewNotes); });
    return changes;
}

// One entry per version, newest first. Add the new version's entry above the last one on every
// release; keep it to the highlights a user would notice, one line each.
static NSArray<NSDictionary *> *SGWhatsNewEntries(void) {
    return @[
        @{@"version": @"1.0.0-beta.19", @"rows": @[
            @[@"bag.fill", @"Marketplace, new look",
              @"The Mod tab now looks like the mockup: black feed, big previews, pill Install buttons."],
            @[@"puzzlepiece.extension.fill", @"My Mods tab",
              @"Marketplace and My Mods are two tabs at the bottom. Create lives under My Mods."],
        ]},
        @{@"version": @"1.0.0-beta.18", @"rows": @[
            @[@"puzzlepiece.extension.fill", @"Mod tab",
              @"207 mods in Mod Settings: marketplace with search, My Mods, and Create your own."],
            @[@"arrow.clockwise", @"Restart now on mods",
              @"Mods that need a restart say so first, then offer Restart now when you install them."],
            @[@"paintpalette.fill", @"Themes that apply",
              @"Installing a theme sets its accent, background and radius. Turning it off puts yours back."],
        ]},
        @{@"version": @"1.0.0-beta.17", @"rows": @[
            @[@"sparkles", @"Redesigned UI by default",
              @"No setup on first launch: Flytify opens in the redesigned UI. Legacy is still in Mod Settings."],
            @[@"slider.horizontal.3", @"Setup removed",
              @"The first-launch setup and Replay setup are gone; every setting is in Mod Settings."],
        ]},
        @{@"version": @"1.0.0-beta.16", @"rows": @[
            @[@"slider.horizontal.3", @"Mod Settings menu, fixed",
              @"Compact section cards, chips that fit, search icon clear of the text, Local files card."],
            @[@"folder.fill", @"Local files",
              @"Import, sort, storage size and delete for music files you own."],
        ]},
        @{@"version": @"1.0.0-beta.15", @"rows": @[
            @[@"hammer.fill", @"Dev Mode",
              @"Hero status card, diagnostics, breadcrumbs with age, flags, cache size and clearing."],
            @[@"slider.horizontal.3", @"Mod Settings, remade",
              @"Hero stats, quick chips, seal badges and toggles, section cards, sticky search, Done pill."],
            @[@"house.fill", @"Home rebuilt",
              @"Home rebuilt lean so scrolling it does not crash; same greeting, pins and shelves."],
            @[@"sparkles", @"Setup built around your songs",
              @"Loading screen and onboarding previews use your saved and most-played songs."],
            @[@"books.vertical.fill", @"Library, Search and Loading",
              @"Bigger Library covers, solid accent chips, sharper Search tiles, skeleton loading."],
            @[@"books.vertical.fill", @"Library like Apple Music",
              @"Playlists, Artists, Albums, Songs and Downloaded rows you can edit, Recently Added grid, your covers unchanged."],
            @[@"sidebar.left", @"Drawer crash fixed",
              @"Opening the drawer no longer crashes; Your plan shows as text."],
            @[@"magnifyingglass", @"Search and Library overlap fixed",
              @"Opaque search pages, one search bar, no stuck loading skeleton."],
            @[@"chart.bar.fill", @"Equalizer beside the title",
              @"Playing bars sit next to the song name, never on the cover."],
            @[@"arrow.down.circle.fill", @"Scroll crash fixed",
              @"Redesigned UI scrolling no longer loops layout or piles up covers."],
        ]},
        @{@"version": @"1.0.0-beta.14", @"rows": @[
            @[@"pin.fill", @"Pin to Home",
              @"Hold a song, playlist, album or artist to pin it up top on Home."],
            @[@"rectangle.on.rectangle.angled", @"Album, Playlist and Artist pages",
              @"Full-bleed headers, cover track rows, sticky mini header."],
            @[@"house.fill", @"Home, Search and Library redesigns",
              @"Greeting header, cover-art browse tiles, grid or list library."],
            @[@"list.bullet.rectangle", @"Context menus and Queue",
              @"Cover header and icon rows on long-press, glass queue rows."],
            @[@"paintbrush.fill", @"Corner radius, cover size, haptics",
              @"New Appearance settings, plus tab bar icon size."],
            @[@"play.circle.fill", @"Preview shows your song",
              @"Appearance preview follows the track actually playing."],
            @[@"person.crop.circle.fill", @"Your plan: Flytify",
              @"The plan row is back in the drawer and Settings."],
            @[@"rectangle.topthird.inset.filled", @"Top edge picker",
              @"Blur, Solid or Off for the top of every screen."],
            @[@"textformat", @"Lyrics Text styles",
              @"Plain, Neon, Chrome, Frost, Liquid Gold, Hologram, Blueprint."],
            @[@"lock.fill", @"Lock screen Artwork looks",
              @"Classic, Vinyl, Poster, Polaroid and Messages."],
            @[@"folder.fill", @"Local files player",
              @"Import music you own from Files and play it here."],
            @[@"rectangle.stack.fill", @"Mod menu rows, Row size",
              @"Grouped card rows everywhere, sized how you like."],
            @[@"slider.horizontal.3", @"Mod menus, mockup-matched",
              @"Every menu restyled to the new design: cards, tiles, pink switches."],
            @[@"photo.fill", @"Sharper covers, smaller equalizer",
              @"Library and header covers at full size, minimal playing chip, sticky header fixed."],
            @[@"photo.on.rectangle.angled", @"Background changer",
              @"Your photo, the playing cover, a color or a gradient, behind Home and the app."],
            @[@"play.rectangle.on.rectangle", @"Animated covers everywhere",
              @"The playing cover moves in the mini player and lists."],
            @[@"photo.fill", @"Cover quality and style",
              @"Sharper covers in Library and lists; pick quality, shape, border, shadow."],
            @[@"chart.bar.fill", @"Listening stats",
              @"Big totals, weekly bars, streak and your top songs, artists and albums."],
            @[@"textformat", @"Font size and Glass blur",
              @"Text scale and frostier or clearer glass, in Appearance."],
            @[@"play.rectangle.fill", @"Now Playing bar styles",
              @"Glass, Cover blur, Solid, Accent, Minimal or Card, with cover shape and progress picks."],
        ]},
    ];
}

// The rows to show: this version's entry, else the newest entry there is.
static NSArray<NSArray<NSString *> *> *SGWhatsNewRows(void) {
    NSArray<NSDictionary *> *entries = SGWhatsNewEntries();
    for (NSDictionary *entry in entries)
        if ([entry[@"version"] isEqualToString:@(SG_VERSION)]) return entry[@"rows"];
    return entries.firstObject[@"rows"] ?: @[];
}

static UIColor *SGWhatsNewPink(void) {
    return SGPink(); // the chosen accent, pink while none is picked
}

static UILabel *label(NSString *text, UIFontTextStyle style, UIFontWeight weight, UIColor *color) {
    UILabel *view = [UILabel new];
    view.text = text;
    UIFont *font = [UIFont systemFontOfSize:[UIFont preferredFontForTextStyle:style].pointSize weight:weight];
    view.font = [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:font];
    view.adjustsFontForContentSizeCategory = YES;
    view.textColor = color;
    view.numberOfLines = 0;
    return view;
}

#pragma mark - the sheet

// Flat black, pink accent, icon tiles, no emoji: "What's new", the Flytify version and plan pill,
// the highlight rows, and Start listening. A page sheet, so a swipe down closes it too; either way
// the version is marked seen and the sheet does not come back until the next version.
@interface SGWhatsNewController : UIViewController
@end

@implementation SGWhatsNewController

- (instancetype)init {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    self.modalPresentationStyle = UIModalPresentationPageSheet;
    SGPresentDark(self);
    self.sheetPresentationController.prefersGrabberVisible = YES;
    return self;
}

- (UIView *)rowWithSymbol:(NSString *)symbol title:(NSString *)title subtitle:(NSString *)subtitle {
    UIImageView *icon = SGSymbolView(symbol, 17, UIImageSymbolWeightSemibold, 36);
    icon.tintColor = UIColor.whiteColor;
    icon.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
    icon.layer.cornerRadius = 9;
    icon.layer.cornerCurve = kCACornerCurveContinuous;
    icon.clipsToBounds = YES;
    UILabel *name = label(title, UIFontTextStyleHeadline, UIFontWeightSemibold, UIColor.whiteColor);
    UILabel *line = label(subtitle, UIFontTextStyleSubheadline, UIFontWeightRegular, SGGrey());
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[name, line]];
    text.axis = UILayoutConstraintAxisVertical;
    text.spacing = 2;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, text]];
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 14;
    [NSLayoutConstraint activateConstraints:@[
        [icon.widthAnchor constraintEqualToConstant:36],
        [icon.heightAnchor constraintEqualToConstant:36],
    ]];
    return row;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;

    UILabel *title = label(@"What's new", UIFontTextStyleLargeTitle, UIFontWeightBold, UIColor.whiteColor);
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    UILabel *version = label([NSString stringWithFormat:@"Flytify %s", SG_VERSION],
                             UIFontTextStyleSubheadline, UIFontWeightRegular, SGGrey());

    UILabel *planText = label(@"Your plan", UIFontTextStyleFootnote, UIFontWeightRegular, SGGrey());
    UILabel *pill = label(@"Flytify", UIFontTextStyleFootnote, UIFontWeightBold,
                          [UIColor colorWithWhite:0.92 alpha:1.0]);
    pill.textAlignment = NSTextAlignmentCenter;
    pill.backgroundColor = [UIColor colorWithWhite:0.23 alpha:1.0];
    pill.layer.cornerRadius = 11;
    pill.layer.cornerCurve = kCACornerCurveContinuous;
    pill.clipsToBounds = YES;
    [NSLayoutConstraint activateConstraints:@[
        [pill.heightAnchor constraintEqualToConstant:22],
        [pill.widthAnchor constraintGreaterThanOrEqualToConstant:64],
    ]];
    UIStackView *plan = [[UIStackView alloc] initWithArrangedSubviews:@[planText, pill, [UIView new]]];
    plan.alignment = UIStackViewAlignmentCenter;
    plan.spacing = 8;

    UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:@[title, version, plan]];
    column.axis = UILayoutConstraintAxisVertical;
    column.spacing = 6;
    [column setCustomSpacing:10 afterView:version];
    [column setCustomSpacing:28 afterView:plan];

    NSArray<NSArray<NSString *> *> *rows = SGWhatsNewRows();
    if (rows.count) {
        for (NSArray<NSString *> *row in rows) {
            UIView *view = [self rowWithSymbol:row[0] title:row[1] subtitle:row[2]];
            [column addArrangedSubview:view];
            [column setCustomSpacing:18 afterView:view];
        }
    } else {
        // No curated entry at all: this build's changelog lines, plainly.
        for (SGUpdateChange *change in SGWhatsNewChanges()) {
            NSString *line = change.text.length
                ? [[change.text substringToIndex:1].uppercaseString
                       stringByAppendingString:[change.text substringFromIndex:1]] : @"";
            UIView *view = [self rowWithSymbol:@"sparkles" title:line subtitle:change.kind ?: @""];
            [column addArrangedSubview:view];
            [column setCustomSpacing:18 afterView:view];
        }
    }
    column.translatesAutoresizingMaskIntoConstraints = NO;

    UIScrollView *scroll = [UIScrollView new];
    scroll.alwaysBounceVertical = YES;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:column];
    [self.view addSubview:scroll];

    UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    config.baseBackgroundColor = SGWhatsNewPink();
    config.baseForegroundColor = UIColor.whiteColor;
    config.contentInsets = NSDirectionalEdgeInsetsMake(15, 20, 15, 20);
    config.attributedTitle = [[NSAttributedString alloc] initWithString:@"Start listening"
        attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]}];
    UIButton *done = [UIButton buttonWithConfiguration:config primaryAction:nil];
    done.translatesAutoresizingMaskIntoConstraints = NO;
    [done addAction:[UIAction actionWithHandler:^(UIAction *action) {
        [self dismissViewControllerAnimated:YES completion:nil];
    }] forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:done];

    const CGFloat margin = 24;
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    UILayoutGuide *frame = scroll.frameLayoutGuide, *content = scroll.contentLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:done.topAnchor constant:-12],
        [column.topAnchor constraintEqualToAnchor:content.topAnchor constant:48],
        [column.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-16],
        [column.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:margin],
        [column.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-margin],
        [column.widthAnchor constraintEqualToAnchor:frame.widthAnchor constant:-2 * margin],
        [done.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:24],
        [done.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-24],
        [done.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-16],
    ]];
}

// Start listening and a swipe down both end here: the version counts as seen, and the signing
// sheet waits for whatever held the screen.
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isBeingDismissed) {
        [NSUserDefaults.standardUserDefaults setObject:@(SG_VERSION) forKey:SGKeyWhatsNewSeen];
        SGShowSigningFixIfPending();
    }
}

@end

#pragma mark - entry

static __weak SGWhatsNewController *sg_sheet;
static BOOL sg_sheetPending = NO;

BOOL SGWhatsNewShowing(void) {
    return sg_sheet != nil;
}

// The controller the sheet can present from right now, or nil to wait: the app must be active,
// the top controller in a foreground window and settled (not an alert, not mid-transition, not
// on its way in or out).
static UIViewController *sg_whatsNewPresenter(void) {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return nil;
    UIViewController *top = SGTopController();
    if (!top || [top isKindOfClass:UIAlertController.class]) return nil;
    if (!top.isViewLoaded || !top.view.window) return nil;
    if (top.view.window.windowScene.activationState != UISceneActivationStateForegroundActive) return nil;
    if (top.isBeingPresented || top.isBeingDismissed || top.transitionCoordinator) return nil;
    return top;
}

static void sg_showWhatsNewAttempt(NSUInteger attempt) {
    if (sg_sheet) {
        sg_sheetPending = NO;
        return;
    }
    if (!SGWhatsNewRows().count && !SGWhatsNewChanges().count) {
        sg_sheetPending = NO;
        return;
    }
    UIViewController *top = sg_whatsNewPresenter();
    if (!top) {
        // Bounded: a screen that never settles (an alert that stays, the app backgrounded)
        // gives up instead of retrying for the whole launch. The version stays unseen, so the
        // sheet gets its turn again next launch.
        if (attempt >= 20) {
            sg_sheetPending = NO;
            SGLog(@"whats new: no settled presenter after %lu retries, waiting for next launch",
                  (unsigned long)attempt);
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ sg_showWhatsNewAttempt(attempt + 1); });
        return;
    }
    sg_sheetPending = NO;
    SGWhatsNewController *sheet = [SGWhatsNewController new];
    sg_sheet = sheet;
    SGBreadcrumb(@"whatsnew.present");
    @try {
        [top presentViewController:sheet animated:YES completion:nil];
    } @catch (NSException *exception) {
        sg_sheet = nil;
        SGLog(@"whats new: presenting threw (%@)", exception.name);
    }
}

void SGShowWhatsNew(void) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ SGShowWhatsNew(); });
        return;
    }
    if (sg_sheet || sg_sheetPending) return;
    sg_sheetPending = YES;
    sg_showWhatsNewAttempt(0);
}
