// The redesign's Queue page of Mod Settings: the Queue style choice and the Queue redesign switch.
// The switch is read at launch
// (SGRQueueRedesignOn, cached), so a change needs a restart (SGRestartNote, which also makes this page
// offer the restart once per visit).
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Redesigned/Kit/SGRAccent.h"
#import "Queue.h"

BOOL SGRQueueRedesignOn(void) {
    static int state = -1;
    if (state < 0) state = SGEnabled(SGRKeyQueueRedesign) ? 1 : 0;
    return state == 1;
}

UIViewController *SGRQueueSettingsPage(void) {
    SGModRow *redesign = SGWithTile(SGSwitchRow(@"Queue redesign",
        @"Queue rows on glass cards, the playing track in the accent with its equalizer, and a drag "
        @"handle on every row; off, the queue as it was",
        SGRKeyQueueRedesign), @"text.line.first.and.arrowtriangle.forward",
        [UIColor colorWithRed:0xFF / 255.0 green:0x5C / 255.0 blue:0x8A / 255.0 alpha:1]);
    redesign.isNew = YES;

    // No choice here: the theme decides. Picking Apple Music in Appearance gives the in-player
    // queue; any other theme keeps the normal one. This row only says which is live.
    SGModRow *style = SGWithTile(SGStatRow(@"Queue style", ^NSString *{
        NSString *theme = [NSUserDefaults.standardUserDefaults stringForKey:SGRKeyThemeName];
        return [theme isEqualToString:@"Apple Music"] ? @"Apple Music theme" : @"Normal";
    }), @"text.line.first.and.arrowtriangle.forward",
        [UIColor colorWithRed:0xFF / 255.0 green:0x5C / 255.0 blue:0x8A / 255.0 alpha:1]);
    style.isNew = YES;

    return [[SGModPage alloc] initWithTitle:@"Queue" intro:SGRestartNote sections:@[
        SGNotedSection(nil, @[style, redesign],
                       @"Pick the Apple Music theme in Appearance and the queue opens in the player: "
                       @"small cover, shuffle, repeat and AutoMix pills, Continue Playing list. Any "
                       @"other theme keeps the normal queue sheet. The queue itself is Spotify's "
                       @"either way: the same tracks in the same order. In the player a tap plays "
                       @"that track; dragging to reorder, swiping and clearing stay in Spotify's "
                       @"queue sheet, drawn the redesign's way while the Queue redesign switch is on."),
    ] footer:nil];
}
