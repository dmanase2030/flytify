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

static NSString *breadcrumbValue(NSString *hook, NSString *atKey) {
    if (!hook.length) return @"none";
    id at = [NSUserDefaults.standardUserDefaults objectForKey:atKey];
    if ([at isKindOfClass:NSNumber.class] && isfinite([(NSNumber *)at doubleValue])) {
        NSDate *when = [NSDate dateWithTimeIntervalSince1970:[(NSNumber *)at doubleValue]];
        NSDateFormatter *format = [NSDateFormatter new];
        format.dateStyle = NSDateFormatterShortStyle;
        format.timeStyle = NSDateFormatterMediumStyle;
        return [NSString stringWithFormat:@"%@, %@", hook, [format stringFromDate:when]];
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
        SGSection(@"Build", @[
            devRow(SGStatRow(@"Flytify", ^NSString *{ return @(SG_VERSION); }), @"info.circle.fill"),
            devRow(SGStatRow(@"Spotify", ^NSString *{ return SGSpotifyVersion(); }), @"music.note"),
            devRow(SGStatRow(@"iOS", ^NSString *{ return UIDevice.currentDevice.systemVersion; }), @"iphone"),
            devRow(SGStatRow(@"Device", ^NSString *{ return device; }), @"iphone.gen3"),
            devRow(SGStatRow(@"Look", ^NSString *{
                return SGRedesignedUIStored() ? @"Redesigned" : @"Native";
            }), @"paintpalette.fill"),
            devRow(SGStatRow(@"Stored settings", ^NSString *{
                return [NSString stringWithFormat:@"%lu keys", (unsigned long)storedCount(@"spotifyglass.")];
            }), @"key.fill"),
            devRow(SGStatRow(@"Flag overrides", ^NSString *{
                return [NSString stringWithFormat:@"%lu", (unsigned long)storedCount(SGFlagOverridePrefix)];
            }), @"flag.fill"),
        ]),
        SGSection(@"Diagnostics", @[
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
        ]),
        SGSection(@"Flags", @[
            devRow(SGPageRow(@"All flags", ^UIViewController *{ return SGAllFlagsPage(); }), @"flag.fill"),
            devRow(SGActionRow(@"Copy flag overrides", @"Every stored override, key = value", ^{
                UIPasteboard.generalPasteboard.string = flagOverridesText();
                toast(@"Flag overrides copied");
            }), @"doc.on.doc.fill"),
        ]),
        SGSection(@"Backup and replay", @[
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
        ]),
        SGSection(@"Cache and data", @[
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
        ]),
    ];
    SGModPage *page = [[SGModPage alloc] initWithTitle:@"Dev Mode"
        intro:@"Developer tools for bug reports and recovery."
        sections:sections footer:nil];
    return page;
}
