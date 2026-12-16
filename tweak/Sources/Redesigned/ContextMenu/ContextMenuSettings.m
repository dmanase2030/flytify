// The redesign's Context menus page of Mod Settings: the Context menu redesign switch. It is read at
// launch (SGRContextMenuRedesignOn, cached), so a change needs a restart (SGRestartNote, which also makes
// this page offer the restart once per visit).
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "ContextMenu.h"

BOOL SGRContextMenuRedesignOn(void) {
    static int state = -1;
    if (state < 0) state = SGEnabled(SGRKeyContextMenuRedesign) ? 1 : 0;
    return state == 1;
}

UIViewController *SGRContextMenuSettingsPage(void) {
    SGModRow *redesign = SGWithTile(SGSwitchRow(@"Context menu redesign",
        @"Holding a song, album, artist or playlist opens its menu on glass, the cover and title on a "
        @"card over icon rows, destructive rows in red; off, Spotify's menu as it was",
        SGRKeyContextMenuRedesign), @"ellipsis.circle.fill",
        [UIColor colorWithRed:0xFF / 255.0 green:0x5C / 255.0 blue:0x8A / 255.0 alpha:1]);
    redesign.isNew = YES;

    return [[SGModPage alloc] initWithTitle:@"Context menus" intro:SGRestartNote sections:@[
        SGNotedSection(nil, @[redesign],
                       @"The menu itself is Spotify's either way: the same actions in the same order, "
                       @"drawn the redesign's way while this is on. The player's and the pages' more "
                       @"buttons keep opening the system menu either way."),
    ] footer:nil];
}
