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
