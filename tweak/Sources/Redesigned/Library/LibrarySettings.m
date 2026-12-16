// The redesign's Library page of Mod Settings: the Library redesign switch, read at launch
// (SGRLibraryRedesignOn, cached), so a change needs a restart (SGRestartNote, which also makes this
// page offer the restart once per visit), and the layout the page starts in, which the toggle in the
// Library's own header writes too and which applies at once, so its row stands aside from that offer.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Library.h"

BOOL SGRLibraryRedesignOn(void) {
    static int state = -1;
    if (state < 0) state = SGEnabled(SGRKeyLibraryRedesign) ? 1 : 0;
    return state == 1;
}

BOOL SGRLibraryGridMode(void) {
    return SGFlag(SGRKeyLibraryGrid, YES);
}

UIViewController *SGRLibrarySettingsPage(void) {
    SGModRow *redesign = SGWithTile(SGSwitchRow(@"Library redesign",
        @"A grid of big covers or a list, a shortcut row for Liked Songs and Recents, and the chosen "
        @"filter chip in the accent; off, the Library as it was",
        SGRKeyLibraryRedesign), @"books.vertical.fill",
        [UIColor colorWithRed:0xFF / 255.0 green:0x5C / 255.0 blue:0x8A / 255.0 alpha:1]);
    redesign.isNew = YES;

    SGModRow *layout = SGWithTile(SGMenuRow(@"Library layout", @[@"Grid", @"List"],
        ^NSString *{ return SGRLibraryGridMode() ? @"Grid" : @"List"; },
        ^(NSInteger index) { SGSetEnabled(SGRKeyLibraryGrid, index == 0); }),
        @"square.grid.2x2.fill",
        [UIColor colorWithRed:0xFF / 255.0 green:0x5C / 255.0 blue:0x8A / 255.0 alpha:1]);
    layout.subtitle = @"The toggle in the Library's header switches it there, at once";
    layout.isNew = YES;
    layout.appliesAtOnce = YES;
    layout.waitsOn = SGRKeyLibraryRedesign;

    return [[SGModPage alloc] initWithTitle:@"Library" intro:SGRestartNote sections:@[
        SGNotedSection(nil, @[redesign, layout],
                       @"Your Library itself is Spotify's either way: the same playlists, albums and artists, "
                       @"the same sort, filters, search, taps and long presses, drawn the redesign's way "
                       @"while this is on."),
    ] footer:nil];
}
