#import "SGPage.h"
#import "SGPageStyle.h"
#import "Core/SGCore.h"


// Spotify's navigation controller asserts that everything on its stack is one of its own pages
// (SPNavigationController.m:645, "[viewController conformsToProtocol:@protocol(SPTPageController)]"),
// and the tab bar asks it for that page on every tab tap to log the interaction. A plain view
// controller of the mod's pushed onto that stack therefore takes the app down the next time a tab
// is pressed, from wherever it was left. The pages below answer the protocol's two questions
// instead and are registered as conforming at load; if the protocol is gone they are presented
// rather than pushed, so a rename in some later Spotify costs the push, not the app.
static BOOL sg_pagesConform;

@implementation SGPage

// Inset grouped cards on black, the way Settings draws them, a hairline between the rows of a card.
- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    // Opaque under the table too, so a push/pop never ghosts the page beneath through a
    // clear view; a chosen background draws its own opaque view over this.
    self.view.backgroundColor = UIColor.blackColor;
    self.tableView.backgroundColor = SGPageBackground();
    self.tableView.separatorColor = SGLineColor();
    self.tableView.sectionHeaderTopPadding = 0;
    // Mockup nav: sticky blur bar, pink back, 16pt bold centered title. Item-scoped
    // appearances so Spotify's own pages keep their bar; tint restored on disappear.
    UINavigationBarAppearance *bar = [UINavigationBarAppearance new];
    [bar configureWithDefaultBackground];
    bar.backgroundColor = [UIColor colorWithWhite:0 alpha:0.72];
    bar.backgroundEffect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
    bar.shadowColor = UIColor.clearColor;
    bar.titleTextAttributes = @{NSFontAttributeName: [UIFont systemFontOfSize:16 weight:UIFontWeightBold],
                                NSForegroundColorAttributeName: UIColor.whiteColor};
    self.navigationItem.standardAppearance = bar;
    self.navigationItem.scrollEdgeAppearance = bar;
    self.navigationItem.compactAppearance = bar;
    self.navigationItem.backButtonDisplayMode = UINavigationItemBackButtonDisplayModeGeneric;
}

static UIColor *sg_savedBarTint;
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.view.backgroundColor = UIColor.blackColor;
    self.tableView.backgroundColor = SGPageBackground();
    if (!sg_savedBarTint) sg_savedBarTint = self.navigationController.navigationBar.tintColor ?: UIColor.whiteColor;
    self.navigationController.navigationBar.tintColor = SGPink();
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if (self.isMovingFromParentViewController || self.isBeingDismissed)
        self.navigationController.navigationBar.tintColor = sg_savedBarTint;
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (![previous.preferredContentSizeCategory isEqualToString:self.traitCollection.preferredContentSizeCategory])
        [self.tableView reloadData];
}

- (NSString *)spt_pageIdentifier {
    return @"spotifyglass";
}

- (NSURL *)spt_pageURI {
    return [NSURL URLWithString:@"spotify:internal:spotifyglass"];
}

@end

void SGRegisterPages(void) {
    // Swift's own name for the protocol, which is what the runtime registers it under.
    Protocol *page = objc_getProtocol("_TtP19Tome_PageAttributes17SPTPageController_") ?: objc_getProtocol("SPTPageController");
    sg_pagesConform = page && class_addProtocol(SGPage.class, page);
    if (!sg_pagesConform) SGLog(@"SPTPageController not found, the mod's pages are presented instead of pushed");
}

void SGShowPage(UIViewController *owner, UIViewController *page) {
    if (owner.navigationController && sg_pagesConform) [owner.navigationController pushViewController:page animated:YES];
    else {
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:page];
        SGPresentDark(nav);
        [owner presentViewController:nav animated:YES completion:nil];
    }
}
