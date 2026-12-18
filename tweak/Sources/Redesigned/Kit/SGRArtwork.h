// Artwork at the size it is drawn, not the size Spotify loaded it for.
//
// A row's 64pt thumbnail copied into a 174pt library card is a small bitmap stretched over
// three times the points (and nine times the pixels): the grid's covers went soft and
// pixelated, mosaics worst of all. Spotify's image id names the picture and its size in
// one string (Kit/SGRBridges.h: the first 16 digits are the size, the last 24 the
// picture), and the same picture is served larger from i.scdn.co under a larger size
// prefix. So where the artwork view or the component holding it still names its picture
// -- a URL or image id in a string ivar, or behind an imageURL/url/artworkURL getter --
// the largest copy is fetched and drawn instead. Where nothing names it, the bitmap is
// upscaled with a Lanczos filter and a light unsharp mask off the main thread, which is
// still softer than a real larger copy but no longer blocky. Either way the answer is
// cached, and a target reused for another cover in the meantime is left alone.
//
// Ownership: the cache is the Kit's; targets and sources are held weakly by the work in
// flight. Threading: call on the main thread; answers land on it.
#import <UIKit/UIKit.h>

// Draws `source`'s picture into `target` at up to `points` points across, upgrading it
// as above when the bitmap Spotify loaded is smaller than that at the screen's scale.
// The source picture is put in first, so there is never a blank where a cover was.
void SGRUpgradeArtwork(UIImageView *source, UIImageView *target, CGFloat points);

// Whether `target` already shows the upgraded copy of `source`'s picture, so a caller
// that is handed the same source again need not put the small copy back.
BOOL SGRArtworkUpgradedFor(UIImageView *target, UIImageView *source);

// Cover quality and style (Appearance -> Covers). Quality: 0 Standard (upgrade only a
// clearly-too-small bitmap), 1 High (the shipped behavior), 2 Max (always the largest
// copy Spotify serves, more data). Style: 0 Rounded, 1 Square, 2 Circle, 3 Card
// (border and shadow), 4 Minimal (flat, small radius). Border and shadow are their own
// switches on top of the style. Read on every call; rows take them up as they lay out.
#define SGRKeyCoverQuality @"spotifyglass.redesign.coverQuality"
#define SGRKeyCoverStyle @"spotifyglass.redesign.coverStyle"
#define SGRKeyCoverBorder @"spotifyglass.redesign.coverBorder"
#define SGRKeyCoverShadow @"spotifyglass.redesign.coverShadow"
NSInteger SGRArtworkQualityValue(void);
NSInteger SGRArtworkStyle(void);
// The style applied to a cover view at the radius its screen shipped with. A cover
// Spotify already made a circle (an artist) keeps its circle under Rounded and Minimal.
void SGRApplyCoverStyle(UIView *cover, CGFloat baseRadius);
// Upgrade a row's own cover in place: Spotify loaded a thumbnail for its shipped size,
// then Row/Cover size drew it larger, which is the soft cover in Library lists and
// track rows. Called from the layout pass that styles the row, so a small image Spotify
// sets again on reuse is upgraded again; a cover already upgraded is left alone.
void SGRUpgradeArtworkInPlace(UIImageView *view);

// Forget any upgrade state recorded on `view` -- what it was waiting on and what it was
// upgraded from -- so a fetch still in flight for its old picture cannot land on whatever
// the view shows next. For a reused cell that no longer reads as a row. nil-safe.
void SGRArtworkClearState(UIImageView *view);

// Dev Mode's clear: the in-memory upgraded covers, the failure latch and the on-disk
// artwork URL cache. Covers refetch as rows draw; in-flight work is left to land or
// be refused by its identity checks. Main thread.
void SGRArtworkClearCache(void);
