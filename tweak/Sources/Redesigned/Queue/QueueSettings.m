// The redesign's Queue page of Mod Settings: the Queue redesign switch.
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

    return [[SGModPage alloc] initWithTitle:@"Queue" intro:SGRestartNote sections:@[
        SGNotedSection(nil, @[redesign],
                       @"The queue itself is Spotify's: the same tracks in the same order, "
                       @"dragging to reorder, swiping and clearing in Spotify's queue sheet, "
                       @"drawn the redesign's way while the Queue redesign switch is on."),
    ] footer:nil];
}
