// Spoof Premium on the client's side: the product state the app reads before the server's answer is in,
// and the on-demand gate on the player. The rewrite in Premium.m is what makes the account Premium; these
// are what stop a screen drawn in the first second, or a class that asks on its own, from showing Free.
//
// Every hook answers only while SGFakePremiumOn() and hands back Spotify's own answer otherwise, so the
// switch turned off is stock Spotify from the next launch. A class a release renames is logged by
// SGRequireClasses and its hooks stay inactive; the rewrite carries on without them.
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import "Core/SGCore.h"
#import "AdBlock.h"

@interface SPTPremiumService : NSObject
@end
@interface SPTPlayerService : NSObject
@end
@interface SPTAppRemoteUserCapabilities : NSObject
@end
@interface SPTCoreProductState : NSObject
@end

%group SpoofPremium

%hook SPTPremiumService
- (BOOL)isPremium { return SGFakePremiumOn() ? YES : %orig; }
%end

%hook SPTPlayerService
- (BOOL)isPremiumUser { return SGFakePremiumOn() ? YES : %orig; }
%end

%hook SPTAppRemoteUserCapabilities
- (BOOL)canPlayOnDemand { return SGFakePremiumOn() ? YES : %orig; }
%end

// The core's product state, the one AutoMix reads its type from.
%hook SPTCoreProductState
- (BOOL)isPremium { return SGFakePremiumOn() ? YES : %orig; }
%end

%end

%ctor {
    if (!SGFakePremiumOn()) return;
    %init(SpoofPremium);
    SGRequireClasses(@[@"SPTPremiumService", @"SPTPlayerService", @"SPTAppRemoteUserCapabilities", @"SPTCoreProductState"]);
}
