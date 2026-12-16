// The chrome an album or playlist page wears over its full bleed header: a sticky mini header that
// fades in once the big header has scrolled away, and the decor a track row carries in place of a
// thumbnail -- its number, or the equalizer bars of the track that is playing.
//
// Dieu's screenshot is the spec (a cover filling the top of the page, centered title, a white Play
// pill, numbered rows); this is that, with the parts a screenshot cannot show: the mini header keeps
// the title and Play reachable down a long list, and the playing row says so without a thumbnail.
//
// Ownership: kept on the page or the cell under the caller's key, as the pinned ⋯ is.
// Threading: main thread only.
#import <UIKit/UIKit.h>

// The full bleed cover header on album and playlist pages; on until switched off (Albums settings).
// Off, the header block sits on the page's field color with no picture behind it.
#define SGRKeyFullBleedHeader @"spotifyglass.redesign.fullBleedHeader"
BOOL SGRFullBleedHeaderOn(void);

// The sticky mini header over `page`: small cover, title, and a white Play pill firing Spotify's own
// play control `play`. It fades and slides in as `scroll` passes `reveal` (the big header's height,
// less a little, in the scroll view's own offset terms) and back out above it. Cheap to call on
// every pass; nil title or play hides it. Kept on `page` under `key`.
void SGRStickyHeaderUpdate(UIView *page, const void *key, NSString *title, UIImage *cover,
                           UIView *play, UIScrollView *scroll, CGFloat reveal);
// As above, and `fadeView` (the big header's own title block) fades out as the sticky
// header fades in, so the two never show the title and Play at once (device, 2026-12-15:
// "Soft / Soft" and two Pause pills stacked). Pass nil where the page fades its own.
void SGRStickyHeaderUpdateFading(UIView *page, const void *key, NSString *title, UIImage *cover,
                                 UIView *play, UIScrollView *scroll, CGFloat reveal, UIView *fadeView);

// The largest scroll view under `page`: the page's list, for the sticky header to watch.
UIScrollView *SGRPageScrollView(UIView *page);

// A track row's leading decor, drawn in `row` at `frame` (a cover the caller drew, or the gutter
// the caller made by shifting the text): the track's `number` in muted text where a number is
// given, or, while it is the playing track, three thin accent equalizer bars 10pt tall -- a small
// dark chip at a cover's bottom corner where the frame is a cover (number 0), in the gutter where
// it is one -- animating unless `paused` or Reduce Motion. The title
// label takes the accent while playing and its own color back after. Rows stagger in on a page's
// first load: `stagger` is the row's place in that first screenful, -1 for no stagger. Kept on
// `cell` under `key`; call SGRRowDecorRestore before the cell's next layout pass and on reuse.
void SGRDecorateTrackRow(UIView *cell, const void *key, UIView *row, CGRect frame, NSInteger number,
                         BOOL playing, BOOL paused, UILabel *title, NSInteger stagger);
void SGRRowDecorRestore(UIView *cell, const void *key);

// Whether `title`/`artist` is the track Spotify has now, and whether it is paused. Read from the
// shared player state; a title match with no artist to compare still counts.
BOOL SGRRowIsPlaying(NSString *title, NSString *artist, BOOL *paused);
