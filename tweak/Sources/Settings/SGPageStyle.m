// Mod Settings UI: hero home, section cards, seal badges and toggles (beta 15).
#import "SGPageStyle.h"
#import "Core/SGCore.h"
#import <objc/runtime.h>

static UIFont *sg_spotifyFont;
static UIColor *lookAccent(void);

// The dark appearance's secondary label, fixed rather than dynamic so a view that is not set dark reads it too.
UIColor *SGGrey(void) { return [UIColor colorWithRed:0x8E / 255.0 green:0x8E / 255.0 blue:0x93 / 255.0 alpha:1]; }

// Spotify's typeface at the sizes of its own lists, asked for by name so the app font of Shared/Fonts follows,
// and the system font before Spotify has registered it. Grown with Dynamic Type through the accessibility
// sizes, with no cap: the rows laid out by hand measure their text from these fonts.
static UIFont *scaled(UIFontTextStyle style, CGFloat size) {
    UIFont *font = [UIFont fontWithName:@"SpotifyMixUI-Regular" size:size] ?: [UIFont systemFontOfSize:size];
    return [[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:font];
}

CGFloat SGRowSizeScale(void) {
    NSInteger percent = [NSUserDefaults.standardUserDefaults integerForKey:SGKeyRowSize];
    if (!percent) percent = 110;
    return MIN(1.4, MAX(0.8, percent / 100.0));
}
BOOL SGModMenuRowsOn(void) {
    return [NSUserDefaults.standardUserDefaults objectForKey:SGKeyModMenuRows] == nil
        || [NSUserDefaults.standardUserDefaults boolForKey:SGKeyModMenuRows];
}
// The mod menus' accent: the chosen accent color where one is picked, else the mockup pink.
// Every switch, tick, slider fill, tap highlight and nav tint in the menus reads this, so the
// accent picked in Appearance is the accent everywhere; unset keeps the shipped pink look.
UIColor *SGPink(void) {
    return lookAccent() ?: [UIColor colorWithRed:0xFF / 255.0 green:0x5C / 255.0 blue:0x8A / 255.0 alpha:1];
}
CGFloat SGFontSizeScale(void) {
    NSInteger percent = [NSUserDefaults.standardUserDefaults integerForKey:SGKeyFontSize];
    if (!percent) percent = 100;
    return MIN(1.3, MAX(0.8, percent / 100.0));
}
CGFloat SGTextScale(void) { return MIN(1.55, MAX(0.75, SGRowSizeScale() * SGFontSizeScale())); }
BOOL SGMenuBackgroundOn(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSInteger kind = [defaults integerForKey:@"spotifyglass.redesign.background.kind"];
    NSInteger scope = [defaults integerForKey:@"spotifyglass.redesign.background.scope"];
    return kind != 0 && (scope == 0 || scope == 2);
}
UIColor *SGCard2Background(void) { return [UIColor colorWithRed:0x2C / 255.0 green:0x2C / 255.0 blue:0x2E / 255.0 alpha:1]; }
UIColor *SGLineColor(void) { return [UIColor colorWithRed:0x2C / 255.0 green:0x2C / 255.0 blue:0x2E / 255.0 alpha:1]; }
UIFont *SGTitleFont(void) { return scaled(UIFontTextStyleBody, 16 * SGTextScale()); }
UIFont *SGSubtitleFont(void) { return scaled(UIFontTextStyleFootnote, 12.5 * SGTextScale()); }
UIFont *SGCappedFont(UIFont *font, CGFloat largest) {
    return font.pointSize > largest ? [font fontWithSize:largest] : font;
}

BOOL SGAccessibilityTextSize(void) {
    return UIContentSizeCategoryIsAccessibilityCategory(UIApplication.sharedApplication.preferredContentSizeCategory);
}

static CGFloat textHeight(NSString *text, UIFont *font, CGFloat width) {
    if (!text.length) return 0;
    return ceil([text boundingRectWithSize:CGSizeMake(MAX(1, width), CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin
                                attributes:@{NSFontAttributeName: font} context:nil].size.height);
}

CGFloat SGSliderTextHeight(NSString *title, NSString *subtitle, CGFloat width) {
    CGFloat line = ceil(SGTitleFont().lineHeight);
    CGFloat height = SGAccessibilityTextSize() ? textHeight(title, SGTitleFont(), width) + line : line;
    return height + textHeight(subtitle, SGSubtitleFont(), width);
}

CGFloat SGLayOutSliderText(UILabel *title, UILabel *value, UILabel *subtitle, CGFloat x, CGFloat y, CGFloat width) {
    CGFloat line = ceil(title.font.lineHeight);
    BOOL stacked = SGAccessibilityTextSize();
    title.numberOfLines = stacked ? 0 : 1;
    value.textAlignment = stacked ? NSTextAlignmentNatural : NSTextAlignmentRight;
    if (stacked) {
        CGFloat height = textHeight(title.text, title.font, width);
        title.frame = CGRectMake(x, y, width, height);
        y += height;
        value.frame = CGRectMake(x, y, width, line);
    } else {
        [value sizeToFit];
        CGFloat valueWidth = MIN(width, MAX(value.bounds.size.width, 44));
        value.frame = CGRectMake(x + width - valueWidth, y, valueWidth, line);
        title.frame = CGRectMake(x, y, MAX(1, CGRectGetMinX(value.frame) - x - 8), line);
    }
    y += line;
    if (subtitle && !subtitle.hidden && subtitle.text.length) {
        subtitle.numberOfLines = 0;
        CGFloat height = textHeight(subtitle.text, subtitle.font, width);
        subtitle.frame = CGRectMake(x, y, width, height);
        y += height;
    }
    return y;
}

UIFont *SGSpotifyListFont(void) { return sg_spotifyFont ?: [UIFont systemFontOfSize:13 weight:UIFontWeightBold]; }


// The icon a settings row carries when its page set none. Rows are built in a dozen feature
// folders and most never named a symbol, so the topic is read off the title here, in the one
// place every menu draws through, instead of hand-editing every row. First match wins, so the
// specific phrases sit above the general words they contain ("hide ads" over "hide", "cover art"
// over "artist", "playlist" over "play"). Every name shipped by iOS 16.1, the native floor.
NSString *SGSymbolForTitle(NSString *title) {
    NSString *name = title.lowercaseString ?: @"";
    static NSArray<NSArray<NSString *> *> *topics;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        topics = @[
            // Warnings and the rows that say something is wrong or missing.
            @[@"lock screen cannot", @"lock.slash"],
            @[@"is injected", @"exclamationmark.triangle.fill"],
            @[@"is off in ios", @"exclamationmark.triangle.fill"],
            @[@"missing from this install", @"exclamationmark.triangle.fill"],
            @[@"without the app changes", @"exclamationmark.triangle.fill"],
            @[@"not applied", @"exclamationmark.triangle.fill"],
            @[@"left files behind", @"folder"],
            @[@"signed until", @"clock.badge.exclamationmark"],
            // Ads, upsells, privacy.
            @[@"hide ads", @"speaker.slash"],
            @[@"block the ad", @"speaker.slash"],
            @[@"ad and upsell", @"flag"],
            @[@"upsell", @"bell.slash"],
            @[@"promo", @"bell.slash"],
            @[@"tip", @"bell.slash"],
            @[@"nudge", @"bell.slash"],
            @[@"telemetry", @"hand.raised.fill"],
            @[@"tracking", @"hand.raised.fill"],
            @[@"privacy", @"hand.raised.fill"],
            @[@"clean shared links", @"link"],
            // Appearance.
            @[@"amoled", @"moon.fill"],
            @[@"accent", @"eyedropper"],
            @[@"gradient", @"paintpalette.fill"],
            @[@"appearance", @"paintpalette.fill"],
            @[@"theme", @"paintpalette.fill"],
            @[@"color behind", @"paintpalette.fill"],
            @[@"follow the cover", @"photo.on.rectangle"],
            @[@"cover art", @"photo.on.rectangle"],
            @[@"cover artwork", @"photo.on.rectangle"],
            @[@"animated covers", @"photo.on.rectangle"],
            @[@"artwork", @"photo.on.rectangle"],
            @[@"canvas", @"photo.on.rectangle"],
            @[@"app icon", @"square.grid.2x2.fill"],
            @[@"font", @"textformat"],
            @[@"text size", @"textformat.size"],
            @[@"text sizes", @"textformat.size"],
            @[@"glass header", @"rectangle.tophalf.inset.filled"],
            @[@"glass lyrics", @"quote.bubble.fill"],
            @[@"redesigned", @"sparkles"],
            @[@"home look", @"house.fill"],
            @[@"style", @"paintbrush.fill"],
            @[@"look", @"paintpalette.fill"],
            // Lyrics and Sing.
            @[@"karaoke", @"music.mic"],
            @[@"spatial voice", @"person.wave.2.fill"],
            @[@"voice model", @"waveform"],
            @[@"voice recording", @"mic.fill"],
            @[@"microphone", @"mic.fill"],
            @[@"romanized", @"character.phonetic"],
            @[@"translation", @"character.bubble"],
            @[@"translate", @"character.bubble"],
            @[@"line meanings", @"text.bubble"],
            @[@"lyrics", @"quote.bubble.fill"],
            @[@"sing", @"music.mic"],
            // Player and playback.
            @[@"blocked artist", @"person.crop.circle.badge.xmark"],
            @[@"skip blocked", @"person.crop.circle.badge.xmark"],
            @[@"block from", @"person.crop.circle.badge.xmark"],
            @[@"lossless", @"opticaldisc"],
            @[@"automix", @"arrow.triangle.merge"],
            @[@"crossfade", @"arrow.triangle.merge"],
            @[@"shuffle", @"shuffle"],
            @[@"repeat", @"repeat"],
            @[@"queue", @"text.line.first.and.arrowtriangle.forward"],
            @[@"switch to video", @"play.rectangle.fill"],
            @[@"video", @"play.rectangle.fill"],
            @[@"now playing bar", @"rectangle.bottomthird.inset.filled"],
            @[@"mini player", @"rectangle.bottomthird.inset.filled"],
            @[@"progress bar", @"slider.horizontal.3"],
            @[@"progress slider", @"slider.horizontal.3"],
            @[@"connect", @"antenna.radiowaves.left.and.right"],
            @[@"device button", @"antenna.radiowaves.left.and.right"],
            @[@"dj", @"sparkles"],
            @[@"player", @"play.fill"],
            @[@"controls", @"slider.horizontal.3"],
            @[@"volume", @"speaker.wave.3.fill"],
            // Gestures, haptics, the lock screen.
            @[@"airpods", @"airpods"],
            @[@"head gesture", @"airpods"],
            @[@"nod and shake", @"airpods"],
            @[@"gesture", @"hand.tap.fill"],
            @[@"double tap", @"hand.tap.fill"],
            @[@"chime", @"bell.fill"],
            @[@"haptic", @"waveform"],
            @[@"vibration", @"waveform"],
            @[@"live activity", @"iphone"],
            @[@"lock screen", @"lock.iphone"],
            // Screens and content.
            @[@"home", @"house.fill"],
            @[@"library", @"books.vertical.fill"],
            @[@"playlist", @"music.note.list"],
            @[@"album", @"square.stack.fill"],
            @[@"artist", @"music.mic"],
            @[@"concert", @"ticket.fill"],
            @[@"live event", @"ticket.fill"],
            @[@"merch", @"bag.fill"],
            @[@"comment", @"bubble.left.and.bubble.right.fill"],
            @[@"chat", @"bubble.left.and.bubble.right.fill"],
            @[@"shortcuts", @"square.grid.2x2.fill"],
            @[@"top picks", @"star.fill"],
            @[@"popular", @"flame.fill"],
            @[@"recommendations", @"sparkles"],
            @[@"suggestions", @"sparkles"],
            @[@"you might also like", @"sparkles"],
            @[@"fans also like", @"person.2.fill"],
            @[@"follow", @"person.badge.plus"],
            @[@"verified", @"checkmark.seal.fill"],
            @[@"monthly listeners", @"person.2.fill"],
            @[@"credits", @"doc.text.fill"],
            @[@"description", @"doc.text.fill"],
            @[@"about the artist", @"person.crop.circle.fill"],
            @[@"explore", @"safari.fill"],
            @[@"search", @"magnifyingglass"],
            @[@"tab bar", @"rectangle.bottomthird.inset.filled"],
            @[@"navbar", @"rectangle.bottomthird.inset.filled"],
            @[@"tab", @"rectangle.bottomthird.inset.filled"],
            @[@"cards from", @"rectangle.stack.fill"],
            @[@"card", @"rectangle.stack.fill"],
            @[@"pills", @"capsule.fill"],
            @[@"filter", @"line.3.horizontal.decrease"],
            @[@"sort", @"arrow.up.arrow.down"],
            @[@"recents", @"clock.arrow.circlepath"],
            @[@"history", @"clock.arrow.circlepath"],
            @[@"listening", @"chart.bar.fill"],
            @[@"stats", @"chart.bar.fill"],
            @[@"plays", @"play.fill"],
            @[@"total", @"chart.bar.fill"],
            @[@"like", @"heart.fill"],
            @[@"save button", @"bookmark.fill"],
            @[@"add to", @"plus.circle.fill"],
            @[@"share", @"square.and.arrow.up"],
            @[@"more options", @"ellipsis.circle.fill"],
            @[@"options sheet", @"ellipsis.circle.fill"],
            @[@"menu", @"ellipsis.circle.fill"],
            // Audio effects and sound.
            @[@"equalizer", @"slider.vertical.3"],
            @[@"graphic eq", @"slider.vertical.3"],
            @[@"autoeq", @"headphones"],
            @[@"headphones", @"headphones"],
            @[@"bass", @"speaker.wave.3.fill"],
            @[@"reverb", @"waveform"],
            @[@"convolver", @"waveform"],
            @[@"crossfeed", @"headphones"],
            @[@"stereo", @"speaker.wave.3.fill"],
            @[@"analog modeling", @"waveform"],
            @[@"compander", @"waveform"],
            @[@"limiter", @"waveform"],
            @[@"gain", @"waveform"],
            @[@"drive", @"waveform"],
            @[@"width", @"arrow.left.and.right"],
            @[@"impulse response", @"doc.fill"],
            @[@"ddc", @"doc.fill"],
            @[@"script", @"doc.text.fill"],
            @[@"liveprog", @"doc.text.fill"],
            @[@"preset", @"slider.horizontal.3"],
            @[@"effects", @"slider.vertical.3"],
            @[@"room", @"house.fill"],
            @[@"response", @"waveform.path.ecg"],
            @[@"optimization", @"gauge.with.dots.needle.67percent"],
            @[@"output", @"speaker.wave.3.fill"],
            // Files, keys, downloads.
            @[@"api key", @"key.fill"],
            @[@"key", @"key.fill"],
            @[@"local files", @"folder.fill"],
            @[@"imported lrc", @"doc.text.fill"],
            @[@"lrc", @"doc.text.fill"],
            @[@"download", @"arrow.down.circle.fill"],
            @[@"import", @"square.and.arrow.down"],
            @[@"export", @"square.and.arrow.up"],
            @[@"save current", @"square.and.arrow.down"],
            @[@"file", @"doc.fill"],
            @[@"sources", @"list.bullet"],
            @[@"source", @"list.bullet"],
            // The mod itself.
            @[@"what's new", @"sparkles"],
            @[@"updates", @"arrow.clockwise"],
            @[@"include betas", @"arrow.clockwise"],
            @[@"prepare after updates", @"arrow.clockwise"],
            @[@"licenses", @"doc.text.fill"],
            @[@"github", @"chevron.left.forwardslash.chevron.right"],
            @[@"link", @"link"],
            @[@"icon", @"square.grid.2x2.fill"],
            @[@"labs", @"testtube.2"],
            @[@"flag", @"flag.fill"],
            @[@"version", @"info.circle.fill"],
            @[@"status", @"info.circle.fill"],
            @[@"about", @"info.circle.fill"],
            @[@"diagnostics", @"stethoscope"],
            @[@"counters", @"chart.bar.fill"],
            @[@"signed", @"clock.fill"],
            @[@"spotify", @"music.note"],
            @[@"vitrine", @"sparkles"],
            @[@"eeveespotify", @"exclamationmark.triangle.fill"],
            @[@"model", @"cpu"],
            @[@"runs on", @"cpu"],
            @[@"back in front", @"person.wave.2.fill"],
            @[@"vocals", @"mic.fill"],
            @[@"creator", @"person.2.fill"],
            @[@"collaborators", @"person.2.fill"],
            @[@"featuring", @"person.2.fill"],
            @[@"denser rows", @"list.bullet"],
            @[@"discovered on", @"safari.fill"],
            @[@"eq,", @"slider.vertical.3"],
            @[@"everything else", @"ellipsis.circle.fill"],
            @[@"in the background", @"moon.zzz.fill"],
            @[@"martini", @"sparkles"],
            @[@"pull to refresh", @"arrow.clockwise"],
            @[@"reduce interventions", @"bell.slash"],
            @[@"reactions", @"heart.fill"],
            @[@"simulate word timing", @"clock.fill"],
            @[@"songdna", @"waveform"],
            @[@"switch with the star", @"star.fill"],
            @[@"thinking states", @"sparkles"],
            @[@"track info", @"music.note"],
            @[@"unfinished", @"testtube.2"],
            @[@"wdl", @"doc.text.fill"],
            @[@"libbs2b", @"doc.text.fill"],
            @[@"more", @"ellipsis.circle.fill"],
            // Timing, strength and the other sliders.
            @[@"delay", @"clock.fill"],
            @[@"length", @"clock.fill"],
            @[@"blend", @"clock.fill"],
            @[@"fade", @"clock.fill"],
            @[@"release", @"clock.fill"],
            @[@"countdown", @"timer"],
            @[@"one minute", @"timer"],
            @[@"distance", @"ruler.fill"],
            @[@"strength", @"gauge.with.dots.needle.67percent"],
            @[@"sensitivity", @"gauge.with.dots.needle.67percent"],
            @[@"amount", @"gauge.with.dots.needle.67percent"],
            @[@"threshold", @"gauge.with.dots.needle.67percent"],
            @[@"heat", @"thermometer.high"],
            @[@"memory warnings", @"memorychip.fill"],
            @[@"snake", @"gamecontroller.fill"],
            @[@"try it", @"play.fill"],
            @[@"teach", @"hand.tap.fill"],
            @[@"hold and drag", @"hand.tap.fill"],
            @[@"expand", @"arrow.up.left.and.arrow.down.right"],
            @[@"resize", @"arrow.up.left.and.arrow.down.right"],
            @[@"animation", @"wand.and.stars"],
            @[@"transition", @"wand.and.stars"],
            @[@"blur", @"drop.fill"],
            @[@"glowing", @"sparkles"],
            @[@"plain checkmark", @"checkmark.circle.fill"],
            @[@"checkmark", @"checkmark.circle.fill"],
            // Show and hide, the general words last.
            @[@"hide", @"eye.slash.fill"],
            @[@"show", @"eye.fill"],
            @[@"appears on", @"eye.fill"],
            @[@"reset", @"trash.fill"],
            @[@"erase", @"trash.fill"],
            @[@"forget", @"trash.fill"],
            @[@"remove", @"trash.fill"],
            @[@"start over", @"arrow.uturn.backward"],
            @[@"use spotify's order", @"arrow.uturn.backward"],
            @[@"add a", @"plus.circle.fill"],
            @[@"add", @"plus.circle.fill"],
            @[@"none", @"circle"],
            @[@"nothing", @"circle"],
            @[@"no one", @"person.crop.circle"],
            @[@"no files", @"folder"],
            @[@"no imported", @"doc"],
            @[@"no headphones", @"headphones"],
        ];
    });
    for (NSArray<NSString *> *topic in topics)
        if ([name containsString:topic[0]]) return topic[1];
    return @"slider.horizontal.3";
}

// A symbol this iOS does not have (a name from a newer system, a typo in a page) draws the
// fallback instead of leaving a blank tile or a hole where the icon should be.
static UIImage *symbolImage(NSString *name, CGFloat size, UIImageSymbolWeight weight) {
    UIImageSymbolConfiguration *config =
        [UIImageSymbolConfiguration configurationWithPointSize:size weight:weight];
    UIImage *image = name.length ? [UIImage systemImageNamed:name withConfiguration:config] : nil;
    return image ?: [UIImage systemImageNamed:@"slider.horizontal.3" withConfiguration:config];
}

UIImageView *SGSymbolView(NSString *name, CGFloat size, UIImageSymbolWeight weight, CGFloat box) {
    UIImage *image = symbolImage(name, size, weight);
    UIImageView *view = [[UIImageView alloc] initWithImage:image];
    view.tintColor = UIColor.whiteColor;
    view.contentMode = UIViewContentModeCenter;
    view.frame = CGRectMake(0, 0, box, box);
    return view;
}

// A gray note in a wrapper view, for the table header and footer.
UIView *SGNote(NSString *text) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = SGSubtitleFont();
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = SGGrey();
    label.numberOfLines = 0;
    UIView *wrapper = [UIView new];
    [wrapper addSubview:label];
    return wrapper;
}

// Header and footer views keep the height they are given, so size them to their text. Only the
// size is compared: the table moves the footer's origin itself, and reassigning on that would
// loop forever.
void SGFitNote(UITableView *table, UIView *wrapper, CGFloat top, CGFloat bottom) {
    UILabel *label = wrapper.subviews.firstObject;
    label.font = SGSubtitleFont();
    CGFloat inset = table.layoutMargins.left;
    CGFloat width = table.bounds.size.width - 2 * inset;
    CGFloat height = ceil([label sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
    label.frame = CGRectMake(inset, top, width, height);
    CGSize size = CGSizeMake(table.bounds.size.width, top + height + bottom);
    if (CGSizeEqualToSize(wrapper.bounds.size, size)) return;
    wrapper.frame = (CGRect){wrapper.frame.origin, size};
    if (wrapper == table.tableHeaderView) table.tableHeaderView = wrapper;
    else table.tableFooterView = wrapper;
}

static CGFloat barsHeight(UIView *view) {
    UIWindow *window = view.window;
    __block CGFloat top = window.bounds.size.height;
    SGForEachView(window, ^(UIView *v) {
        NSString *name = NSStringFromClass(v.class);
        BOOL bar = [name containsString:@"NowPlaying_BarPageImpl"] || [name isEqualToString:@"_TtC23NavigationUI_TabBarImpl10TabBarView"];
        if (!bar || v.hidden || v.alpha == 0 || v.bounds.size.height == 0) return;
        top = MIN(top, SGFrameIn(v, window).origin.y);
    });
    return window.bounds.size.height - top;
}

// The now playing bar and the tab bar float over the content, and the safe area does not cover
// them, so the pages inset themselves by however much of the window the bars take.
void SGInsetForBars(UITableView *table) {
    CGFloat bottom = MAX(0, barsHeight(table) - table.safeAreaInsets.bottom);
    if (table.contentInset.bottom == bottom) return;
    UIEdgeInsets inset = table.contentInset;
    inset.bottom = bottom;
    table.contentInset = inset;
    table.verticalScrollIndicatorInsets = inset;
}

// The pages follow the running look's accent color, read here by its key so the page framework depends on no
// layer: the native look's (Native/Appearance) or the redesign's (Redesigned/Kit/SGRAccent.h).
static NSString *const kAccentKey = @"spotifyglass.accent";
static NSString *const kRedesignAccentKey = @"spotifyglass.redesign.accent";

static UIColor *lookAccent(void) {
    NSInteger rgb = SGInt(SGRedesignedUI() ? kRedesignAccentKey : kAccentKey, -1);
    if (rgb < 0 || rgb > 0xFFFFFF) return nil;
    // Menus are the way back out of a bad theme, so they never take a near-black accent.
    if (MAX((rgb >> 16) & 0xFF, MAX((rgb >> 8) & 0xFF, rgb & 0xFF)) < 76) return nil;
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0 green:((rgb >> 8) & 0xFF) / 255.0 blue:(rgb & 0xFF) / 255.0 alpha:1];
}

UIColor *SGGreen(void) { return lookAccent() ?: [UIColor colorWithRed:0x1E / 255.0 green:0xD7 / 255.0 blue:0x60 / 255.0 alpha:1]; }
// Relative sRGB luminance, shared by filled controls and small marks on the dark cards.
static CGFloat luminance(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    [color getRed:&r green:&g blue:&b alpha:&a];
    CGFloat (^linear)(CGFloat) = ^CGFloat(CGFloat c) { return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4); };
    return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b);
}

UIColor *SGOnAccent(void) {
    CGFloat light = luminance(SGGreen());
    return (light + 0.05) / 0.05 >= 1.05 / (light + 0.05) ? UIColor.blackColor : UIColor.whiteColor;
}

UIColor *SGAccentMark(void) {
    CGFloat contrast = (luminance(SGGreen()) + 0.05) / (luminance(SGCardBackground()) + 0.05);
    return contrast >= (UIAccessibilityDarkerSystemColorsEnabled() ? 4.5 : 3) ? SGGreen() : UIColor.whiteColor;
}

// The dark appearance's system red, and its grouped background and the cards on it, whichever look runs.
UIColor *SGRed(void) { return [UIColor colorWithRed:0xFF / 255.0 green:0x45 / 255.0 blue:0x3A / 255.0 alpha:1]; }
UIColor *SGPageBackground(void) { return SGMenuBackgroundOn() ? UIColor.clearColor : UIColor.blackColor; }
UIColor *SGCardBackground(void) {
    return [UIColor colorWithRed:0x1c / 255.0 green:0x1c / 255.0 blue:0x1e / 255.0
                           alpha:SGMenuBackgroundOn() ? 0.92 : 1];
}

// Scalloped seal badge (Flytify seal design): nine lobes, accent fill, symbol in the on-accent
// color. A row with a color of its own (warning, link) keeps that color as a tinted seal.
const CGFloat SGTileRowInset = 14 + 34 + 12;
static CGFloat tileSide(void) { return 34 * SGRowSizeScale(); }

static UIBezierPath *sealPath(CGRect box) {
    CGFloat cx = CGRectGetMidX(box), cy = CGRectGetMidY(box);
    CGFloat r = MIN(box.size.width, box.size.height) / 2;
    CGFloat depth = r * 0.12;
    NSInteger lobes = 9;
    UIBezierPath *path = [UIBezierPath bezierPath];
    for (NSInteger i = 0; i < lobes; i++) {
        CGFloat a = (CGFloat)i / lobes * M_PI * 2 - M_PI_2;
        CGFloat a2 = (CGFloat)(i + 1) / lobes * M_PI * 2 - M_PI_2;
        CGFloat am = (a + a2) / 2;
        CGPoint start = CGPointMake(cx + cos(a) * (r - depth), cy + sin(a) * (r - depth));
        CGPoint ctrl = CGPointMake(cx + cos(am) * (r + depth * 1.15), cy + sin(am) * (r + depth * 1.15));
        CGPoint end = CGPointMake(cx + cos(a2) * (r - depth), cy + sin(a2) * (r - depth));
        if (i == 0) [path moveToPoint:start];
        [path addQuadCurveToPoint:end controlPoint:ctrl];
    }
    [path closePath];
    return path;
}

static UIColor *onColor(UIColor *color) {
    CGFloat light = luminance(color);
    return (light + 0.05) / 0.05 >= 1.05 / (light + 0.05) ? UIColor.blackColor : UIColor.whiteColor;
}

static UIImage *tileImage(UIImage *glyph, UIColor *glyphColor, UIColor *tileColor) {
    CGRect box = CGRectMake(0, 0, tileSide(), tileSide());
    UIColor *fill = tileColor ?: SGPink();
    UIColor *ink = glyphColor ?: onColor(fill);
    UIImage *tinted = [glyph imageWithTintColor:ink renderingMode:UIImageRenderingModeAlwaysOriginal];
    UIImage *tile = [[[UIGraphicsImageRenderer alloc] initWithSize:box.size] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [fill setFill];
        [sealPath(CGRectInset(box, 1, 1)) fill];
        CGSize size = tinted.size;
        CGFloat room = 16 * SGRowSizeScale();
        CGFloat fit = size.width && size.height ? MIN(1, MIN(room / size.width, room / size.height)) : 1;
        size = CGSizeMake(size.width * fit, size.height * fit);
        [tinted drawInRect:CGRectMake((box.size.width - size.width) / 2, (box.size.height - size.height) / 2, size.width, size.height)];
    }];
    return [tile imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

UIImage *SGTileImageTinted(NSString *symbol, UIColor *color) {
    (void)color;   // accent seal on purpose, see above
    return tileImage(symbolImage(symbol, 16 * SGRowSizeScale(), UIImageSymbolWeightSemibold), nil, nil);
}

UIImage *SGTileImage(NSString *symbol) {
    return SGTileImageTinted(symbol, nil);
}

UIImage *SGTileImageWithGlyph(UIImage *glyph, UIColor *glyphColor) {
    return tileImage(glyph ?: symbolImage(nil, 16 * SGRowSizeScale(), UIImageSymbolWeightSemibold),
                     glyphColor ? onColor(SGPink()) : nil, nil);
}

UIImage *SGSealCheckImage(BOOL on) {
    CGRect box = CGRectMake(0, 0, 36, 36);
    UIImage *image = [[[UIGraphicsImageRenderer alloc] initWithSize:box.size] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        UIBezierPath *seal = sealPath(CGRectInset(box, 2, 2));
        if (on) {
            [SGPink() setFill];
            [seal fill];
            UIBezierPath *tick = [UIBezierPath bezierPath];
            [tick moveToPoint:CGPointMake(11.5, 18.5)];
            [tick addLineToPoint:CGPointMake(16, 23)];
            [tick addLineToPoint:CGPointMake(25, 13.5)];
            tick.lineWidth = 3;
            tick.lineCapStyle = kCGLineCapRound;
            tick.lineJoinStyle = kCGLineJoinRound;
            [onColor(SGPink()) setStroke];
            [tick stroke];
        } else {
            [[UIColor colorWithWhite:1 alpha:0.28] setStroke];
            seal.lineWidth = 1.6;
            [seal stroke];
        }
    }];
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

@implementation SGSealToggle
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, 44, 44)])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self addTarget:self action:@selector(tap) forControlEvents:UIControlEventTouchUpInside];
    return self;
}
- (CGSize)intrinsicContentSize { return CGSizeMake(44, 44); }
- (void)setOn:(BOOL)on { [self setOn:on animated:NO]; }
- (void)setOn:(BOOL)on animated:(BOOL)animated {
    _on = on;
    self.accessibilityValue = on ? @"On" : @"Off";
    [self setNeedsDisplay];
    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        self.transform = CGAffineTransformMakeScale(0.82, 0.82);
        [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.45 initialSpringVelocity:0.6
                            options:UIViewAnimationOptionAllowUserInteraction
                         animations:^{ self.transform = CGAffineTransformIdentity; } completion:nil];
    }
}
- (void)tap {
    if (SGEnabled(@"spotifyglass.haptics.controls"))
        [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self setOn:!_on animated:YES];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}
- (void)drawRect:(CGRect)rect {
    [SGSealCheckImage(_on) drawInRect:CGRectMake((rect.size.width - 36) / 2, (rect.size.height - 36) / 2, 36, 36)];
}
@end

UIImageView *SGChevronView(void) {
    UIImageView *chevron = SGSymbolView(@"chevron.right", 12, UIImageSymbolWeightSemibold, 16);
    chevron.tintColor = [UIColor colorWithRed:0x48 / 255.0 green:0x48 / 255.0 blue:0x4A / 255.0 alpha:1];
    return chevron;
}

CGFloat SGSectionHeaderHeight(void) { return MAX(40, ceil(SGSubtitleFont().lineHeight) + 16); }
const CGFloat SGSectionGap = 20;

// Every page below draws the same row: a white title over a gray subtitle in Spotify's typeface,
// led by its icon tile. A row whose page named no symbol gets one from its title, so no menu has
// a bare row in it; an empty symbolName is a row that already carries its own picture (a tab
// icon's preview, the name field of Add a Tab) and keeps the slot for it. A row with no title
// at all is a field wearing a cell, and gets no tile either.
static char kModCellKey;
void SGMarkModCell(UITableViewCell *cell) {
    objc_setAssociatedObject(cell, &kModCellKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
BOOL SGIsModCell(UIView *cell) {
    return [objc_getAssociatedObject(cell, &kModCellKey) boolValue];
}

void SGFillCell(UITableViewCell *cell, NSString *title, NSString *subtitle, UIColor *color, NSString *symbolName) {
    SGMarkModCell(cell);
    UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
    content.text = title;
    content.secondaryText = subtitle;
    content.textProperties.font = SGTitleFont();
    content.textProperties.color = color ?: UIColor.whiteColor;
    // Title and subtitle wrap and the row grows with them (automatic dimension), at every
    // Row size / Font size pairing; one-line truncation is what clipped subtitles mid-word.
    content.textProperties.numberOfLines = 0;
    content.textProperties.lineBreakMode = NSLineBreakByWordWrapping;
    content.secondaryTextProperties.font = SGSubtitleFont();
    content.secondaryTextProperties.color = SGGrey();
    content.secondaryTextProperties.numberOfLines = 0;
    content.secondaryTextProperties.lineBreakMode = NSLineBreakByWordWrapping;
    content.textToSecondaryTextVerticalPadding = 1;
    CGFloat pad = 11 * SGRowSizeScale();
    content.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(pad, 14, pad, 14);
    BOOL tiled = title.length && !(symbolName && !symbolName.length);
    if (tiled) {
        NSString *symbol = symbolName.length ? symbolName : SGSymbolForTitle(title);
        content.image = color
            ? tileImage(symbolImage(symbol, 16 * SGRowSizeScale(), UIImageSymbolWeightSemibold), color,
                        [color colorWithAlphaComponent:0.16])
            : SGTileImage(symbol);
        content.imageProperties.maximumSize = CGSizeMake(tileSide(), tileSide());
        content.imageProperties.reservedLayoutSize = CGSizeMake(tileSide(), tileSide());
        content.imageToTextPadding = 12;
    }
    cell.contentConfiguration = content;
    cell.backgroundColor = SGCardBackground();
    cell.contentView.alpha = 1;
    cell.accessibilityHint = nil;
    cell.accessibilityTraits = UIAccessibilityTraitNone;
    // Tap highlight: the mod menus' pink, briefly, the way the mockup's rows light up.
    UIView *selected = [UIView new];
    selected.backgroundColor = [SGPink() colorWithAlphaComponent:0.12];
    cell.selectedBackgroundView = selected;
    cell.accessoryView = nil;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.separatorInset = UIEdgeInsetsMake(0, tiled ? SGTileRowInset : 14, 0, 0);
}

// The "New" pill as a drawn attachment: pink rounded rect, white word, sized off the subtitle
// font (capped, so an accessibility title keeps its room) and sitting on the title's baseline.
static UIImage *newPillImage(void) {
    UIFont *font = [UIFont systemFontOfSize:9 weight:UIFontWeightHeavy];
    NSString *word = @"NEW";
    CGSize text = [word sizeWithAttributes:@{NSFontAttributeName: font, NSKernAttributeName: @0.6}];
    CGSize size = CGSizeMake(ceil(text.width) + 12, ceil(text.height) + 4);
    UIColor *pink = [UIColor colorWithRed:0xFF / 255.0 green:0x5C / 255.0 blue:0x8A / 255.0 alpha:1];
    return [[[UIGraphicsImageRenderer alloc] initWithSize:size] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        UIBezierPath *pill = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(CGRectMake(0, 0, size.width, size.height), 0.5, 0.5)
                                                        cornerRadius:size.height / 2];
        [[pink colorWithAlphaComponent:0.55] setStroke];
        pill.lineWidth = 1;
        [pill stroke];
        [word drawAtPoint:CGPointMake((size.width - text.width) / 2, (size.height - text.height) / 2)
           withAttributes:@{NSFontAttributeName: font, NSKernAttributeName: @0.6, NSForegroundColorAttributeName: pink}];
    }];
}

void SGMarkCellNew(UITableViewCell *cell, NSString *title, UIColor *color) {
    if (![cell.contentConfiguration isKindOfClass:UIListContentConfiguration.class] || !title.length) return;
    UIListContentConfiguration *content = (UIListContentConfiguration *)cell.contentConfiguration;
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName: SGTitleFont(), NSForegroundColorAttributeName: color ?: UIColor.whiteColor}];
    [text appendAttributedString:[[NSAttributedString alloc] initWithString:@"  "]];
    NSTextAttachment *pill = [NSTextAttachment new];
    pill.image = newPillImage();
    // Center the pill on the title's cap height rather than its baseline.
    pill.bounds = CGRectMake(0, (SGTitleFont().capHeight - pill.image.size.height) / 2,
                             pill.image.size.width, pill.image.size.height);
    [text appendAttributedString:[NSAttributedString attributedStringWithAttachment:pill]];
    content.attributedText = text;
    cell.contentConfiguration = content;
    cell.accessibilityLabel = [title stringByAppendingString:@", new"];
}

// The mockup's segmented control: a near-black track with a gray selected segment and white text,
// so it reads as part of the card it sits in rather than a system control dropped on it.
void SGStyleSegmented(UISegmentedControl *control) {
    control.backgroundColor = [UIColor colorWithRed:0x0D / 255.0 green:0x0D / 255.0 blue:0x0F / 255.0 alpha:1];
    control.selectedSegmentTintColor = [UIColor colorWithRed:0x48 / 255.0 green:0x48 / 255.0 blue:0x4A / 255.0 alpha:1];
    [control setTitleTextAttributes:@{NSForegroundColorAttributeName: SGGrey(), NSFontAttributeName: SGSubtitleFont()}
                           forState:UIControlStateNormal];
    [control setTitleTextAttributes:@{NSForegroundColorAttributeName: UIColor.whiteColor, NSFontAttributeName: SGSubtitleFont()}
                           forState:UIControlStateSelected];
}

// Subpage head, Flytify seal: seal badge centered, index pill, big centered title, gray sub.
// Subviews in order: badge, pill, title, subtitle; SGFitPageTitleHeader lays them out.
static UIFont *pageTitleFont(void) {
    UIFont *font = [UIFont fontWithName:@"SpotifyMixUI-Bold" size:32]
        ?: [UIFont systemFontOfSize:32 weight:UIFontWeightHeavy];
    return [[UIFontMetrics metricsForTextStyle:UIFontTextStyleLargeTitle] scaledFontForFont:font];
}
static UIFont *pageSubtitleFont(void) { return scaled(UIFontTextStyleSubheadline, 14); }

UIView *SGPageTitleHeaderIndexed(NSString *title, NSString *subtitle, NSString *indexText) {
    UIImageView *badge = [[UIImageView alloc] initWithImage:SGTileImage(SGSymbolForTitle(title))];
    badge.contentMode = UIViewContentModeScaleAspectFit;
    badge.isAccessibilityElement = NO;
    UILabel *pill = [UILabel new];
    pill.text = indexText;
    pill.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
    pill.textColor = SGPink();
    pill.textAlignment = NSTextAlignmentCenter;
    pill.backgroundColor = [SGPink() colorWithAlphaComponent:0.13];
    pill.layer.borderColor = [SGPink() colorWithAlphaComponent:0.3].CGColor;
    pill.layer.borderWidth = 1;
    pill.clipsToBounds = YES;
    pill.hidden = !indexText.length;
    UILabel *titleLabel = [UILabel new];
    titleLabel.text = title;
    titleLabel.font = pageTitleFont();
    titleLabel.adjustsFontForContentSizeCategory = YES;
    titleLabel.textColor = UIColor.whiteColor;
    titleLabel.textAlignment = NSTextAlignmentCenter;
    titleLabel.numberOfLines = 0;
    UILabel *subtitleLabel = [UILabel new];
    subtitleLabel.text = subtitle;
    subtitleLabel.font = pageSubtitleFont();
    subtitleLabel.adjustsFontForContentSizeCategory = YES;
    subtitleLabel.textColor = SGGrey();
    subtitleLabel.textAlignment = NSTextAlignmentCenter;
    subtitleLabel.numberOfLines = 0;
    UIView *header = [UIView new];
    for (UIView *view in @[badge, pill, titleLabel, subtitleLabel]) [header addSubview:view];
    return header;
}

UIView *SGPageTitleHeader(NSString *title, NSString *subtitle) {
    return SGPageTitleHeaderIndexed(title, subtitle, nil);
}

CGFloat SGPageTitleHeaderHeight(NSString *subtitle, CGFloat width) {
    CGFloat inner = MAX(1, width - 48);
    CGFloat height = 10 + 54 + 10 + textHeight(@"Ag", pageTitleFont(), inner);
    if (subtitle.length) height += 6 + textHeight(subtitle, pageSubtitleFont(), inner);
    return height + 18;
}

void SGFitPageTitleHeader(UITableView *table, UIView *header, NSString *subtitle) {
    if (header.subviews.count < 4) return;
    UIImageView *badge = header.subviews[0];
    UILabel *pill = header.subviews[1];
    UILabel *titleLabel = header.subviews[2];
    UILabel *subtitleLabel = header.subviews[3];
    titleLabel.font = pageTitleFont();
    subtitleLabel.font = pageSubtitleFont();
    CGFloat width = table.bounds.size.width;
    CGFloat inner = MAX(1, width - 48);
    CGFloat y = 10;
    badge.frame = CGRectMake((width - 54) / 2, y, 54, 54);
    y += 54 + 10;
    if (!pill.hidden) {
        [pill sizeToFit];
        CGFloat pillWidth = pill.bounds.size.width + 24;
        pill.frame = CGRectMake((width - pillWidth) / 2, y, pillWidth, 24);
        pill.layer.cornerRadius = 12;
        y += 24 + 10;
    }
    CGFloat titleHeight = ceil([titleLabel sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
    titleLabel.frame = CGRectMake(24, y, inner, titleHeight);
    y += titleHeight;
    if (subtitle.length) {
        CGFloat subtitleHeight = ceil([subtitleLabel sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
        subtitleLabel.frame = CGRectMake(24, y + 6, inner, subtitleHeight);
        y += 6 + subtitleHeight;
    } else subtitleLabel.frame = CGRectZero;
    CGSize size = CGSizeMake(width, y + 18);
    if (CGSizeEqualToSize(header.bounds.size, size)) return;
    header.frame = (CGRect){header.frame.origin, size};
    if (header == table.tableHeaderView) table.tableHeaderView = header;
}

UIView *SGSectionHeader(UITableView *table, NSString *title) {
    UILabel *label = [UILabel new];
    label.attributedText = [[NSAttributedString alloc] initWithString:title.uppercaseString
        attributes:@{NSFontAttributeName: SGSubtitleFont(), NSKernAttributeName: @1.4,
                     NSForegroundColorAttributeName: SGGrey()}];
    label.font = SGSubtitleFont();
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = SGGrey();
    // On the header's foot, 7pt over the card, however tall Dynamic Type makes the line.
    CGFloat height = ceil(label.font.lineHeight);
    label.frame = CGRectMake(22, SGSectionHeaderHeight() - 8 - height, table.bounds.size.width - 44, height);
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, table.bounds.size.width, SGSectionHeaderHeight())];
    [header addSubview:label];
    return header;
}

static const CGFloat kFooterTop = 8, kFooterBottom = 4;

static CGFloat footerTextHeight(UITableView *table, NSString *text) {
    // An inset grouped table narrows its footers by its side margins, and the label wraps at that width.
    CGFloat inset = table.style == UITableViewStyleInsetGrouped ? table.layoutMargins.left + table.layoutMargins.right : 0;
    CGFloat width = MAX(table.bounds.size.width - inset - 32, 100);
    return ceil([text boundingRectWithSize:CGSizeMake(width, CGFLOAT_MAX)
                                   options:NSStringDrawingUsesLineFragmentOrigin
                                attributes:@{NSFontAttributeName: SGSubtitleFont()}
                                   context:nil].size.height);
}

UIView *SGSectionFooter(UITableView *table, NSString *text) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = SGSubtitleFont();
    label.adjustsFontForContentSizeCategory = YES;
    label.textColor = SGGrey();
    label.numberOfLines = 0;
    // The footer view itself is inset by the table's layout margins in an inset grouped
    // table, so the label starts at its edge; starting 16pt in again made it wider than
    // the height was measured for and the text ran into the rows below.
    CGFloat footerInset = table.style == UITableViewStyleInsetGrouped
        ? table.layoutMargins.left + table.layoutMargins.right : 32;
    CGFloat labelX = table.style == UITableViewStyleInsetGrouped ? 0 : 16;
    label.frame = CGRectMake(labelX, kFooterTop,
                             MAX(table.bounds.size.width - footerInset, 100), footerTextHeight(table, text));
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    UIView *footer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, table.bounds.size.width, SGSectionFooterHeight(table, text))];
    [footer addSubview:label];
    return footer;
}

CGFloat SGSectionFooterHeight(UITableView *table, NSString *text) {
    return kFooterTop + footerTextHeight(table, text) + kFooterBottom;
}

UITableViewCell *SGDequeueCell(UITableView *table, NSString *identifier) {
    UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:identifier]
        ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
    SGMarkModCell(cell);
    return cell;
}

// Spotify's list titles carry its typeface at 13pt.
void SGAdoptFonts(UIView *list, UIView *row) {
    if (sg_spotifyFont) return;
    SGForEachView(list, ^(UIView *v) {
        if (sg_spotifyFont || ![v isKindOfClass:UILabel.class] || SGIsInside(v, row)) return;
        UILabel *label = (UILabel *)v;
        if (label.text.length >= 2 && label.font.pointSize == 13) sg_spotifyFont = label.font;
    });
}

UIViewController *SGTopController(void) {
    UIViewController *top = nil;
    NSInteger best = -1;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        // A foreground scene beats a background one, and its key window beats the rest; a window
        // with no root yet (mid scene-connect) is never a candidate, so it cannot shadow a real
        // top controller or leave top nil while another window has one.
        NSInteger sceneRank = scene.activationState == UISceneActivationStateForegroundActive ? 2
            : scene.activationState == UISceneActivationStateForegroundInactive ? 1 : 0;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.hidden || !window.rootViewController) continue;
            NSInteger rank = sceneRank * 2 + (window.isKeyWindow ? 1 : 0);
            if (rank > best) {
                best = rank;
                top = window.rootViewController;
            }
        }
    }
    // Stop at a controller on its way out: whatever it presented is going with it, and callers
    // that check isBeingDismissed wait for the dismissal instead of presenting into it.
    while (top.presentedViewController && !top.isBeingDismissed) {
        top = top.presentedViewController;
        if (top.isBeingDismissed) break;
    }
    return top;
}

// The fork's repo. Its links stay hidden while this is nil.
NSString *const SGRepoURL = @"https://github.com/dmanase2030/flytify";

void SGOpenURL(NSString *url) {
    NSURL *target = url ? [NSURL URLWithString:url] : nil;
    if (!target) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [UIApplication.sharedApplication openURL:target options:@{} completionHandler:nil];
    });
}
