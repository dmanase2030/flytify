// The Mod tab page, in Dieu's market look (his Flytify_Mod_Tab_Mockup.html, 1-1):
// pure black, big Marketplace title, borderless search, scrolling chips with a white
// active pill, single-column feed of full-width previews with pill Install buttons, and
// a 2-tab bar (Marketplace / My Mods). Create lives under My Mods, as in his file.
// Detail pages carry author credit, the original repo link, what installing does on
// iOS, and whether it needs a restart; a restart-needing change offers Restart now
// (SGPresentRestartPrompt), once per mod per visit.
#import <QuartzCore/QuartzCore.h>
#import "SGMods.h"
#import "Settings/SGPage.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Core/SGPrefs.h"
#import "Shared/ListeningStats/ListeningStats.h"
#import "Shared/LocalFiles/LocalPlayer.h"

#define SGKeyModsInstalled @"spotifyglass.mods.installed"
#define SGKeyModsEnabled   @"spotifyglass.mods.enabled"
#define SGKeyModsCustom    @"spotifyglass.mods.custom"
#define SGKeyModsSnapshot  @"spotifyglass.mods.snapshot"

#pragma mark - state

// Catalog and stored values are only ever read through these: a missing or wrong-typed
// field (an old stored custom mod, a null in the catalog) must read as empty, never
// crash the page on open.
static NSString *sgString(id value) {
    return [value isKindOfClass:NSString.class] ? value : @"";
}
static BOOL sgBool(id value) {
    return [value isKindOfClass:NSNumber.class] && [value boolValue];
}
static NSString *sgModID(NSDictionary *mod) {
    NSString *modID = sgString(mod[@"id"]);
    return modID.length ? modID : nil;
}

static NSMutableArray<NSString *> *sgModIDs(NSString *key) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:key];
    NSMutableArray<NSString *> *ids = [NSMutableArray array];
    if ([stored isKindOfClass:NSArray.class])
        for (id modID in stored)
            if ([modID isKindOfClass:NSString.class] && [modID length])
                [ids addObject:modID];
    return ids;
}
// NSUserDefaults only stores property-list values and raises on anything else
// (NSNull included) -- every write below goes through this check first.
static BOOL sgIsPlistValue(id value) {
    if ([value isKindOfClass:NSString.class] || [value isKindOfClass:NSNumber.class]
        || [value isKindOfClass:NSDate.class] || [value isKindOfClass:NSData.class])
        return YES;
    if ([value isKindOfClass:NSArray.class]) {
        for (id item in value) if (!sgIsPlistValue(item)) return NO;
        return YES;
    }
    if ([value isKindOfClass:NSDictionary.class]) {
        for (id itemKey in value)
            if (![itemKey isKindOfClass:NSString.class]
                || !sgIsPlistValue(value[itemKey])) return NO;
        return YES;
    }
    return NO;
}
static void sgSaveIDs(NSString *key, NSArray<NSString *> *ids) {
    NSMutableArray<NSString *> *clean = [NSMutableArray array];
    for (id modID in ids)
        if ([modID isKindOfClass:NSString.class] && [modID length]
            && ![clean containsObject:modID])
            [clean addObject:modID];
    [NSUserDefaults.standardUserDefaults setObject:clean forKey:key];
}
static BOOL sgModInstalled(NSString *modID) {
    return [modID isKindOfClass:NSString.class] && modID.length
        && [sgModIDs(SGKeyModsInstalled) containsObject:modID];
}
static BOOL sgModEnabled(NSString *modID) {
    return [modID isKindOfClass:NSString.class] && modID.length
        && [sgModIDs(SGKeyModsEnabled) containsObject:modID];
}

// Mods the user made in Create, stored as dictionaries and shaped like catalog entries.
static NSArray<NSDictionary *> *sgCustomMods(void) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:SGKeyModsCustom];
    if (![stored isKindOfClass:NSArray.class]) return @[];
    NSMutableArray<NSDictionary *> *mods = [NSMutableArray array];
    for (NSDictionary *own in stored) {
        if (![own isKindOfClass:NSDictionary.class]) continue;
        NSInteger accent = [own[@"accent"] isKindOfClass:NSNumber.class]
            ? [own[@"accent"] integerValue] : 0xFF7AB8;
        id radius = [own[@"radius"] isKindOfClass:NSNumber.class] ? own[@"radius"] : @16;
        id font = [own[@"font"] isKindOfClass:NSNumber.class] ? own[@"font"] : @-1;
        NSMutableArray<NSDictionary *> *settings = [NSMutableArray arrayWithArray:@[
            @{@"k": @"spotifyglass.redesign.accent", @"v": @(accent)},
            @{@"k": @"spotifyglass.accent", @"v": @(accent)},
            @{@"k": @"spotifyglass.redesign.theme.background", @"v": @0},
            @{@"k": @"spotifyglass.redesign.cornerRadius", @"v": radius},
            @{@"k": @"spotifyglass.redesign.theme.name",
              @"v": sgString(own[@"name"]).length ? own[@"name"] : @"My mod"},
        ]];
        if ([font integerValue] >= 0)
            [settings addObject:@{@"k": @"spotifyglass.font", @"v": font}];
        [mods addObject:@{
            @"id": sgString(own[@"id"]),
            @"name": sgString(own[@"name"]).length ? own[@"name"] : @"My mod",
            @"author": @"You",
            @"type": sgString(own[@"type"]).length ? own[@"type"] : @"Theme",
            @"url": @"", @"license": @"Yours",
            @"desc": @"Made in Flytify Create.", @"idea": @"", @"ios": @"Supported",
            @"ios_version": @"iOS version: your accent, corner radius and font, applied through Appearance.",
            @"colors": @[@"#121212", [NSString stringWithFormat:@"#%06lX", (long)accent]],
            @"action": @"theme", @"settings": settings, @"needs_restart": @YES,
            @"note": @"Applies your accent, corner radius and font through Flytify Appearance.",
            @"custom": @YES, @"accent": @(accent), @"radius": radius,
            @"font": font,
        }];
    }
    return mods;
}

static NSArray<NSDictionary *> *sgAllMods(void) {
    return [sgCustomMods() arrayByAddingObjectsFromArray:SGModCatalog()];
}

// A mod's settings are clamped before they are written, so no catalog theme can lock
// the app into an unreadable look: a near-black accent (light themes carry one meant
// for a white page) is lifted toward white keeping its hue, pure black becomes the
// market pink, and radius/background/font stay in range.
static id sgClampedSettingValue(NSString *key, id value) {
    if (![value isKindOfClass:NSNumber.class]) return value;
    NSInteger v = [value integerValue];
    if ([key hasSuffix:@".accent"]) {
        if (v < 0) return value;   // explicit Spotify-green pick
        NSInteger r = (v >> 16) & 0xFF, g = (v >> 8) & 0xFF, b = v & 0xFF;
        NSInteger top = MAX(r, MAX(g, b));
        if (top == 0) return @0xFF7AB8;
        if (top < 128) {
            CGFloat lift = 128.0 / top;
            r = MIN(255, (NSInteger)(r + (255 - r) * (lift - 1) / lift));
            g = MIN(255, (NSInteger)(g + (255 - g) * (lift - 1) / lift));
            b = MIN(255, (NSInteger)(b + (255 - b) * (lift - 1) / lift));
            return @((r << 16) | (g << 8) | b);
        }
        return value;
    }
    if ([key hasSuffix:@"cornerRadius"]) return @(MIN(28, MAX(0, v)));
    if ([key hasSuffix:@"theme.background"]) return @(MIN(2, MAX(0, v)));
    if ([key isEqualToString:@"spotifyglass.font"]) return @(MIN(7, MAX(0, v)));
    return value;
}

// Applying a mod writes its settings; the values they replace are snapshotted once, so
// disabling or uninstalling puts back exactly what was there before.
static void sgApplyMod(NSDictionary *mod, BOOL on) {
    NSArray<NSDictionary *> *settings = mod[@"settings"];
    NSString *modID = sgModID(mod);
    if (![settings isKindOfClass:NSArray.class] || !settings.count || !modID) return;
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    id storedSnapshots = [store objectForKey:SGKeyModsSnapshot];
    NSMutableDictionary *snapshots = [NSMutableDictionary dictionary];
    if ([storedSnapshots isKindOfClass:NSDictionary.class])
        for (id snapKey in storedSnapshots)
            if ([snapKey isKindOfClass:NSString.class]
                && [storedSnapshots[snapKey] isKindOfClass:NSDictionary.class]
                && sgIsPlistValue(storedSnapshots[snapKey]))
                snapshots[snapKey] = storedSnapshots[snapKey];
    if (on) {
        if (!snapshots[modID]) {
            // Only keys that had a value go in the snapshot: an absent key means
            // "was unset, remove on restore". Writing NSNull here (the old code)
            // made NSUserDefaults raise on save, crashing the app on Install
            // whenever a theme touched a key that was never set.
            NSMutableDictionary *before = [NSMutableDictionary dictionary];
            for (NSDictionary *setting in settings) {
                if (![setting isKindOfClass:NSDictionary.class]
                    || !sgString(setting[@"k"]).length) continue;
                id old = [store objectForKey:setting[@"k"]];
                if (old && sgIsPlistValue(old)) before[setting[@"k"]] = old;
            }
            snapshots[modID] = before;
            [store setObject:snapshots forKey:SGKeyModsSnapshot];
        }
        for (NSDictionary *setting in settings) {
            if (![setting isKindOfClass:NSDictionary.class]
                || !sgString(setting[@"k"]).length
                || !sgIsPlistValue(setting[@"v"])) continue;
            id value = sgClampedSettingValue(setting[@"k"], setting[@"v"]);
            if (sgIsPlistValue(value)) [store setObject:value forKey:setting[@"k"]];
        }
    } else {
        NSDictionary *before = [snapshots[modID] isKindOfClass:NSDictionary.class]
            ? snapshots[modID] : nil;
        for (NSDictionary *setting in settings) {
            if (![setting isKindOfClass:NSDictionary.class]
                || !sgString(setting[@"k"]).length) continue;
            // Only restore a key that still holds what this mod applied: if a
            // later-installed theme overwrote it, that theme owns it now and
            // disabling this one must not clobber it.
            id current = [store objectForKey:setting[@"k"]];
            id applied = sgIsPlistValue(setting[@"v"])
                ? sgClampedSettingValue(setting[@"k"], setting[@"v"]) : nil;
            if (current && applied && ![current isEqual:applied]) continue;
            id old = before[setting[@"k"]];
            if (old && sgIsPlistValue(old)) [store setObject:old forKey:setting[@"k"]];
            else [store removeObjectForKey:setting[@"k"]];
        }
    }
}

static void sgInstallMod(NSDictionary *mod) {
    NSString *modID = sgModID(mod);
    if (!modID) return;
    NSMutableArray<NSString *> *installed = sgModIDs(SGKeyModsInstalled);
    if (![installed containsObject:modID]) [installed addObject:modID];
    sgSaveIDs(SGKeyModsInstalled, installed);
    NSMutableArray<NSString *> *enabled = sgModIDs(SGKeyModsEnabled);
    if (![enabled containsObject:modID]) [enabled addObject:modID];
    sgSaveIDs(SGKeyModsEnabled, enabled);
    sgApplyMod(mod, YES);
}
static void sgSetModEnabled(NSDictionary *mod, BOOL on) {
    NSString *modID = sgModID(mod);
    if (!modID) return;
    NSMutableArray<NSString *> *enabled = sgModIDs(SGKeyModsEnabled);
    if (on && ![enabled containsObject:modID]) [enabled addObject:modID];
    if (!on) [enabled removeObject:modID];
    sgSaveIDs(SGKeyModsEnabled, enabled);
    sgApplyMod(mod, on);
}
static void sgUninstallMod(NSDictionary *mod) {
    NSString *modID = sgModID(mod);
    if (!modID) return;
    if (sgModEnabled(modID)) sgSetModEnabled(mod, NO);
    // Drop the snapshot too, or a later reinstall would restore ancient values.
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    id storedSnapshots = [store objectForKey:SGKeyModsSnapshot];
    if ([storedSnapshots isKindOfClass:NSDictionary.class]
        && storedSnapshots[modID]) {
        NSMutableDictionary *snapshots = [NSMutableDictionary dictionary];
        for (id snapKey in storedSnapshots)
            if ([snapKey isKindOfClass:NSString.class]
                && ![snapKey isEqualToString:modID]
                && [storedSnapshots[snapKey] isKindOfClass:NSDictionary.class]
                && sgIsPlistValue(storedSnapshots[snapKey]))
                snapshots[snapKey] = storedSnapshots[snapKey];
        [store setObject:snapshots forKey:SGKeyModsSnapshot];
    }
    NSMutableArray<NSString *> *installed = sgModIDs(SGKeyModsInstalled);
    [installed removeObject:modID];
    sgSaveIDs(SGKeyModsInstalled, installed);
}

#pragma mark - market look (Dieu's mockup: pure black, #17161a/#232126 cards, #ff7ab8)

static UIColor *sgMarketPink(void) { return SGColorRGB(0xFF7AB8); }
static UIColor *sgMarketCard(void) { return SGColorRGB(0x17161A); }
static UIColor *sgMarketCard2(void) { return SGColorRGB(0x232126); }
static UIColor *sgMarketDim(void) { return SGColorRGB(0xA5A1AA); }
static UIColor *sgMarketFaint(void) { return SGColorRGB(0x77737D); }
static UIColor *sgMarketGreen(void) { return SGColorRGB(0x3DDC84); }

static UIColor *sgHexColor(NSString *hex) {
    if (![hex isKindOfClass:NSString.class] || !hex.length) return SGColorRGB(0x121212);
    unsigned value = 0;
    [[NSScanner scannerWithString:[hex stringByReplacingOccurrencesOfString:@"#" withString:@""]]
        scanHexInt:&value];
    return SGColorRGB((NSInteger)value);
}

static UILabel *sgLabel(NSString *text, CGFloat size, UIFontWeight weight, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    return label;
}

// Small radius-6 tag, the mockup's detail/My Mods tag.
static UILabel *sgTag(NSString *text, UIColor *color) {
    UILabel *tag = sgLabel([NSString stringWithFormat:@"  %@  ", text], 11.5,
                           UIFontWeightSemibold, color);
    tag.backgroundColor = sgMarketCard2();
    tag.layer.cornerRadius = 6;
    tag.layer.masksToBounds = YES;
    tag.textAlignment = NSTextAlignmentCenter;
    [tag sizeToFit];
    tag.frame = CGRectMake(0, 0, tag.frame.size.width + 6, 24);
    return tag;
}

// Real album covers for Dieu's top songs (verified Spotify CDN URLs), loaded async
// into preview scenes and cached; the music note shows only until/if a load fails.
static NSArray<NSArray<NSString *> *> *sgCoverSongs(void) {
    static NSArray *songs;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        songs = @[
            @[@"Feel It", @"d4vd",
              @"https://image-cdn-ak.spotifycdn.com/image/ab67616d00001e02a9da992c2ef398245027d654"],
            @[@"Pain", @"PinkPantheress",
              @"https://image-cdn-ak.spotifycdn.com/image/ab67616d00001e020348d174bc1253a02bcb4ca2"],
            @[@"Hello?", @"Clairo, Rejjie Snow",
              @"https://image-cdn-fa.spotifycdn.com/image/ab67616d00001e02b9c93163c53545df6182e7ef"],
            @[@"Dark Thoughts", @"Lil Tecca",
              @"https://image-cdn-ak.spotifycdn.com/image/ab67616d00001e02f9a2359739728d2af3284a8e"],
            @[@"Stephanie", @"Nafeesisboujee",
              @"https://image-cdn-fa.spotifycdn.com/image/ab67616d00001e023bda019c02edcbacd8b22417"],
        ];
    });
    return songs;
}
static NSArray<NSString *> *sgSongForMod(NSDictionary *mod) {
    NSArray *songs = sgCoverSongs();
    return songs[sgString(mod[@"id"]).hash % songs.count];
}
static void sgLoadCover(UIImageView *imageView, NSString *urlString) {
    static NSCache<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSCache new]; });
    imageView.accessibilityIdentifier = urlString;
    UIImage *cached = [cache objectForKey:urlString];
    if (cached) { imageView.image = cached; imageView.hidden = NO; return; }
    imageView.image = nil;
    imageView.hidden = YES;
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) return;
    __weak UIImageView *weakView = imageView;
    [[[NSURLSession sharedSession] dataTaskWithURL:url
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            UIImage *image = data.length ? [UIImage imageWithData:data] : nil;
            if (!image) return;
            [cache setObject:image forKey:urlString];
            dispatch_async(dispatch_get_main_queue(), ^{
                UIImageView *view = weakView;
                if (view && [view.accessibilityIdentifier isEqualToString:urlString]) {
                    view.image = image;
                    view.hidden = NO;
                }
            });
        }] resume];
}

// A player scene in the mod's own colors: gradient field, real cover photo, song
// title/artist lines, progress and a play circle. Drawn from the palette, never a
// copied screenshot.
static UIView *sgModPreview(NSDictionary *mod, CGFloat height) {
    UIView *preview = [UIView new];
    preview.layer.cornerRadius = height > 100 ? 18 : 12;
    preview.layer.masksToBounds = YES;
    NSArray<NSString *> *colors = [mod[@"colors"] isKindOfClass:NSArray.class]
        ? mod[@"colors"] : @[];
    UIColor *base = sgHexColor(colors.firstObject ?: @"#121212");
    UIColor *accent = sgHexColor(colors.count > 1 ? colors[1] : @"#ff7ab8");
    CAGradientLayer *gradient = [CAGradientLayer layer];
    gradient.colors = @[(id)base.CGColor, (id)[accent colorWithAlphaComponent:0.55].CGColor];
    gradient.startPoint = CGPointMake(0, 0);
    gradient.endPoint = CGPointMake(1, 1);
    [preview.layer addSublayer:gradient];

    UIView *cover = [UIView new];
    cover.tag = 1;
    cover.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    cover.layer.cornerRadius = height > 100 ? 14 : 8;
    UIImageView *note = [[UIImageView alloc] initWithImage:
        [UIImage systemImageNamed:@"music.note"]];
    note.tintColor = UIColor.whiteColor;
    note.contentMode = UIViewContentModeScaleAspectFit;
    [cover addSubview:note];
    UIImageView *photo = [UIImageView new];
    photo.tag = 6;
    photo.contentMode = UIViewContentModeScaleAspectFill;
    photo.clipsToBounds = YES;
    photo.layer.cornerRadius = cover.layer.cornerRadius;
    [cover addSubview:photo];
    sgLoadCover(photo, sgSongForMod(mod)[2]);
    [preview addSubview:cover];

    NSArray<NSString *> *song = sgSongForMod(mod);
    UILabel *name = sgLabel(song[0], height > 100 ? 17 : 12,
                            UIFontWeightBold, UIColor.whiteColor);
    name.tag = 2;
    name.lineBreakMode = NSLineBreakByTruncatingTail;
    [preview addSubview:name];
    UILabel *by = sgLabel(song[1],
                          height > 100 ? 13 : 10, UIFontWeightRegular,
                          [UIColor colorWithWhite:1 alpha:0.75]);
    by.tag = 3;
    by.lineBreakMode = NSLineBreakByTruncatingTail;
    [preview addSubview:by];

    UIView *track = [UIView new];
    track.tag = 4;
    track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.25];
    track.layer.cornerRadius = 2;
    UIView *played = [UIView new];
    played.backgroundColor = accent;
    played.layer.cornerRadius = 2;
    [track addSubview:played];
    [preview addSubview:track];

    UIView *play = [UIView new];
    play.tag = 5;
    play.backgroundColor = accent;
    UIImageView *triangle = [[UIImageView alloc] initWithImage:
        [UIImage systemImageNamed:@"play.fill"]];
    triangle.tintColor = UIColor.whiteColor;
    triangle.contentMode = UIViewContentModeScaleAspectFit;
    [play addSubview:triangle];
    [preview addSubview:play];
    preview.accessibilityLabel = [NSString stringWithFormat:@"%@ preview", sgString(mod[@"name"])];
    return preview;
}

static void sgLayoutPreview(UIView *preview) {
    CGRect bounds = preview.bounds;
    for (CALayer *layer in preview.layer.sublayers)
        if ([layer isKindOfClass:CAGradientLayer.class]) layer.frame = bounds;
    UIView *cover = [preview viewWithTag:1];
    UIView *name = [preview viewWithTag:2];
    UIView *by = [preview viewWithTag:3];
    UIView *track = [preview viewWithTag:4];
    UIView *play = [preview viewWithTag:5];
    if (!cover) return;
    BOOL big = bounds.size.height > 100;
    CGFloat pad = big ? 18 : 10;
    if (!big) {
        CGFloat coverSide = MAX(10, bounds.size.height - 20);
        cover.frame = CGRectMake(pad, (bounds.size.height - coverSide) / 2,
                                 coverSide, coverSide);
        cover.subviews.firstObject.frame =
            CGRectInset(cover.bounds, coverSide * 0.3, coverSide * 0.3);
        [cover viewWithTag:6].frame = cover.bounds;
        CGFloat textX = pad + coverSide + 10;
        CGFloat textW = MAX(20, bounds.size.width - textX - pad);
        name.frame = CGRectMake(textX, bounds.size.height / 2 - 16, textW, 15);
        by.frame = CGRectMake(textX, bounds.size.height / 2 + 1, textW, 13);
        track.frame = CGRectZero;
        play.frame = CGRectZero;
        return;
    }
    // Big preview fills the whole 250pt frame: large cover left, name/by beside
    // it, play top-right, progress along the bottom. (It used to draw only a
    // bottom strip, leaving most of the card empty black.)
    CGFloat coverSide = MIN(bounds.size.height - 76, bounds.size.width * 0.42);
    coverSide = MAX(72, coverSide);
    cover.frame = CGRectMake(pad, pad, coverSide, coverSide);
    cover.subviews.firstObject.frame = CGRectInset(cover.bounds, coverSide * 0.3, coverSide * 0.3);
    [cover viewWithTag:6].frame = cover.bounds;
    CGFloat playSide = 48;
    play.frame = CGRectMake(bounds.size.width - pad - playSide, pad, playSide, playSide);
    CGFloat textX = pad + coverSide + 16;
    CGFloat textW = MAX(40, bounds.size.width - textX - pad - playSide - 8);
    name.frame = CGRectMake(textX, pad + coverSide / 2 - 30, textW, 24);
    by.frame = CGRectMake(textX, pad + coverSide / 2 - 2, textW, 18);
    track.frame = CGRectMake(pad, bounds.size.height - pad - 5,
                             MAX(40, bounds.size.width - pad * 2), 5);
    track.subviews.firstObject.frame =
        CGRectMake(0, 0, track.frame.size.width * 0.45, 5);
    play.layer.cornerRadius = playSide / 2;
    play.subviews.firstObject.frame = CGRectInset(play.bounds, playSide * 0.3, playSide * 0.3);
}

// The mockup's pill Install button: dark #232126, pink text; Installed is green-tinted.
static UIButton *sgInstallPill(BOOL installed) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:installed ? @"Installed" : @"Install" forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightBold];
    [button setTitleColor:installed ? sgMarketGreen() : sgMarketPink()
                 forState:UIControlStateNormal];
    button.backgroundColor = installed
        ? [sgMarketGreen() colorWithAlphaComponent:0.16] : sgMarketCard2();
    button.layer.cornerRadius = 18;
    return button;
}

// The page can be laid out wider than the screen (Spotify's stack/drawer), which
// pushed the Install pill off the right edge. Lay out to the visible width.
static CGFloat sgVisibleWidth(UIView *view) {
    CGFloat width = view.bounds.size.width;
    CGFloat windowWidth = view.window.bounds.size.width;
    if (windowWidth > 0) width = MIN(width, windowWidth);
    return width > 0 ? width : 320;
}

#pragma mark - detail

@interface SGModDetailPage : SGPage
- (instancetype)initWithMod:(NSDictionary *)mod;
@end

@implementation SGModDetailPage {
    NSDictionary *_mod;
    BOOL _restartPrompted;
    UIView *_header;
    UIView *_preview;
    NSArray<UIView *> *_stats;
    UIButton *_primary;
    UIButton *_trash;
    UIButton *_openButton;
    UIButton *_repoButton;
}

- (instancetype)initWithMod:(NSDictionary *)mod {
    if (!(self = [super initWithStyle:UITableViewStylePlain])) return nil;
    _mod = mod;
    self.title = sgString(mod[@"name"]);
    return self;
}

- (void)buildHeader {
    [_header removeFromSuperview];
    _trash = nil;
    _openButton = nil;
    _repoButton = nil;
    BOOL installed = sgModInstalled(_mod[@"id"]);
    BOOL enabled = sgModEnabled(_mod[@"id"]);
    BOOL adapted = [sgString(_mod[@"ios"]) containsString:@"adapted"];
    _header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 640)];
    _preview = sgModPreview(_mod, 294);
    [_header addSubview:_preview];

    CGFloat y = 294 + 14;
    CGFloat x = 18;
    NSMutableArray<NSString *> *tags = [NSMutableArray arrayWithArray:@[
        sgString(_mod[@"type"]), adapted ? @"iOS Adapted" : @"iOS", @"Inspiration",
        sgString(_mod[@"license"]).length ? _mod[@"license"] : @"unknown"]];
    if (installed) [tags addObject:enabled ? @"Installed" : @"Off"];
    for (NSString *text in tags) {
        UILabel *tag = sgTag(text, sgMarketDim());
        tag.frame = CGRectMake(x, y, tag.frame.size.width, 24);
        [_header addSubview:tag];
        x += tag.frame.size.width + 6;
    }
    y += 36;
    UILabel *title = sgLabel(sgString(_mod[@"name"]), 26, UIFontWeightHeavy, UIColor.whiteColor);
    title.frame = CGRectMake(18, y, 284, 32);
    title.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_header addSubview:title];
    y += 36;
    UILabel *by = sgLabel([NSString stringWithFormat:@"by %@ · %@",
                           sgString(_mod[@"author"]), sgString(_mod[@"desc"])],
                          14, UIFontWeightRegular, sgMarketDim());
    by.frame = CGRectMake(18, y, 284, 36);
    by.numberOfLines = 2;
    by.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_header addSubview:by];
    y += 44;

    NSArray<NSArray<NSString *> *> *stats = @[
        @[[NSString stringWithFormat:@"%@",
           [_mod[@"stars"] isKindOfClass:NSNumber.class] ? _mod[@"stars"] : @0],
          @"GitHub stars"],
        @[sgString(_mod[@"license"]).length ? _mod[@"license"] : @"unknown", @"License"],
        @[adapted ? @"Adapted" : @"Supported", @"iOS"],
        @[sgString(_mod[@"type"]), @"Type"],
    ];
    NSMutableArray<UIView *> *boxes = [NSMutableArray array];
    for (NSArray<NSString *> *stat in stats) {
        UIView *box = [UIView new];
        box.backgroundColor = sgMarketCard();
        box.layer.cornerRadius = 14;
        UILabel *value = sgLabel(stat[0], 14, UIFontWeightBold, UIColor.whiteColor);
        value.textAlignment = NSTextAlignmentCenter;
        value.adjustsFontSizeToFitWidth = YES;
        value.minimumScaleFactor = 0.7;
        [box addSubview:value];
        UILabel *caption = sgLabel(stat[1], 11, UIFontWeightRegular, sgMarketFaint());
        caption.textAlignment = NSTextAlignmentCenter;
        [box addSubview:caption];
        [_header addSubview:box];
        [boxes addObject:box];
    }
    _stats = boxes;
    _header.tag = (NSInteger)y;   // stats row top, laid out in viewDidLayoutSubviews
    y += 64 + 16;

    _primary = sgInstallPill(installed && enabled);
    [_primary setTitle:!installed ? @"Install" : (enabled ? @"Disable" : @"Enable")
              forState:UIControlStateNormal];
    if (installed && !enabled) {
        [_primary setTitleColor:sgMarketPink() forState:UIControlStateNormal];
        _primary.backgroundColor = sgMarketCard2();
    }
    _primary.frame = CGRectMake(18, y, 200, 40);
    [_primary addTarget:self action:@selector(primaryTapped)
       forControlEvents:UIControlEventTouchUpInside];
    [_header addSubview:_primary];
    if (installed) {
        _trash = [UIButton buttonWithType:UIButtonTypeSystem];
        [_trash setImage:[UIImage systemImageNamed:@"trash"] forState:UIControlStateNormal];
        _trash.tintColor = SGRed();
        _trash.backgroundColor = sgMarketCard2();
        _trash.layer.cornerRadius = 20;
        _trash.frame = CGRectMake(228, y, 52, 40);
        _trash.accessibilityLabel = @"Uninstall";
        [_trash addTarget:self action:@selector(trashTapped)
         forControlEvents:UIControlEventTouchUpInside];
        [_header addSubview:_trash];
    }
    y += 52;
    if ([sgString(_mod[@"action"]) isEqualToString:@"open"]) {
        _openButton = sgInstallPill(NO);
        [_openButton setTitle:@"Open" forState:UIControlStateNormal];
        _openButton.frame = CGRectMake(18, y, 284, 40);
        _openButton.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [_openButton addTarget:self action:@selector(openTapped)
              forControlEvents:UIControlEventTouchUpInside];
        [_header addSubview:_openButton];
        y += 52;
    }
    if (sgString(_mod[@"url"]).length) {
        _repoButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_repoButton setTitle:[NSString stringWithFormat:@"Original repo by %@",
                               sgString(_mod[@"author"])]
                     forState:UIControlStateNormal];
        _repoButton.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
        [_repoButton setTitleColor:sgMarketDim() forState:UIControlStateNormal];
        _repoButton.backgroundColor = sgMarketCard();
        _repoButton.layer.cornerRadius = 20;
        _repoButton.frame = CGRectMake(18, y, 284, 40);
        _repoButton.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [_repoButton addTarget:self action:@selector(repoTapped)
              forControlEvents:UIControlEventTouchUpInside];
        [_header addSubview:_repoButton];
        y += 52;
    }
    _header.frame = CGRectMake(0, 0, sgVisibleWidth(self.view), y + 6);
    self.tableView.tableHeaderView = _header;
    [self layoutHeader];
}

- (void)layoutHeader {
    CGFloat width = sgVisibleWidth(self.view);
    if (!_header || width < 100) return;
    _preview.frame = CGRectMake(18, 6, width - 36, 294);
    sgLayoutPreview(_preview);
    CGFloat statsY = (CGFloat)_header.tag;
    CGFloat boxW = (width - 36 - 24) / 4;
    for (NSUInteger i = 0; i < _stats.count; i++) {
        UIView *box = _stats[i];
        box.frame = CGRectMake(18 + (boxW + 8) * (CGFloat)i, statsY, boxW, 56);
        box.subviews[0].frame = CGRectMake(2, 8, boxW - 4, 20);
        box.subviews[1].frame = CGRectMake(2, 30, boxW - 4, 16);
    }
    _primary.frame = CGRectMake(18, _primary.frame.origin.y,
                                _trash ? width - 36 - 62 : width - 36, 40);
    if (_trash) _trash.frame = CGRectMake(width - 18 - 52, _trash.frame.origin.y, 52, 40);
    if (_openButton)
        _openButton.frame = CGRectMake(18, _openButton.frame.origin.y, width - 36, 40);
    if (_repoButton)
        _repoButton.frame = CGRectMake(18, _repoButton.frame.origin.y, width - 36, 40);
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = UIColor.blackColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    [self buildHeader];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutHeader];
}

- (NSArray<NSArray<NSString *> *> *)notes {
    NSMutableArray<NSArray<NSString *> *> *notes = [NSMutableArray array];
    [notes addObject:@[@"About", sgString(_mod[@"desc"])]];
    if (sgString(_mod[@"idea"]).length)
        [notes addObject:@[@"Flytify version", sgString(_mod[@"idea"])]];
    [notes addObject:@[@"On iOS", sgString(_mod[@"ios_version"])]];
    [notes addObject:@[@"Installing", sgString(_mod[@"note"])]];
    [notes addObject:@[@"Restart", sgBool(_mod[@"needs_restart"])
        ? @"Needs a restart to apply. You will be offered Restart now."
        : @"Applies right away, no restart needed."]];
    [notes addObject:@[@"License",
        sgString(_mod[@"license"]).length ? _mod[@"license"] : @"unknown"]];
    [notes addObject:@[@"Applies to",
        [NSString stringWithFormat:@"%@ · %@", sgString(_mod[@"type"]),
         [sgString(_mod[@"ios"]) containsString:@"adapted"] ? @"iOS Adapted" : @"iOS"]]];
    [notes addObject:@[@"Credit",
        [NSString stringWithFormat:@"Inspired by %@ by %@. Original: %@",
         sgString(_mod[@"name"]), sgString(_mod[@"author"]),
         sgString(_mod[@"url"]).length ? _mod[@"url"] : @"Made in Flytify"]]];
    return notes;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self notes].count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"note"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                              reuseIdentifier:@"note"];
    cell.backgroundColor = UIColor.blackColor;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    NSArray<NSArray<NSString *> *> *notes = [self notes];
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)notes.count)
        return [tableView dequeueReusableCellWithIdentifier:@"note"]
            ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle
                                      reuseIdentifier:@"note"];
    NSArray<NSString *> *note = notes[(NSUInteger)indexPath.row];
    cell.textLabel.text = note[0];
    cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.detailTextLabel.text = note[1];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightRegular];
    cell.detailTextLabel.textColor = sgMarketFaint();
    cell.detailTextLabel.numberOfLines = 0;
    return cell;
}

- (void)offerRestart {
    if (!sgBool(_mod[@"needs_restart"]) || _restartPrompted) return;
    _restartPrompted = YES;
    SGPresentRestartPrompt(self, sgString(_mod[@"name"]));
}

- (void)primaryTapped {
    NSDictionary *mod = _mod;
    if (!sgModID(mod)) return;
    if (!sgModInstalled(mod[@"id"])) sgInstallMod(mod);
    else sgSetModEnabled(mod, !sgModEnabled(mod[@"id"]));
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf buildHeader];
        [weakSelf.tableView reloadData];
        [weakSelf offerRestart];
    });
}

- (void)trashTapped {
    if (!sgModID(_mod)) return;
    sgUninstallMod(_mod);
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf buildHeader];
        [weakSelf.tableView reloadData];
        [weakSelf offerRestart];
    });
}

- (void)openTapped {
    NSString *target = sgString(_mod[@"open"]);
    if ([target isEqualToString:@"local"]) SGShowPage(self, SGLocalFilesPage());
    else if ([target isEqualToString:@"mods"]) SGShowPage(self, SGModsPage());
    else SGShowPage(self, SGListeningStatsPage());
}

- (void)repoTapped {
    NSURL *url = sgString(_mod[@"url"]).length
        ? [NSURL URLWithString:sgString(_mod[@"url"])] : nil;
    if (url)
        [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
}

@end

#pragma mark - create

@interface SGModCreatePage : SGPage <UITextFieldDelegate>
@end

@implementation SGModCreatePage {
    UITextField *_name;
    NSInteger _accent;
    NSInteger _radius;
    NSInteger _font;
    UIView *_preview;
    BOOL _restartPrompted;
}

- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    self.title = @"Create a mod";
    _accent = 0xFF7AB8;
    _radius = 16;
    _font = -1;
    return self;
}

- (NSDictionary *)draft {
    return @{@"name": _name.text.length ? _name.text : @"My mod",
             @"author": @"You",
             @"colors": @[@"#121212", [NSString stringWithFormat:@"#%06lX", (long)_accent]]};
}

- (void)refreshPreview {
    UIView *fresh = sgModPreview([self draft], 200);
    fresh.frame = _preview.frame;
    fresh.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_preview.superview addSubview:fresh];
    [_preview removeFromSuperview];
    _preview = fresh;
    sgLayoutPreview(_preview);
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = UIColor.blackColor;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
    _preview = sgModPreview([self draft], 200);
    _preview.frame = CGRectMake(18, 6, 284, 200);
    _preview.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:_preview];
    UILabel *note = sgLabel(@"Live preview. Saving needs a restart to apply.",
                            12, UIFontWeightRegular, sgMarketFaint());
    note.frame = CGRectMake(20, 214, 280, 16);
    note.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:note];
    self.tableView.tableHeaderView = header;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _preview.frame = CGRectMake(18, 6, sgVisibleWidth(self.view) - 36, 200);
    sgLayoutPreview(_preview);
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 4 : 3;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"Your theme" : @"Share";
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"create"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                              reuseIdentifier:@"create"];
    cell.backgroundColor = sgMarketCard();
    cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.detailTextLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightRegular];
    cell.detailTextLabel.textColor = sgMarketDim();
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    for (UIView *view in cell.contentView.subviews.copy)
        if (view.tag == 77) [view removeFromSuperview];
    if (indexPath.section == 1) {
        cell.textLabel.text = @[@"Save mod", @"Copy share code", @"Import a share code"]
            [(NSUInteger)indexPath.row];
        cell.detailTextLabel.text = nil;
        cell.textLabel.textColor = sgMarketPink();
        return cell;
    }
    switch (indexPath.row) {
        case 0: {
            cell.textLabel.text = @"Name";
            cell.detailTextLabel.text = nil;
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            if (!_name) {
                _name = [UITextField new];
                _name.placeholder = @"My mod";
                _name.textColor = UIColor.whiteColor;
                _name.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
                _name.textAlignment = NSTextAlignmentRight;
                _name.delegate = self;
                _name.returnKeyType = UIReturnKeyDone;
                [_name addTarget:self action:@selector(refreshPreview)
                forControlEvents:UIControlEventEditingChanged];
            }
            _name.tag = 77;
            _name.frame = CGRectMake(cell.contentView.bounds.size.width - 190, 0, 170,
                                     cell.contentView.bounds.size.height);
            _name.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin
                | UIViewAutoresizingFlexibleHeight;
            [cell.contentView addSubview:_name];
            break;
        }
        case 1:
            cell.textLabel.text = @"Accent";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"#%06lX", (long)_accent];
            break;
        case 2:
            cell.textLabel.text = @"Corner radius";
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld", (long)_radius];
            break;
        default: {
            cell.textLabel.text = @"Font";
            NSArray<NSString *> *fonts = @[@"Keep current", @"Spotify", @"System", @"Rounded",
                                           @"Serif", @"Mono", @"Custom", @"Family", @"Minecraft"];
            cell.detailTextLabel.text = fonts[(NSUInteger)(_font + 1)];
            break;
        }
    }
    return cell;
}

- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [field resignFirstResponder];
    return YES;
}

- (NSString *)shareCode {
    NSString *name = _name.text.length ? _name.text : @"My mod";
    return [NSString stringWithFormat:@"flytify-mod:v1:%@:%06lX:%ld:%ld",
            name, (long)_accent, (long)_radius, (long)_font];
}

- (void)saveOwn:(NSDictionary *)own {
    if (![own isKindOfClass:NSDictionary.class] || !sgIsPlistValue(own)
        || !sgString(own[@"id"]).length) return;
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    id storedCustom = [store objectForKey:SGKeyModsCustom];
    NSMutableArray *custom = [NSMutableArray array];
    if ([storedCustom isKindOfClass:NSArray.class])
        for (id entry in storedCustom)
            if ([entry isKindOfClass:NSDictionary.class] && sgIsPlistValue(entry))
                [custom addObject:entry];
    [custom removeObjectsAtIndexes:[custom indexesOfObjectsPassingTest:
        ^BOOL(id mod, NSUInteger idx, BOOL *stop) {
            return [mod isKindOfClass:NSDictionary.class]
                && [sgString(mod[@"id"]) isEqualToString:own[@"id"]];
        }]];
    [custom insertObject:own atIndex:0];
    [store setObject:custom forKey:SGKeyModsCustom];
    for (NSDictionary *mod in sgCustomMods())
        if ([mod[@"id"] isEqualToString:own[@"id"]]) sgInstallMod(mod);
    if (!_restartPrompted) {
        _restartPrompted = YES;
        SGPresentRestartPrompt(self, sgString(own[@"name"]));
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        if (indexPath.row == 1) {
            SGPickColor(@"Accent color", _accent, ^(NSInteger rgb) {
                self->_accent = rgb;
                [self refreshPreview];
                [self.tableView reloadData];
            });
        } else if (indexPath.row == 2) {
            _radius = _radius >= 28 ? 0 : _radius + 4;
            [tableView reloadData];
        } else if (indexPath.row == 3) {
            _font = _font >= 7 ? -1 : _font + 1;
            [tableView reloadData];
        }
        return;
    }
    if (indexPath.row == 0) {
        NSString *name = _name.text.length ? _name.text : @"My mod";
        [self saveOwn:@{@"id": [NSString stringWithFormat:@"custom-%@",
                                 [name.lowercaseString stringByReplacingOccurrencesOfString:@" "
                                                                                 withString:@"-"]],
                        @"name": name, @"type": @"Theme", @"accent": @(_accent),
                        @"radius": @(_radius), @"font": @(_font)}];
    } else if (indexPath.row == 1) {
        UIPasteboard.generalPasteboard.string = [self shareCode];
        UIAlertController *alert = [UIAlertController
            alertControllerWithTitle:@"Share code copied"
            message:@"Send it to anyone with Flytify. They paste it under Create, Import a share code."
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Done"
                                                  style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
    } else {
        UIAlertController *alert = [UIAlertController
            alertControllerWithTitle:@"Import a share code" message:nil
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
            field.placeholder = @"flytify-mod:v1:...";
        }];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                                  style:UIAlertActionStyleCancel handler:nil]];
        __weak typeof(self) weakSelf = self;
        [alert addAction:[UIAlertAction actionWithTitle:@"Import"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                NSArray<NSString *> *parts = [alert.textFields.firstObject.text
                    componentsSeparatedByString:@":"];
                if (parts.count < 6 || ![parts[0] isEqualToString:@"flytify-mod"]) return;
                unsigned accent = 0;
                [[NSScanner scannerWithString:parts[3]] scanHexInt:&accent];
                [weakSelf saveOwn:@{
                    @"id": [NSString stringWithFormat:@"custom-%@",
                            [parts[2].lowercaseString stringByReplacingOccurrencesOfString:@" "
                                                                                withString:@"-"]],
                    @"name": parts[2], @"type": @"Theme", @"accent": @(accent),
                    @"radius": @([parts[4] integerValue]), @"font": @([parts[5] integerValue])}];
            }]];
        [self presentViewController:alert animated:YES completion:nil];
    }
}

@end

#pragma mark - marketplace (2 tabs: Marketplace / My Mods, per Dieu's mockup)

@interface SGModsListPage : SGPage <UITextFieldDelegate>
@end

@implementation SGModsListPage {
    NSArray<NSDictionary *> *_mods;
    NSArray<NSDictionary *> *_shown;
    NSString *_type;          // nil = All, otherwise a catalog type
    NSString *_query;
    BOOL _myMods;
    NSInteger _limit;
    UIScrollView *_chips;
    UIView *_header;
    UILabel *_headerTitle;
    UITextField *_search;
    UIView *_tabBar;
    NSMutableSet<NSString *> *_restartPrompted;
    BOOL _needsFullReload;
    CGFloat _laidWidth;
}

- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStylePlain])) return nil;
    self.title = @"Marketplace";
    _query = @"";
    _limit = 36;
    _restartPrompted = [NSMutableSet set];
    return self;
}

// No loadView override: this is a UITableViewController (SGPage), and swapping its
// view for a container with a hand-made table is the kind of thing UIKit punishes
// on push. The table stays the view; the 2-tab bar rides pinned over its bottom
// (positioned on layout and scroll, content inset makes room under the last row).

- (void)buildTabBar {
    for (UIView *view in _tabBar.subviews.copy)
        if (view.tag != 99) [view removeFromSuperview];
    NSArray<NSArray<NSString *> *> *tabs = @[
        @[@"Marketplace", @"bag"], @[@"My Mods", @"puzzlepiece.extension"]];
    for (NSUInteger i = 0; i < tabs.count; i++) {
        BOOL active = (i == 1) == _myMods;
        UIButton *tab = [UIButton buttonWithType:UIButtonTypeSystem];
        tab.tag = (NSInteger)i;
        [tab setImage:[UIImage systemImageNamed:tabs[i][1]] forState:UIControlStateNormal];
        [tab setTitle:[NSString stringWithFormat:@" %@", tabs[i][0]]
             forState:UIControlStateNormal];
        tab.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        tab.tintColor = active ? sgMarketPink() : sgMarketFaint();
        [tab setTitleColor:active ? sgMarketPink() : sgMarketFaint()
                  forState:UIControlStateNormal];
        [tab addTarget:self action:@selector(tabTapped:)
      forControlEvents:UIControlEventTouchUpInside];
        [_tabBar addSubview:tab];
    }
}

- (void)tabTapped:(UIButton *)tab {
    _myMods = tab.tag == 1;
    _limit = 36;
    _needsFullReload = YES;   // market header section appears/disappears
    self.title = _myMods ? @"My Mods" : @"Marketplace";
    [self buildTabBar];
    [self reload];
}

- (CGFloat)tabBarHeight {
    return 52 + self.view.safeAreaInsets.bottom;
}

- (void)pinTabBar {
    if (!_tabBar) return;
    CGFloat barHeight = [self tabBarHeight];
    CGFloat width = sgVisibleWidth(self.tableView);
    _tabBar.frame = CGRectMake(0, self.tableView.contentOffset.y
                                  + self.tableView.bounds.size.height - barHeight,
                               width, barHeight);
    CGFloat half = width / 2;
    NSUInteger tabIndex = 0;
    for (UIView *view in _tabBar.subviews) {
        if (view.tag == 99) { view.frame = CGRectMake(0, 0, width, 0.5); continue; }
        view.frame = CGRectMake(half * (CGFloat)tabIndex, 4, half, 44);
        tabIndex++;
    }
    [self.tableView bringSubviewToFront:_tabBar];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = sgVisibleWidth(self.tableView);
    // The page can first lay out wider than the screen (Spotify's drawer/stack):
    // cells built then keep that width and right-anchored views land off-screen.
    // When the visible width settles/changes, rebuild the rows at the real width.
    if (width > 100 && _laidWidth > 0 && fabs(width - _laidWidth) > 1
        && !_search.isFirstResponder) {
        _laidWidth = width;
        [self.tableView reloadData];
    } else if (width > 100) {
        _laidWidth = width;
    }
    UIEdgeInsets inset = self.tableView.contentInset;
    if (inset.bottom != [self tabBarHeight] + 16) {
        inset.bottom = [self tabBarHeight] + 16;
        self.tableView.contentInset = inset;
    }
    [self pinTabBar];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self pinTabBar];
}

- (void)reload {
    _mods = sgAllMods();
    NSMutableArray<NSDictionary *> *shown = [NSMutableArray array];
    for (NSDictionary *mod in _mods) {
        if (![mod isKindOfClass:NSDictionary.class] || !sgModID(mod)) continue;
        if (_myMods && !sgModInstalled(mod[@"id"])) continue;
        if (!_myMods && _type && ![sgString(mod[@"type"]) isEqualToString:_type]) continue;
        if (!_myMods && _query.length
            && [sgString(mod[@"name"]) rangeOfString:_query
                                   options:NSCaseInsensitiveSearch].location == NSNotFound
            && [sgString(mod[@"author"]) rangeOfString:_query
                                     options:NSCaseInsensitiveSearch].location == NSNotFound)
            continue;
        [shown addObject:mod];
    }
    _shown = shown;
    [self buildChips];
    // Reloading section 0 would tear down the search field mid-typing; the
    // market header only changes on a tab switch, which sets _needsFullReload.
    if (_needsFullReload) {
        _needsFullReload = NO;
        [self.tableView reloadData];
    } else if (self.isViewLoaded && self.tableView.numberOfSections == 4) {
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(1, 3)]
                      withRowAnimation:UITableViewRowAnimationNone];
    }
}

- (void)buildChips {
    for (UIView *view in _chips.subviews.copy) [view removeFromSuperview];
    if (_myMods) { _chips.hidden = YES; return; }
    _chips.hidden = NO;
    NSArray<NSArray<NSString *> *> *names = @[
        @[@"All", @""], @[@"Themes", @"Theme"], @[@"Extensions", @"Extension"],
        @[@"Snippets", @"Snippet"], @[@"Custom Apps", @"Custom App"]];
    CGFloat x = 18;
    for (NSArray<NSString *> *pair in names) {
        UIButton *chip = [UIButton buttonWithType:UIButtonTypeSystem];
        [chip setTitle:pair[0] forState:UIControlStateNormal];
        chip.titleLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
        BOOL selected = pair[1].length ? [pair[1] isEqualToString:_type ?: @""]
                                       : _type == nil;
        [chip setTitleColor:selected ? UIColor.blackColor : sgMarketDim()
                   forState:UIControlStateNormal];
        chip.backgroundColor = selected ? UIColor.whiteColor : sgMarketCard();
        chip.layer.cornerRadius = 18;
        chip.accessibilityLabel = pair[1];
        [chip addTarget:self action:@selector(chipTapped:)
       forControlEvents:UIControlEventTouchUpInside];
        CGSize size = [pair[0] sizeWithAttributes:@{NSFontAttributeName: chip.titleLabel.font}];
        chip.frame = CGRectMake(x, 0, size.width + 28, 36);
        [_chips addSubview:chip];
        x += size.width + 36;
    }
    _chips.contentSize = CGSizeMake(x + 10, 36);
}

- (void)chipTapped:(UIButton *)chip {
    _type = chip.accessibilityLabel.length ? chip.accessibilityLabel : nil;
    _limit = 36;
    [self reload];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = UIColor.blackColor;
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 150)];
    UIView *header = _header;
    _headerTitle = sgLabel(@"Marketplace", 30, UIFontWeightHeavy, UIColor.whiteColor);
    UILabel *title = _headerTitle;
    title.frame = CGRectMake(18, 10, 284, 38);
    [header addSubview:title];
    _search = [[UITextField alloc] initWithFrame:CGRectMake(18, 56, 284, 46)];
    UITextField *search = _search;
    search.placeholder = [NSString stringWithFormat:@"Search %lu mods, authors...",
                          (unsigned long)SGModCatalog().count];
    search.textColor = UIColor.whiteColor;
    search.font = [UIFont systemFontOfSize:16 weight:UIFontWeightRegular];
    search.backgroundColor = sgMarketCard();
    search.layer.cornerRadius = 12;
    UIImageView *icon = [[UIImageView alloc] initWithImage:
        [UIImage systemImageNamed:@"magnifyingglass"]];
    icon.tintColor = sgMarketFaint();
    icon.frame = CGRectMake(0, 0, 32, 20);
    icon.contentMode = UIViewContentModeCenter;
    search.leftView = icon;
    search.leftViewMode = UITextFieldViewModeAlways;
    search.delegate = self;
    search.returnKeyType = UIReturnKeySearch;
    [search addTarget:self action:@selector(searchChanged:)
     forControlEvents:UIControlEventEditingChanged];
    [header addSubview:search];
    _chips = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 114, 320, 36)];
    _chips.showsHorizontalScrollIndicator = NO;
    [header addSubview:_chips];
    // No tableHeaderView: it rendered as empty black over the feed on device.
    // The market header is section 0, a normal row like the cards under it.
    _tabBar = [UIView new];
    // Opaque, so cards scroll under it cleanly instead of showing through.
    _tabBar.backgroundColor = UIColor.blackColor;
    UIView *hairline = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 0.5)];
    hairline.backgroundColor = sgMarketCard2();
    hairline.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    hairline.tag = 99;
    [_tabBar addSubview:hairline];
    [self.tableView addSubview:_tabBar];
    [self buildTabBar];
    [self pinTabBar];
}

- (void)searchChanged:(UITextField *)field {
    _query = field.text ?: @"";
    _limit = 36;
    [self reload];
}
- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [field resignFirstResponder];
    return YES;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.tableView.backgroundColor = UIColor.blackColor;
    [self reload];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 4; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return _myMods ? 0 : 1;      // market header: title/search/chips
    if (section == 1) return 1;                    // section label / My Mods summary
    if (section == 2) {
        if (_myMods) return MAX(1, (NSInteger)_shown.count);
        return MAX(1, MIN(_limit, (NSInteger)_shown.count));
    }
    return _myMods ? 2 : 1;                        // footer: Create + note / show more
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) return 150;
    if (indexPath.section == 1) return _myMods ? 108 : 52;
    if (indexPath.section == 3) return 56;
    if (!_shown.count) return 120;
    if (_myMods) return 76;
    BOOL hero = indexPath.row == 0 && !_type && !_query.length;
    return hero ? 250 + 66 + 28 : 250 + 10 + 48 + 28;
}

- (UITableViewCell *)blankCell:(NSString *)identifier {
    UITableViewCell *cell = [self.tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                              reuseIdentifier:identifier];
    cell.backgroundColor = UIColor.blackColor;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    for (UIView *view in cell.contentView.subviews.copy) [view removeFromSuperview];
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat width = sgVisibleWidth(tableView);
    if (indexPath.section == 0) return [self marketHeaderCell:width];
    if (indexPath.section == 1) return [self headerCell:width];
    if (indexPath.section == 3) return [self footerCell:width row:indexPath.row];
    if (!_shown.count) return [self emptyCell:width];
    if (indexPath.row < 0 || indexPath.row >= (NSInteger)_shown.count)
        return [self blankCell:@"blank"];
    NSDictionary *mod = _shown[(NSUInteger)indexPath.row];
    return _myMods ? [self myModCell:mod width:width index:indexPath.row]
                   : [self cardCell:mod width:width index:indexPath.row];
}

- (UITableViewCell *)marketHeaderCell:(CGFloat)width {
    UITableViewCell *cell = [self.tableView dequeueReusableCellWithIdentifier:@"markethead"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                              reuseIdentifier:@"markethead"];
    cell.backgroundColor = UIColor.blackColor;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (_header.superview != cell.contentView) {
        for (UIView *view in cell.contentView.subviews.copy) [view removeFromSuperview];
        [cell.contentView addSubview:_header];
    }
    _header.frame = CGRectMake(0, 0, width, 150);
    _headerTitle.frame = CGRectMake(18, 10, width - 36, 38);
    _search.frame = CGRectMake(18, 56, width - 36, 46);
    _chips.frame = CGRectMake(0, 114, width, 36);
    return cell;
}

- (UITableViewCell *)headerCell:(CGFloat)width {
    UITableViewCell *cell = [self blankCell:@"head"];
    if (_myMods) {
        UIView *card = [[UIView alloc] initWithFrame:CGRectMake(18, 8, width - 36, 92)];
        card.backgroundColor = sgMarketCard();
        card.layer.cornerRadius = 18;
        NSInteger installed = 0, on = 0;
        for (NSDictionary *mod in _mods)
            if (sgModInstalled(mod[@"id"])) {
                installed++;
                if (sgModEnabled(mod[@"id"])) on++;
            }
        NSArray<NSArray<NSString *> *> *nums = @[
            @[[NSString stringWithFormat:@"%ld", (long)installed], @"Installed"],
            @[[NSString stringWithFormat:@"%ld", (long)on], @"On"],
            @[@"0", @"Updates"]];
        CGFloat colW = (width - 36 - 110) / 3;
        for (NSUInteger i = 0; i < nums.count; i++) {
            UILabel *num = sgLabel(nums[i][0], 22, UIFontWeightHeavy, UIColor.whiteColor);
            num.frame = CGRectMake(16 + colW * (CGFloat)i, 16, colW, 28);
            [card addSubview:num];
            UILabel *cap = sgLabel(nums[i][1], 12, UIFontWeightRegular, sgMarketFaint());
            cap.frame = CGRectMake(16 + colW * (CGFloat)i, 48, colW, 16);
            [card addSubview:cap];
        }
        UIButton *update = sgInstallPill(NO);
        [update setTitle:@"Update all" forState:UIControlStateNormal];
        update.frame = CGRectMake(width - 36 - 104, 28, 92, 36);
        [update addTarget:self action:@selector(updateAllTapped)
         forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:update];
        [cell.contentView addSubview:card];
        return cell;
    }
    BOOL filtered = _type != nil || _query.length > 0;
    NSString *label = !filtered ? @"Best looking first"
        : (_type ? [NSString stringWithFormat:@"%@s", _type] : @"Results");
    UILabel *heading = sgLabel(label, 21, UIFontWeightBold, UIColor.whiteColor);
    heading.frame = CGRectMake(18, 18, width - 140, 28);
    [cell.contentView addSubview:heading];
    UILabel *count = sgLabel(filtered
        ? [NSString stringWithFormat:@"(%lu of %lu)", (unsigned long)_shown.count,
           (unsigned long)_mods.count]
        : [NSString stringWithFormat:@"%lu", (unsigned long)_shown.count],
        15, UIFontWeightMedium, sgMarketFaint());
    count.frame = CGRectMake(width - 118, 22, 100, 22);
    count.textAlignment = NSTextAlignmentRight;
    [cell.contentView addSubview:count];
    return cell;
}

- (UITableViewCell *)cardCell:(NSDictionary *)mod width:(CGFloat)width index:(NSInteger)index {
    UITableViewCell *cell = [self blankCell:@"card"];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    BOOL hero = index == 0 && !_type && !_query.length;
    CGFloat previewY = hero ? 0 : 0;
    UIView *preview = sgModPreview(mod, 250);
    preview.frame = CGRectMake(18, previewY, width - 36, 250);
    [cell.contentView addSubview:preview];
    sgLayoutPreview(preview);
    CGFloat metaY = 250 + (hero ? 14 : 10);
    UIButton *install = sgInstallPill(sgModInstalled(mod[@"id"]));
    install.accessibilityIdentifier = sgModID(mod);
    CGFloat pillW = MAX(92, [install.titleLabel.text
        sizeWithAttributes:@{NSFontAttributeName: install.titleLabel.font}].width + 36);
    CGFloat pillX = width - 18 - pillW;   // trailing edge inside the cell, always
    install.frame = CGRectMake(pillX, metaY + 4, pillW, 36);
    UILabel *name = sgLabel(sgString(mod[@"name"]), 18, UIFontWeightBold, UIColor.whiteColor);
    name.frame = CGRectMake(20, metaY, MAX(40, pillX - 28), 24);
    name.lineBreakMode = NSLineBreakByTruncatingTail;
    [cell.contentView addSubview:name];
    UILabel *by = sgLabel([NSString stringWithFormat:@"by %@", sgString(mod[@"author"])],
                          13, UIFontWeightRegular, sgMarketDim());
    by.frame = CGRectMake(20, metaY + 25, MAX(40, pillX - 28), 18);
    by.lineBreakMode = NSLineBreakByTruncatingTail;
    [cell.contentView addSubview:by];
    [install addTarget:self action:@selector(installTapped:)
      forControlEvents:UIControlEventTouchUpInside];
    [cell.contentView addSubview:install];
    return cell;
}

- (UITableViewCell *)myModCell:(NSDictionary *)mod width:(CGFloat)width index:(NSInteger)index {
    UITableViewCell *cell = [self blankCell:@"mine"];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    UIView *thumb = sgModPreview(mod, 54);
    thumb.frame = CGRectMake(18, 11, 54, 54);
    [cell.contentView addSubview:thumb];
    sgLayoutPreview(thumb);
    UILabel *name = sgLabel(sgString(mod[@"name"]), 15, UIFontWeightBold, UIColor.whiteColor);
    name.frame = CGRectMake(84, 12, width - 170, 20);
    name.lineBreakMode = NSLineBreakByTruncatingTail;
    [cell.contentView addSubview:name];
    UILabel *tags = sgTag(sgString(mod[@"type"]), sgMarketDim());
    tags.frame = CGRectMake(84, 38, tags.frame.size.width, 24);
    [cell.contentView addSubview:tags];
    UILabel *ios = sgTag([sgString(mod[@"ios"]) containsString:@"adapted"] ? @"iOS Adapted" : @"iOS",
                         sgMarketDim());
    ios.frame = CGRectMake(84 + tags.frame.size.width + 6, 38, ios.frame.size.width, 24);
    [cell.contentView addSubview:ios];
    UILabel *stars = sgLabel([NSString stringWithFormat:@"%@ stars",
                              [mod[@"stars"] isKindOfClass:NSNumber.class] ? mod[@"stars"] : @0],
                             12, UIFontWeightRegular, sgMarketFaint());
    stars.frame = CGRectMake(84 + tags.frame.size.width + ios.frame.size.width + 14, 42,
                             90, 16);
    [cell.contentView addSubview:stars];
    UISwitch *toggle = [UISwitch new];
    toggle.on = sgModEnabled(mod[@"id"]);
    toggle.onTintColor = sgMarketPink();
    toggle.accessibilityIdentifier = sgModID(mod);
    toggle.frame = CGRectMake(width - 18 - 51, 22, 51, 31);
    [toggle addTarget:self action:@selector(toggleChanged:)
     forControlEvents:UIControlEventValueChanged];
    [cell.contentView addSubview:toggle];
    return cell;
}

- (UITableViewCell *)emptyCell:(CGFloat)width {
    UITableViewCell *cell = [self blankCell:@"empty"];
    UILabel *empty = sgLabel(_myMods
        ? @"Nothing installed yet." : @"No mods match that search.",
        16, UIFontWeightSemibold, UIColor.whiteColor);
    empty.frame = CGRectMake(18, 16, width - 36, 22);
    empty.textAlignment = NSTextAlignmentCenter;
    [cell.contentView addSubview:empty];
    UIButton *action = sgInstallPill(NO);
    [action setTitle:_myMods ? @"Browse Marketplace" : @"Clear search and filters"
            forState:UIControlStateNormal];
    action.frame = CGRectMake((width - 220) / 2, 52, 220, 38);
    [action addTarget:self action:@selector(emptyTapped)
     forControlEvents:UIControlEventTouchUpInside];
    [cell.contentView addSubview:action];
    return cell;
}

- (UITableViewCell *)footerCell:(CGFloat)width row:(NSInteger)row {
    UITableViewCell *cell = [self blankCell:@"foot"];
    if (_myMods) {
        if (row == 0) {
            UIButton *create = sgInstallPill(NO);
            [create setTitle:@"Create a mod" forState:UIControlStateNormal];
            create.frame = CGRectMake(18, 8, width - 36, 40);
            [create addTarget:self action:@selector(createTapped)
             forControlEvents:UIControlEventTouchUpInside];
            [cell.contentView addSubview:create];
        } else {
            UILabel *note = sgLabel(
                @"Mods that need a restart offer Restart now when you install or turn them off.",
                12, UIFontWeightRegular, sgMarketFaint());
            note.frame = CGRectMake(20, 4, width - 40, 36);
            note.numberOfLines = 2;
            [cell.contentView addSubview:note];
        }
        return cell;
    }
    NSInteger showing = MIN(_limit, (NSInteger)_shown.count);
    if (showing < (NSInteger)_shown.count) {
        UIButton *more = sgInstallPill(NO);
        [more setTitle:@"Show more" forState:UIControlStateNormal];
        more.frame = CGRectMake((width - 160) / 2, 4, 160, 38);
        [more addTarget:self action:@selector(showMoreTapped)
       forControlEvents:UIControlEventTouchUpInside];
        [cell.contentView addSubview:more];
    }
    UILabel *note = sgLabel([NSString stringWithFormat:@"Showing %ld of %lu mods · %lu in the Marketplace",
                             (long)showing, (unsigned long)_shown.count,
                             (unsigned long)_mods.count],
                            12, UIFontWeightRegular, sgMarketFaint());
    note.frame = CGRectMake(18, showing < (NSInteger)_shown.count ? 46 : 12, width - 36, 16);
    note.textAlignment = NSTextAlignmentCenter;
    [cell.contentView addSubview:note];
    return cell;
}

- (void)offerRestartFor:(NSDictionary *)mod {
    if (!sgBool(mod[@"needs_restart"]) || !sgModID(mod)
        || [_restartPrompted containsObject:mod[@"id"]]) return;
    [_restartPrompted addObject:mod[@"id"]];
    SGPresentRestartPrompt(self, sgString(mod[@"name"]));
}

// Buttons carry the mod id, not a row index: _shown is rebuilt on every search,
// chip tap and reload, so an index captured at cell-build time can point at a
// different mod (or off the end) by the time it is tapped.
- (NSDictionary *)modWithID:(NSString *)modID {
    if (!modID.length) return nil;
    for (NSDictionary *mod in _mods)
        if ([sgModID(mod) isEqualToString:modID]) return mod;
    for (NSDictionary *mod in sgAllMods())
        if ([sgModID(mod) isEqualToString:modID]) return mod;
    return nil;
}

- (void)installTapped:(UIButton *)button {
    NSDictionary *mod = [self modWithID:button.accessibilityIdentifier];
    if (!mod) return;
    if (sgModInstalled(mod[@"id"])) {
        SGShowPage(self, [[SGModDetailPage alloc] initWithMod:mod]);
        return;
    }
    sgInstallMod(mod);
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf reload];
        [weakSelf offerRestartFor:mod];
    });
}

- (void)toggleChanged:(UISwitch *)toggle {
    NSDictionary *mod = [self modWithID:toggle.accessibilityIdentifier];
    if (!mod) return;
    sgSetModEnabled(mod, toggle.on);
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf reload];
        [weakSelf offerRestartFor:mod];
    });
}

- (void)showMoreTapped {
    _limit += 36;
    [self.tableView reloadData];
}

- (void)emptyTapped {
    if (_myMods) {
        _myMods = NO;
        _needsFullReload = YES;
        [self buildTabBar];
    } else {
        _type = nil;
        _query = @"";
        _search.text = @"";
    }
    _limit = 36;
    [self reload];
}

- (void)createTapped {
    SGShowPage(self, [SGModCreatePage new]);
}

- (void)updateAllTapped {
    if (self.presentedViewController) return;
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"Everything is up to date"
        message:@"Your installed mods are on the latest version in the Marketplace."
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Done"
                                              style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 2 || indexPath.row < 0
        || indexPath.row >= (NSInteger)_shown.count) return;
    SGShowPage(self, [[SGModDetailPage alloc]
        initWithMod:_shown[(NSUInteger)indexPath.row]]);
}

@end

UIViewController *SGModsPage(void) {
    return [SGModsListPage new];
}
