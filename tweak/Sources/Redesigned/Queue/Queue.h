// The Queue redesign: Spotify's queue sheet (the bottom sheet queue the redesign's glass design forces,
// Kit/SGRGlassDesign.x) kept, with its controllers, list and rows, and drawn the redesign's way while the
// Queue redesign switch is on. Its settings are the Queue page of Mod Settings (QueueSettings.m).
//
//     QueueRows.x       each queue row on a glass card with its cover at the Kit's thumbnail radius, the
//                       playing track in the accent with the equalizer bars over its cover, a visible drag
//                       handle at the trailing edge, and the section headings and a Clear queue control,
//                       where Spotify shows them, in the redesign's colors
//     QueuePanel.x      the queue in the player, the Music app's way: the cover shrunk to a thumbnail
//                       beside the title, shuffle/repeat/AutoMix pills wired to the player's own
//                       commands, and the Continue Playing list from the player's state, over the
//                       artwork band while Spotify's scrubber, controls, volume and footer stay pinned
//     QueueSettings.m   the Queue page of Mod Settings: which queue the theme gives, and the Queue redesign switch
//
// Nothing about the queue itself changes: the same tracks in the same order, and reordering, swiping a
// row away and clearing the queue stay Spotify's own actions, reached the way Spotify reaches them; this
// only paints, and adds no control of its own, so no row or button here can go dead. There is no recorded
// tree of the queue sheet in the repo, so a row is known by what can be checked rather than a class
// guessed at: a cover, title and subtitle row inside a hierarchy that names the queue, and never inside
// the context menu sheet, Search, Your Library or Mod Settings. The first row styled is logged, so a
// device log says what was actually found.
//
// Every hook installs only while Redesigned UI is on (SGRedesignedUI).
// Threading: main thread only.
#import <UIKit/UIKit.h>

// The Queue redesign (QueueSettings.m): queue rows on glass cards, the playing track in the accent with
// its equalizer, and a visible drag handle on every row. On until switched off; off, the queue as it was
// before it. Read at launch (SGRQueueRedesignOn).
#define SGRKeyQueueRedesign @"spotifyglass.redesign.queue.redesign"
BOOL SGRQueueRedesignOn(void);
// Which queue the player's queue glyph opens follows the theme: the Apple Music theme (Appearance)
// opens the queue in the player (QueuePanel.x); every other theme, and no theme picked, opens the
// normal Flytify queue (Spotify's queue sheet drawn the redesign's way, QueueRows.x). Read live as
// the footer lays out, so picking a theme applies the next time the player opens.
BOOL SGRQueueAppleStyleOn(void);
UIViewController *SGRQueueSettingsPage(void);   // for Mod Settings (App/ModSettings.x)
