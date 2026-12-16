// ListeningStats.h says what Listening stats is. This is its page: the switch, a row per period opening
// its tops, the export picked and merged in, and the log erased. Built from SGModPage's rows, so it looks
// the same under either look.
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "ListeningStats.h"
#import "SGPlayLog.h"

static const int64_t kDay = 86400;

static NSString *duration(int64_t ms) {
    int64_t minutes = ms / 60000;
    if (minutes < 60) return [NSString stringWithFormat:@"%lld min", minutes];
    return [NSString stringWithFormat:@"%lld h %lld min", minutes / 60, minutes % 60];
}

static NSString *playsText(NSUInteger plays) {
    return [NSString stringWithFormat:plays == 1 ? @"%lu play" : @"%lu plays", (unsigned long)plays];
}

static void showAlert(NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}


static SGModSection *topSection(NSString *title, NSArray<SGStatEntry *> *entries) {
    NSMutableArray<SGModRow *> *rows = [NSMutableArray array];
    [entries enumerateObjectsUsingBlock:^(SGStatEntry *entry, NSUInteger i, BOOL *stop) {
        NSString *plays = playsText(entry.plays);
        NSString *time = duration(entry.ms);
        SGModRow *row = SGStatRow([NSString stringWithFormat:@"%lu  %@", (unsigned long)i + 1, entry.name],
                                  ^NSString *{ return plays; });
        row.subtitle = entry.detail.length
            ? [NSString stringWithFormat:@"%@ · %@", entry.detail, time] : time;
        [rows addObject:row];
    }];
    if (!rows.count) [rows addObject:SGStatRow(@"Nothing yet", nil)];
    return SGSection(title, rows);
}

#pragma mark - hero

// The stats hero: period picker, big listening time, the last seven days as accent
// bars, streak and time of day. Every number is counted from the log as the page
// opens; nothing is estimated or filled in.
@interface SGStatsHero : UIView
@property (nonatomic, copy) void (^periodChanged)(NSInteger period);
@end

@implementation SGStatsHero {
    UISegmentedControl *_periods;
    UILabel *_big, *_sub, *_streak, *_daypart;
    NSArray<UIView *> *_bars;
    NSArray<UILabel *> *_barLabels;
}

- (instancetype)initWithPeriod:(NSInteger)period {
    self = [super initWithFrame:CGRectMake(0, 0, 390, 348)];
    if (!self) return nil;
    self.backgroundColor = UIColor.clearColor;
    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithRed:0x1c / 255.0 green:0x1c / 255.0 blue:0x1e / 255.0 alpha:1];
    card.layer.cornerRadius = 18;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.frame = CGRectMake(16, 8, self.bounds.size.width - 32, 332);
    card.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self addSubview:card];
    CGFloat width = card.bounds.size.width;
    _periods = [[UISegmentedControl alloc] initWithItems:@[@"Week", @"Month", @"All"]];
    _periods.selectedSegmentIndex = period;
    _periods.frame = CGRectMake(16, 16, width - 32, 34);
    _periods.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_periods addTarget:self action:@selector(periodPicked) forControlEvents:UIControlEventValueChanged];
    [card addSubview:_periods];
    _big = [UILabel new];
    _big.font = [UIFont systemFontOfSize:38 weight:UIFontWeightHeavy];
    _big.textColor = UIColor.whiteColor;
    _big.frame = CGRectMake(16, 62, width - 32, 46);
    _big.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [card addSubview:_big];
    _sub = [UILabel new];
    _sub.font = [UIFont systemFontOfSize:14];
    _sub.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    _sub.frame = CGRectMake(16, 110, width - 32, 20);
    _sub.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [card addSubview:_sub];
    NSMutableArray<UIView *> *bars = [NSMutableArray array];
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    for (NSInteger i = 0; i < 7; i++) {
        UIView *bar = [UIView new];
        bar.backgroundColor = SGPink();
        bar.layer.cornerRadius = 4;
        bar.layer.cornerCurve = kCACornerCurveContinuous;
        [card addSubview:bar];
        [bars addObject:bar];
        UILabel *label = [UILabel new];
        label.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
        label.textColor = [UIColor colorWithWhite:1 alpha:0.5];
        label.textAlignment = NSTextAlignmentCenter;
        [card addSubview:label];
        [labels addObject:label];
    }
    _bars = bars;
    _barLabels = labels;
    _streak = [UILabel new];
    _streak.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _streak.textColor = UIColor.whiteColor;
    _streak.frame = CGRectMake(16, 282, width - 32, 20);
    _streak.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [card addSubview:_streak];
    _daypart = [UILabel new];
    _daypart.font = [UIFont systemFontOfSize:13];
    _daypart.textColor = [UIColor colorWithWhite:1 alpha:0.6];
    _daypart.frame = CGRectMake(16, 304, width - 32, 18);
    _daypart.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [card addSubview:_daypart];
    [self fillWithPeriod:period];
    return self;
}

- (void)periodPicked {
    if (self.periodChanged) self.periodChanged(_periods.selectedSegmentIndex);
}

- (void)fillWithPeriod:(NSInteger)period {
    NSArray<SGPlay *> *plays = SGListeningLog().plays;
    int64_t now = (int64_t)time(NULL);
    int64_t since = period == 0 ? now - 7 * kDay : period == 1 ? now - 30 * kDay : 0;
    SGStats *stats = SGStatsSince(plays, since, 1);
    NSMutableSet<NSString *> *songs = [NSMutableSet set];
    int64_t dayMs[7] = {0};
    int64_t parts[4] = {0};
    NSMutableSet<NSNumber *> *days = [NSMutableSet set];
    NSCalendar *calendar = NSCalendar.currentCalendar;
    NSDate *today = [calendar startOfDayForDate:NSDate.date];
    for (SGPlay *play in plays) {
        NSDate *when = [NSDate dateWithTimeIntervalSince1970:play.end];
        NSInteger ago = [calendar components:NSCalendarUnitDay fromDate:[calendar startOfDayForDate:when]
                                      toDate:today options:0].day;
        [days addObject:@(ago)];
        if (ago >= 0 && ago < 7) dayMs[6 - ago] += play.ms;
        if (play.end < since) continue;
        [songs addObject:[NSString stringWithFormat:@"%@\t%@", play.title, play.artist]];
        NSInteger hour = [calendar component:NSCalendarUnitHour fromDate:when];
        parts[hour < 6 ? 3 : hour < 12 ? 0 : hour < 18 ? 1 : 2] += play.ms;
    }
    _big.text = stats.ms ? duration(stats.ms) : @"Nothing yet";
    _sub.text = stats.plays
        ? [NSString stringWithFormat:@"%@ · %lu songs", playsText(stats.plays), (unsigned long)songs.count]
        : @"Play a song and it counts here";
    int64_t most = 1;
    for (NSInteger i = 0; i < 7; i++) most = MAX(most, dayMs[i]);
    CGFloat width = self.bounds.size.width - 32;
    CGFloat slot = (width - 32) / 7;
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateFormat = @"EEEEE";
    for (NSInteger i = 0; i < 7; i++) {
        CGFloat height = MAX(4, 92.0 * dayMs[i] / most);
        _bars[i].frame = CGRectMake(16 + 16 + i * slot + (slot - 22) / 2, 252 - height, 22, height);
        _bars[i].alpha = dayMs[i] ? 1 : 0.25;
        NSDate *day = [today dateByAddingTimeInterval:(i - 6) * kDay];
        _barLabels[i].text = [formatter stringFromDate:day];
        _barLabels[i].frame = CGRectMake(16 + 16 + i * slot, 256, slot, 16);
    }
    NSInteger streak = 0;
    for (NSInteger ago = [days containsObject:@0] ? 0 : 1; [days containsObject:@(ago)]; ago++) streak++;
    _streak.text = streak
        ? [NSString stringWithFormat:@"%ld day streak", (long)streak] : @"No streak yet";
    NSArray<NSString *> *names = @[@"Morning", @"Afternoon", @"Evening", @"Night"];
    NSInteger best = 0;
    for (NSInteger i = 1; i < 4; i++) if (parts[i] > parts[best]) best = i;
    int64_t total = parts[0] + parts[1] + parts[2] + parts[3];
    _daypart.text = total
        ? [NSString stringWithFormat:@"You listen most in the %@ · %lld%%",
           names[best].lowercaseString, parts[best] * 100 / total]
        : @"Time of day shows once you have plays";
}

@end

#pragma mark - import

// From the pick until the plays are merged: the import row reads Importing… and takes no second pick.
static BOOL sg_importing;

@interface SGExportPicker : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, weak) UITableViewController *page;
@end

@implementation SGExportPicker

// The export runs to tens of megabytes, so it is unzipped and parsed off the main thread; the log is
// the main thread's, so the merge comes back to it.
- (void)documentPicker:(UIDocumentPickerViewController *)picker didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    UITableViewController *page = self.page;
    sg_importing = YES;
    [page.tableView reloadData];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"Importing");
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSMutableArray<SGPlay *> *plays = [NSMutableArray array];
        NSUInteger files = 0;
        for (NSURL *url in urls) {
            NSData *data = [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:nil];
            NSArray<NSData *> *jsons = [url.pathExtension.lowercaseString isEqualToString:@"zip"] ? SGJSONFilesInZip(data) : (data ? @[data] : @[]);
            for (NSData *json in jsons) {
                NSArray<SGPlay *> *found = SGPlaysFromExport(json);
                if (!found) continue;
                files++;
                [plays addObjectsFromArray:found];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            sg_importing = NO;
            [page.tableView reloadData];
            if (!files) {
                showAlert(@"No listening history found", @"Pick the StreamingHistory_music or Streaming_History_Audio files of Spotify's data export, or the zip they came in.");
                return;
            }
            NSUInteger added = [SGListeningLog() merge:plays];
            SGLog(@"stats: %lu plays in %lu files, %lu new", (unsigned long)plays.count, (unsigned long)files, (unsigned long)added);
            [page.tableView reloadData];
            showAlert(@"Imported", [NSString stringWithFormat:@"%@ added from %lu %@, %lu skipped as already here.", playsText(added),
                                   (unsigned long)files, files == 1 ? @"file" : @"files", (unsigned long)(plays.count - added)]);
        });
    });
}

@end

static void pickExport(UITableViewController *page) {
    if (sg_importing) return;
    static SGExportPicker *delegate;
    if (!delegate) delegate = [SGExportPicker new];
    delegate.page = page;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeJSON, UTTypeZIP] asCopy:YES];
    picker.allowsMultipleSelection = YES;
    picker.delegate = delegate;
    [SGTopController() presentViewController:picker animated:YES completion:nil];
}

static void confirmErase(UITableViewController *page) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Erase listening history?"
                                                                  message:@"Every play recorded on this phone and every one imported is deleted. Spotify's own history is untouched."
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Erase" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [SGListeningLog() erase];
        [page.tableView reloadData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

#pragma mark - page

static UIViewController *statsPage(NSInteger period) {
    int64_t now = (int64_t)time(NULL);
    int64_t since = period == 0 ? now - 7 * kDay : period == 1 ? now - 30 * kDay : 0;
    SGStats *stats = SGStatsSince(SGListeningLog().plays, since, 10);
    SGModRow *import = SGWithSymbol(SGStatActionRow(@"Import Spotify's data export", nil,
                                                    ^NSString *{ return sg_importing ? @"Importing…" : nil; }, nil), @"square.and.arrow.down");
    SGModRow *erase = SGWithSymbol(SGActionRow(@"Erase listening history", nil, nil), @"trash");
    erase.color = SGRed();
    SGModPage *page = [[SGModPage alloc] initWithTitle:@"Listening stats" intro:nil sections:@[
        topSection(@"Top tracks", stats.tracks),
        topSection(@"Top artists", stats.artists),
        topSection(@"Top albums", stats.albums),
        SGNotedSection(@"Recording", @[SGSwitchRow(@"Record plays", nil, SGKeyListeningStats)],
                       @"A play counts once it has run 30 seconds, or half of a shorter track. Everything stays on this phone."),
        SGNotedSection(nil, @[
            SGStatRow(@"Plays", ^NSString *{ return [NSString stringWithFormat:@"%lu", (unsigned long)SGListeningLog().plays.count]; }),
            import,
        ], @"In Spotify's account privacy settings, ask for your data: the account data's StreamingHistory_music files, or the extended streaming history's Streaming_History_Audio files. Pick the JSON files or the zip they came in. Plays already here are skipped."),
        SGSection(nil, @[erase]),
    ] footer:nil];
    SGStatsHero *hero = [[SGStatsHero alloc] initWithPeriod:period];
    page.homeHeader = hero;
    __weak SGModPage *weakPage = page;
    hero.periodChanged = ^(NSInteger picked) {
        UINavigationController *nav = weakPage.navigationController;
        if (!nav) return;
        NSMutableArray<UIViewController *> *stack = [nav.viewControllers mutableCopy];
        stack[stack.count - 1] = statsPage(picked);
        [nav setViewControllers:stack animated:NO];
    };
    import.action = ^{ pickExport(weakPage); };
    erase.action = ^{ confirmErase(weakPage); };
    return page;
}

UIViewController *SGListeningStatsPage(void) {
    return statsPage(0);
}
