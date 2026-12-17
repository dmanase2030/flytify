// The songs the setup is built around: each user's own saved and most-played songs, never a
// stock list while theirs can be named. Harvested once when the setup opens, from what the
// tweak can already reach inside the logged-in app: the track playing or last played, the
// user's Home pins, their Listening stats top tracks, the covers standing on Home's shelves,
// and the last harvest kept in defaults. Only an empty library falls back to a sample set.
// No network beyond the artwork addresses Spotify itself handed out; covers are fetched,
// downsampled and cached bounded. Threading: main thread; artwork answers land on it.
#import <UIKit/UIKit.h>

@interface SGSetupSong : NSObject
@property (nonatomic, copy) NSString *title, *artist, *album;
@property (nonatomic, copy) NSURL *artworkURL;   // nil: no address named, placeholder cover
@property (nonatomic, strong) UIImage *image;    // a cover already on the phone, when harvested
@property (nonatomic) BOOL sample;               // from the fallback set, not the user's library
@end

// The user's songs, best first (playing/last, pins, top tracks, cached), at most twelve,
// deduped by title and artist. `home` is the page the setup presents over: its shelf covers
// join the mosaic pool. Synchronous and bounded; never throws.
NSArray<SGSetupSong *> *SGSetupSongsHarvest(UIView *home);
// Covers standing on Home, for the loading mosaic: bounded one-time walk, downsampled copies.
NSArray<UIImage *> *SGSetupMosaicCovers(UIView *home, NSArray<SGSetupSong *> *songs);
// Puts a song's cover into `view` (placeholder first), fetched and downsampled off the main
// thread; a view re-asked for another song never gets the first one's cover.
void SGSetupSongCover(SGSetupSong *song, UIImageView *view, CGFloat points);
