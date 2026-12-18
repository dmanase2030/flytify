// Dev Mode (DevMode.h): one toggle, and under it the tools a bug report or a bad
// state actually needs. Destructive rows confirm first and wear the warning color;
// the rest read or copy what is really stored, through the same functions the Mod
// page uses (App/About/Backup.m, AboutSettings.m) and the feature pages' own
// clearing calls (Home pins, Listening stats, the artwork cache).
#import <sys/utsname.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "DevMode.h"
#import "App/About/About.h"
#import "App/Onboarding/Onboarding.h"
#import "Shared/Flags/Flags.h"
#import "Shared/ListeningStats/ListeningStats.h"
#import "Shared/ListeningStats/SGPlayLog.h"
#import "Redesigned/Home/HomePins.h"
#import "Redesigned/Kit/SGRArtwork.h"

BOOL SGDevModeOn(void) {
    return SGHidden(SGKeyDevMode);
}

static SGModRow *devRow(SGModRow *row, NSString *symbol) {
    row = SGWithTile(row, symbol, UIColor.systemOrangeColor);
    row.visible = ^BOOL { return SGDevModeOn(); };
    row.appliesAtOnce = YES;
    return row;
}

static SGModRow *dangerRow(NSString *title, NSString *subtitle, NSString *symbol, void (^action)(void)) {
    SGModRow *row = devRow(SGActionRow(title, subtitle, action), symbol);
    row.color = SGRed();
    return row;
}

static void confirm(NSString *title, NSString *message, NSString *verb, void (^go)(void)) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                  message:message
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:verb style:UIAlertActionStyleDestructive
        handler:^(UIAlertAction *action) { go(); }]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static void toast(NSString *title) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:nil
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static NSDictionary *stored(void) {
    return [NSUserDefaults.standardUserDefaults
        persistentDomainForName:NSBundle.mainBundle.bundleIdentifier] ?: @{};
}

static NSUInteger storedCount(NSString *prefix) {
    NSUInteger count = 0;
    for (NSString *key in stored()) if ([key hasPrefix:prefix]) count++;
    return count;
}

static NSString *ageText(NSString *atKey);
static NSString *breadcrumbValue(NSString *hook, NSString *atKey) {
    if (!hook.length) return @"none";
    id at = [NSUserDefaults.standardUserDefaults objectForKey:atKey];
    if ([at isKindOfClass:NSNumber.class] && isfinite([(NSNumber *)at doubleValue])) {
        NSDate *when = [NSDate dateWithTimeIntervalSince1970:[(NSNumber *)at doubleValue]];
        NSDateFormatter *format = [NSDateFormatter new];
        format.dateStyle = NSDateFormatterShortStyle;
        format.timeStyle = NSDateFormatterMediumStyle;
        return [NSString stringWithFormat:@"%@, %@ (%@)", hook, [format stringFromDate:when], ageText(atKey)];
    }
    return hook;
}

static NSString *flagOverridesText(void) {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    NSDictionary *all = stored();
    for (NSString *key in [all.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        if (![key hasPrefix:SGFlagOverridePrefix]) continue;
        [lines addObject:[NSString stringWithFormat:@"%@ = %@",
            [key substringFromIndex:SGFlagOverridePrefix.length], all[key]]];
    }
    return lines.count ? [lines componentsJoinedByString:@"\n"] : @"No flag overrides stored.";
}

static NSString *ageText(NSString *atKey) {
    id at = [NSUserDefaults.standardUserDefaults objectForKey:atKey];
    if (![at isKindOfClass:NSNumber.class] || !isfinite([(NSNumber *)at doubleValue])) return @"never";
    NSTimeInterval age = NSDate.date.timeIntervalSince1970 - [(NSNumber *)at doubleValue];
    if (age < 60) return @"just now";
    if (age < 3600) return [NSString stringWithFormat:@"%ldm ago", (long)(age / 60)];
    if (age < 86400) return [NSString stringWithFormat:@"%ldh ago", (long)(age / 3600)];
    return [NSString stringWithFormat:@"%ldd ago", (long)(age / 86400)];
}

static NSString *cacheSizeText(void) {
    NSURL *caches = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory
                                                         inDomains:NSUserDomainMask].firstObject;
    NSURL *disk = [caches URLByAppendingPathComponent:@"spotifyglass-artwork"];
    unsigned long long bytes = 0;
    NSDirectoryEnumerator<NSURL *> *walk = [NSFileManager.defaultManager
        enumeratorAtURL:disk includingPropertiesForKeys:@[NSURLFileSizeKey] options:0 errorHandler:nil];
    NSUInteger seen = 0;
    for (NSURL *file in walk) {
        if (++seen > 4000) break;
        NSNumber *size = nil;
        [file getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
        bytes += size.unsignedLongLongValue;
    }
    return [NSByteCountFormatter stringFromByteCount:(long long)bytes
                                          countStyle:NSByteCountFormatterCountStyleFile];
}

static void copyText(NSString *label, NSString *text) {
    UIPasteboard.generalPasteboard.string = text ?: @"";
    toast([label stringByAppendingString:@" copied"]);
}

// Hero card over the page: status, and the three numbers a bug report asks for first.
@interface SGDevHeroView : UIView
- (void)refresh;
@end

@implementation SGDevHeroView {
    UILabel *_status, *_sub, *_keys, *_flags, *_crumb;
    UIView *_card, *_pill;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _card = [UIView new];
    _card.backgroundColor = SGCardBackground();
    _card.layer.cornerRadius = 26;
    _card.layer.borderWidth = 1;
    _card.layer.borderColor = SGLineColor().CGColor;
    [self addSubview:_card];
    UIImageView *seal = [[UIImageView alloc] initWithImage:SGTileImageTinted(@"hammer.fill", UIColor.systemOrangeColor)];
    seal.tag = 1;
    [_card addSubview:seal];
    UILabel *title = [UILabel new];
    title.tag = 2;
    title.text = @"Dev Mode";
    title.textColor = UIColor.whiteColor;
    title.font = [UIFont systemFontOfSize:24 * MIN(SGTextScale(), 1.3) weight:UIFontWeightHeavy];
    [_card addSubview:title];
    _pill = [UIView new];
    _pill.backgroundColor = [UIColor.systemOrangeColor colorWithAlphaComponent:0.16];
    _pill.layer.cornerRadius = 13;
    _pill.layer.borderWidth = 1;
    _pill.layer.borderColor = [UIColor.systemOrangeColor colorWithAlphaComponent:0.45].CGColor;
    [_card addSubview:_pill];
    _status = [UILabel new];
    _status.font = [UIFont systemFontOfSize:11 weight:UIFontWeightHeavy];
    _status.textColor = UIColor.systemOrangeColor;
    _status.textAlignment = NSTextAlignmentCenter;
    [_pill addSubview:_status];
    _sub = [UILabel new];
    _sub.numberOfLines = 0;
    _sub.textColor = SGGrey();
    _sub.font = [UIFont systemFontOfSize:13 * MIN(SGTextScale(), 1.3)];
    [_card addSubview:_sub];
    _keys = [self statIn:_card];
    _flags = [self statIn:_card];
    _crumb = [self statIn:_card];
    [self refresh];
    return self;
}
- (UILabel *)statIn:(UIView *)card {
    UILabel *label = [UILabel new];
    label.numberOfLines = 2;
    label.textColor = UIColor.whiteColor;
    [card addSubview:label];
    return label;
}
- (NSAttributedString *)stat:(NSString *)value name:(NSString *)name {
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc]
        initWithString:[NSString stringWithFormat:@"%@\n%@", value, name]];
    [text addAttributes:@{NSFontAttributeName: [UIFont systemFontOfSize:18 weight:UIFontWeightHeavy],
                          NSForegroundColorAttributeName: UIColor.whiteColor}
                  range:NSMakeRange(0, value.length)];
    [text addAttributes:@{NSFontAttributeName: [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold],
                          NSForegroundColorAttributeName: SGGrey()}
                  range:NSMakeRange(value.length + 1, name.length)];
    return text;
}
- (void)refresh {
    BOOL on = SGDevModeOn();
    _status.text = on ? @"DEV ON" : @"DEV OFF";
    _sub.text = on ? @"Diagnostics, breadcrumbs, flags and recovery tools. Destructive rows ask first."
                   : @"Off. Flip the switch below to show the tools.";
    _keys.attributedText = [self stat:[NSString stringWithFormat:@"%lu",
        (unsigned long)storedCount(@"spotifyglass.")] name:@"stored keys"];
    _flags.attributedText = [self stat:[NSString stringWithFormat:@"%lu",
        (unsigned long)storedCount(SGFlagOverridePrefix)] name:@"flag overrides"];
    _crumb.attributedText = [self stat:ageText(@"spotifyglass.diagnostics.lastHookAt")
                                  name:@"last breadcrumb"];
    [self setNeedsLayout];
}
- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat textWidth = size.width - 32 - 40;
    CGFloat sub = [_sub sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height;
    return CGSizeMake(size.width, 20 + 46 + 10 + ceil(sub) + 16 + 44 + 18);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    _card.frame = CGRectMake(16, 10, width - 32, self.bounds.size.height - 20);
    CGFloat inner = _card.bounds.size.width - 40;
    [_card viewWithTag:1].frame = CGRectMake(20, 20, 46, 46);
    [_card viewWithTag:2].frame = CGRectMake(78, 24, inner - 58 - 84, 32);
    _pill.frame = CGRectMake(_card.bounds.size.width - 20 - 76, 28, 76, 26);
    _status.frame = _pill.bounds;
    CGFloat subHeight = [_sub sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height;
    _sub.frame = CGRectMake(20, 76, inner, ceil(subHeight));
    CGFloat y = CGRectGetMaxY(_sub.frame) + 16;
    CGFloat col = inner / 3;
    _keys.frame = CGRectMake(20, y, col, 44);
    _flags.frame = CGRectMake(20 + col, y, col, 44);
    _crumb.frame = CGRectMake(20 + col * 2, y, col, 44);
}
@end


UIViewController *SGDevModePage(void) {
    SGModRow *toggle = SGWithTile(SGOptionRow(@"Dev mode",
        @"Diagnostics, breadcrumbs, flag overrides and recovery tools below. Off hides them all.",
        SGKeyDevMode), @"hammer.fill", UIColor.systemOrangeColor);
    toggle.appliesAtOnce = YES;
    toggle.isNew = YES;

    struct utsname machine;
    uname(&machine);
    NSString *device = @(machine.machine);

    NSArray<SGModSection *> *sections = @[
        SGNotedSection(nil, @[toggle],
            @"For bug reports and recovery. Destructive rows ask first; nothing here runs on its own."),
        SGNotedSection(@"Build", @[
            devRow(SGStatActionRow(@"Flytify", @"Tap to copy", ^NSString *{ return @(SG_VERSION); }, ^{ copyText(@"Version", @(SG_VERSION)); }), @"info.circle.fill"),
            devRow(SGStatActionRow(@"Spotify", @"Tap to copy", ^NSString *{ return SGSpotifyVersion(); }, ^{ copyText(@"Spotify version", SGSpotifyVersion()); }), @"music.note"),
            devRow(SGStatRow(@"iOS", ^NSString *{ return UIDevice.currentDevice.systemVersion; }), @"iphone"),
            devRow(SGStatActionRow(@"Device", @"Tap to copy", ^NSString *{ return device; }, ^{ copyText(@"Device", device); }), @"iphone.gen3"),
            devRow(SGStatRow(@"Look", ^NSString *{
                return SGRedesignedUIStored() ? @"Redesigned" : @"Native";
            }), @"paintpalette.fill"),
            devRow(SGStatRow(@"Stored settings", ^NSString *{
                return [NSString stringWithFormat:@"%lu keys", (unsigned long)storedCount(@"spotifyglass.")];
            }), @"key.fill"),
            devRow(SGStatRow(@"Flag overrides", ^NSString *{
                return [NSString stringWithFormat:@"%lu", (unsigned long)storedCount(SGFlagOverridePrefix)];
            }), @"flag.fill"),
        ], @"Tap a value to copy it. Counts read what is really stored."),
        SGNotedSection(@"Diagnostics", @[
            devRow(SGActionRow(@"Share diagnostics",
                @"Versions, breadcrumbs, this launch's log and Spotify's config. Song names can show.",
                ^{ SGShareDiagnostics(); }), @"stethoscope"),
            devRow(SGActionRow(@"Copy diagnostics", @"The same report, on the clipboard", ^{
                UIPasteboard.generalPasteboard.string = SGDiagnosticsText();
                toast(@"Diagnostics copied");
            }), @"doc.on.doc.fill"),
            devRow(SGStatRow(@"Last breadcrumb", ^NSString *{
                return breadcrumbValue(SGBreadcrumbLast(), @"spotifyglass.diagnostics.lastHookAt");
            }), @"point.topleft.down.curvedto.point.bottomright.up"),
            devRow(SGStatRow(@"Previous breadcrumb", ^NSString *{
                return breadcrumbValue(SGBreadcrumbPrevious(), @"spotifyglass.diagnostics.previousHookAt");
            }), @"clock.arrow.circlepath"),
            devRow(SGActionRow(@"Copy breadcrumbs", nil, ^{
                UIPasteboard.generalPasteboard.string = [NSString stringWithFormat:@"last: %@\nprevious: %@",
                    breadcrumbValue(SGBreadcrumbLast(), @"spotifyglass.diagnostics.lastHookAt"),
                    breadcrumbValue(SGBreadcrumbPrevious(), @"spotifyglass.diagnostics.previousHookAt")];
                toast(@"Breadcrumbs copied");
            }), @"doc.on.doc"),
        ], @"Share or copy the report for a bug report. Song names can show in it."),
        SGNotedSection(@"Flags", @[
            devRow(SGPageRow(@"All flags", ^UIViewController *{ return SGAllFlagsPage(); }), @"flag.fill"),
            devRow(SGActionRow(@"Copy flag overrides", @"Every stored override, key = value", ^{
                UIPasteboard.generalPasteboard.string = flagOverridesText();
                toast(@"Flag overrides copied");
            }), @"doc.on.doc.fill"),
        ], @"Overrides force Spotify flags; copy them before resetting."),
        SGNotedSection(@"Backup and replay", @[
            devRow(SGActionRow(@"Export settings", nil, ^{ SGExportSettings(); }), @"square.and.arrow.up"),
            devRow(SGActionRow(@"Import settings", nil, ^{ SGImportSettings(); }), @"square.and.arrow.down"),
            devRow(SGActionRow(@"Replay setup", @"The first-launch setup, again",
                ^{ SGShowOnboarding(); }), @"map.fill"),
            devRow(SGActionRow(@"What's new", @"What this version brought",
                ^{ SGShowWhatsNew(); }), @"sparkles"),
            devRow(SGActionRow(@"Restart Spotify", @"Close Spotify so switches read afresh", ^{
                confirm(@"Restart Spotify?", @"Spotify closes; open it again to come back.",
                        @"Restart", ^{ SGRestartSpotify(); });
            }), @"arrow.clockwise"),
        ], @"Export before you reset. Replay never touches your settings."),
        SGNotedSection(@"Cache and data", @[
            devRow(SGStatActionRow(@"Artwork cache", @"On disk, tap to copy the size",
                ^NSString *{ return cacheSizeText(); },
                ^{ copyText(@"Cache size", cacheSizeText()); }), @"photo.stack.fill"),
            devRow(SGStatRow(@"Pinned cards", ^NSString *{
                return [NSString stringWithFormat:@"%lu", (unsigned long)SGRHomePins().count];
            }), @"pin.fill"),
            devRow(SGStatRow(@"Recorded plays", ^NSString *{
                return [NSString stringWithFormat:@"%lu", (unsigned long)SGListeningLog().plays.count];
            }), @"chart.bar.fill"),
            dangerRow(@"Clear artwork cache", @"Upgraded covers in memory and on disk; they refetch as rows draw",
                @"photo.on.rectangle.angled", ^{
                confirm(@"Clear artwork cache?",
                        @"Covers load again as screens draw. Nothing else is touched.",
                        @"Clear", ^{ SGRArtworkClearCache(); toast(@"Artwork cache cleared"); });
            }),
            dangerRow(@"Clear pins", @"Take every pinned card off Home", @"pin.slash.fill", ^{
                if (!SGRHomePins().count) { toast(@"No pins to clear"); return; }
                confirm(@"Clear pins?", @"Every pinned card comes off Home.",
                        @"Clear", ^{ SGRHomePinsClear(); });
            }),
            dangerRow(@"Erase listening stats", @"The on-phone play log, gone for good", @"chart.bar.xaxis", ^{
                confirm(@"Erase listening history?",
                        @"Every recorded play is deleted from this phone. Spotify's own history is untouched.",
                        @"Erase", ^{ [SGListeningLog() erase]; });
            }),
            dangerRow(@"Reset all settings", @"Every switch back to stock, then Spotify restarts", @"trash.fill", ^{
                SGConfirmResetSettings();
            }),
        ], @"Red rows delete or clear. Every one asks first."),
    ];
    SGModPage *page = [[SGModPage alloc] initWithTitle:@"Dev Mode"
        intro:@"Developer tools for bug reports and recovery."
        sections:sections footer:nil];
    SGDevHeroView *hero = [SGDevHeroView new];
    page.homeHeader = hero;
    page.refreshHeader = ^{ [hero refresh]; };
    toggle.changed = ^(BOOL on) { [hero refresh]; };
    return page;
}
