// Animated covers everywhere (Appearance): the playing track's Canvas or Apple Music animated
// cover moving in the small covers that show it -- the mini player, and the playing row's cover
// in Library, Search, Home and track lists. On until switched off, and it follows the Animated
// covers switch of the Albums page: either off keeps every small cover still. Reduce Motion and
// Low Power Mode keep them still too, and a cover off screen pauses rather than decoding.
#import <UIKit/UIKit.h>

#define SGRKeyAnimatedCoversEverywhere @"spotifyglass.redesign.animatedCoversEverywhere"
BOOL SGRAnimatedCoversEverywhereOn(void);

// Lays the playing track's clip over `cover`, clipped to its corners, looping muted; takes it
// off when the track changes, has no clip, or the setting is off. Cheap to call on every layout
// pass of the cover: the same track again is a no-op. The cover keeps its own still image under
// the clip, so a track with no clip looks exactly as shipped.
void SGRAnimateCover(UIView *cover);
// The same, for a cover that always shows the playing track (the mini player): on a track
// change the last track's clip is taken off at once and the new track's is looked up, without
// waiting for a layout pass to notice. A row's cover only has its clip taken off; its next
// layout decides whether it shows the playing track again.
void SGRAnimateCoverFollowing(UIView *cover);
// Takes the clip off a cover that no longer shows the playing track (a reused cell).
void SGRStopAnimatedCover(UIView *cover);
