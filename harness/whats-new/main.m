// The What's new sheet and the install check on the simulator, over a plain screen standing in
// for Home: WhatsNew.m and Environment.m as the tweak builds them, the notes being a CHANGELOG.md
// section build.sh wrote.
//
//   whatsnew    the What's new sheet (the default)
//   environment loads a stand-in EeveeSpotify.dylib and runs the install check (the harness's own
//               version, 1.0, is not Spotify's either), whose alert follows about 5 s in
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import "App/WhatsNew/WhatsNew.h"

// Core/SGUIMode.m, stood in for: the redesign is available and has not fallen back.
BOOL SGRedesignAvailable(void) { return YES; }
BOOL SGRedesignFellBack(void) { return NO; }
BOOL SGRedesignedUIStored(void) { return YES; }
BOOL SGRedesignedUI(void) { return YES; }
BOOL SGNativeUI(void) { return NO; }

// App/About/Signing.m, which brings the rest of the tweak with it.
void SGShowSigningFixIfPending(void) {}
// Settings/SGModPage.m, for the Mod Settings rows, which the harness does not show.
SGModRow *SGWarningRow(NSString *title, NSString *subtitle, void (^action)(void)) { return nil; }

@interface Delegate : UIResponder <UIApplicationDelegate>
@end
@implementation Delegate
@end

@interface Scene : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation Scene

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    NSArray<NSString *> *arguments = NSProcessInfo.processInfo.arguments;

    UIViewController *home = [UIViewController new];
    home.view.backgroundColor = [UIColor colorWithRed:0.12 green:0.2 blue:0.16 alpha:1];
    UILabel *label = [UILabel new];
    label.text = @"Home";
    label.textColor = UIColor.whiteColor;
    label.font = [UIFont systemFontOfSize:34 weight:UIFontWeightBold];
    label.frame = CGRectMake(20, 120, 300, 44);
    [home.view addSubview:label];
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.rootViewController = home;
    [self.window makeKeyAndVisible];

    if ([arguments containsObject:@"environment"]) {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:@"spotifyglass.environment.told"];
        NSString *eevee = [NSBundle.mainBundle pathForResource:@"EeveeSpotify" ofType:@"dylib"];
        NSLog(@"harness: EeveeSpotify.dylib %@", dlopen(eevee.UTF8String, RTLD_NOW) ? @"loaded" : @"not loaded");
        NSLog(@"harness: injected %d, Spotify %@", SGEeveeSpotifyInjected(), SGSpotifyVersion());
        SGCheckEnvironmentOnce();
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSLog(@"harness: %lu changes in the notes", (unsigned long)SGWhatsNewChanges().count);
        SGShowWhatsNew();
    });
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(Delegate.class));
    }
}
