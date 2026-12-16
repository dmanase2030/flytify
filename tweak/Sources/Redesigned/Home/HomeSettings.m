// The redesign's Home page of Mod Settings: the Home redesign and Home look switches, Top picks and
// where its cards come from, what stays on Home, and one switch per shelf Home has shown lately
// (HomeShelves.m) -- the Hide Home sections switches, shown by default. Every switch is read as Home
// lays out or at launch, so a change needs a restart (SGRestartNote, which also makes this page offer
// the restart once per visit).
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Home.h"
#import "HomePins.h"
#import "Settings/SGPageStyle.h"

static NSString *const kFirstShelf = @"First shelf";

UIViewController *SGRHomeSettingsPage(void) {
    NSArray<NSString *> *shelves = SGRHomeShelvesSeen();
    NSArray<NSString *> *sources = [@[kFirstShelf] arrayByAddingObjectsFromArray:shelves];
    SGModRow *from = SGMenuRow(@"Cards from", sources, ^NSString *{ return SGRHomeTopPicksFrom() ?: kFirstShelf; }, ^(NSInteger index) {
        if (index == 0) [NSUserDefaults.standardUserDefaults removeObjectForKey:SGRKeyHomeTopPicksFrom];
        else [NSUserDefaults.standardUserDefaults setObject:sources[(NSUInteger)index] forKey:SGRKeyHomeTopPicksFrom];
    });
    SGModRow *redesign = SGWithTile(SGSwitchRow(@"Home redesign",
        @"A greeting header, a symbol and Show all on each shelf, tinted shelf panels, and cards that stagger in; off, Home as it was",
        SGRKeyHomeRedesign), @"house.fill",
        [UIColor colorWithRed:0xFF / 255.0 green:0x5C / 255.0 blue:0x8A / 255.0 alpha:1]);
    redesign.isNew = YES;
    SGModRow *look = SGSwitchRow(@"Home look", @"Top picks, the tinted shortcut pills and the title's glass pill; off, Home as the redesign had it", SGRKeyHomeLook);
    SGModRow *topPicks = SGRHomeTopPicksRow();
    topPicks.waitsOn = SGRKeyHomeLook;
    from.waitsOn = SGRKeyHomeTopPicks;
    SGModRow *colour = SGSwitchRow(@"Color behind Top picks", nil, SGRKeyHomeTopPicksColour);
    colour.waitsOn = SGRKeyHomeTopPicks;

    NSMutableArray<SGModRow *> *rows = [NSMutableArray array];
    for (NSString *identity in shelves) {
        SGModRow *row = SGWithSymbol(SGShownRow(identity, nil, SGRHomeShelfHideKey(identity)),
                                     SGRHomeShelfSymbol(identity));
        row.isNew = YES;
        [rows addObject:row];
    }
    if (!rows.count) [rows addObject:SGStatRow(@"None seen yet", ^NSString *{ return @""; })];

    SGModRow *pins = SGWithTile(SGSwitchRow(@"Pinned on Home",
        @"Songs, playlists, albums and artists you pin from their menu, up top before Top picks; hold a pinned card to unpin it",
        SGRKeyHomePinsOn), @"pin.fill",
        [UIColor colorWithRed:0xFF / 255.0 green:0x5C / 255.0 blue:0x8A / 255.0 alpha:1]);
    pins.isNew = YES;
    SGModRow *clearPins = SGActionRow(@"Clear pins", @"Take every pinned card off Home", ^{
        if (!SGRHomePins().count) return;
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Clear pins?"
            message:@"Every pinned card comes off Home." preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Clear" style:UIAlertActionStyleDestructive
            handler:^(UIAlertAction *action) { SGRHomePinsClear(); }]];
        [SGTopController() presentViewController:alert animated:YES completion:nil];
    });
    clearPins.isNew = YES;

    SGModRow *shortcuts = SGWithSymbol(SGShownRow(@"Shortcuts", nil, SGRKeyHomeHideShortcuts), @"square.grid.2x2.fill");
    shortcuts.isNew = YES;
    SGModRow *dj = SGWithSymbol(SGShownRow(@"DJ", nil, SGRKeyHomeHideDJ), @"waveform");
    dj.isNew = YES;

    return [[SGModPage alloc] initWithTitle:@"Home" intro:SGRestartNote sections:@[
        SGNotedSection(nil, @[redesign, look, topPicks, pins, clearPins, from, colour],
                       @"A shelf Home does not show today leaves Top picks off until it is back. Cards from can name Recents, so recently played gets the large cards."),
        SGSection(@"Hide Home sections", @[
            shortcuts,
            dj,
            SGOptionRow(@"Song suggestions", @"Spotify's carousel of songs to try, when Home offers one", SGRKeyHomeSongSuggestions),
            SGOptionRow(@"Video and playlist previews", @"The cards that play as Home scrolls", SGRKeyHomePreviews),
        ]),
        SGNotedSection(@"Shelves", rows, @"The shelves Home has shown in the last 30 days, shown until switched off here. A shelf is known by its heading, so one "
                                         @"Spotify names differently in another language is listed again."),
    ] footer:nil];
}
