// Local files player: plays music files the user owns, imported from the Files app into the app
// container. Their own files only -- nothing is downloaded or fetched. Works under either look.
#import <UIKit/UIKit.h>

// Plays the next local track on its own when one ends; on unless switched off on the page.
#define SGKeyLocalPlayerAutoplayNext @"spotifyglass.localFiles.autoplayNext"

// The Local files page, pushable onto Spotify's stack like every page of the mod's.
UIViewController *SGLocalFilesPage(void);
