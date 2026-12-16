// The redesign's Search page of Mod Settings: the Search redesign switch. It is read at launch
// (SGRSearchRedesignOn, cached), so a change needs a restart (SGRestartNote, which also makes this
// page offer the restart once per visit).
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Search.h"

BOOL SGRSearchRedesignOn(void) {
    static int state = -1;
    if (state < 0) state = SGEnabled(SGRKeySearchRedesign) ? 1 : 0;
    return state == 1;
}

UIViewController *SGRSearchSettingsPage(void) {
    SGModRow *redesign = SGWithTile(SGSwitchRow(@"Search redesign",
        @"Category tiles on their cover art, recent searches as cards, and result rows like an album's, "
        @"with the playing track in the accent; off, Search as it was",
        SGRKeySearchRedesign), @"magnifyingglass",
        [UIColor colorWithRed:0xFF / 255.0 green:0x5C / 255.0 blue:0x8A / 255.0 alpha:1]);
    redesign.isNew = YES;

    return [[SGModPage alloc] initWithTitle:@"Search" intro:SGRestartNote sections:@[
        SGNotedSection(nil, @[redesign],
                       @"Search itself is Spotify's either way: the same categories, recents, results and taps, "
                       @"drawn the redesign's way while this is on."),
    ] footer:nil];
}
