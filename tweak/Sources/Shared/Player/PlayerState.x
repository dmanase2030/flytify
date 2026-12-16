// PlayerState.h names the hooks and why they are the ones.
#import "Core/SGCore.h"
#import "PlayerState.h"
#import <os/lock.h>

NSString *SGURIString(id uri) {
    if ([uri isKindOfClass:NSString.class]) return uri;
    if ([uri isKindOfClass:NSURL.class]) return ((NSURL *)uri).absoluteString;
    return nil;
}

static NSHashTable<id<SGPlayerStateObserver>> *sg_stateObservers;
static SPTPlayerState *sg_playerState;
static NSString *sg_stateKey;
static NSString *sg_trackURI;
// Set once the now playing platform has reported; the mod's own observer on the player stands down.
static BOOL sg_platformReported = NO;

void SGAddPlayerStateObserver(id<SGPlayerStateObserver> observer) {
    if (!observer) return;
    // The table is only ever touched on the main thread, where publish() walks it; registration
    // from a feature's %ctor or a background queue hops there instead of racing the walk.
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ SGAddPlayerStateObserver(observer); });
        return;
    }
    if (!sg_stateObservers) sg_stateObservers = [NSHashTable weakObjectsHashTable];
    [sg_stateObservers addObject:observer];
}

SPTPlayerState *SGPlayerState(void) {
    return sg_playerState;
}

// What an observer is told about; the state object itself is new with every position report.
static NSString *keyOf(SPTPlayerState *state) {
    SPTPlayerOptions *options = [state respondsToSelector:@selector(options)] ? state.options : nil;
    BOOL shuffling = [options respondsToSelector:@selector(shufflingContext)] && options.shufflingContext;
    id track = [state respondsToSelector:@selector(track)] ? state.track : nil;
    id uri = [track respondsToSelector:@selector(URI)] ? [(SPTPlayerTrack *)track URI] : nil;
    return [NSString stringWithFormat:@"%@|%@|%d%d%d%d", SGURIString(uri), SGURIString(state.contextURI),
            state.isPaused, state.isPlaying, [state respondsToSelector:@selector(isLoading)] && state.isLoading, shuffling];
}

// One observer throwing must not take the rest of the walk, or Spotify, down with it: each call
// is fenced and the thrower is named in the log.
static void tellReport(id<SGPlayerStateObserver> observer, SPTPlayerState *state) {
    @try {
        if ([observer respondsToSelector:@selector(playerStateDidReport:)])
            [observer playerStateDidReport:state];
    } @catch (NSException *exception) {
        SGLog(@"player state: %@ threw in playerStateDidReport: (%@)", [observer class], exception.name);
    }
}

static void tellChange(id<SGPlayerStateObserver> observer, SPTPlayerState *state) {
    @try {
        [observer playerStateDidChange:state];
    } @catch (NSException *exception) {
        SGLog(@"player state: %@ threw in playerStateDidChange: (%@)", [observer class], exception.name);
    }
}

static void publish(SPTPlayerState *state) {
    sg_playerState = state;
    for (id<SGPlayerStateObserver> observer in sg_stateObservers.allObjects) tellReport(observer, state);
    NSString *key = keyOf(state);
    if ([key isEqualToString:sg_stateKey]) return;
    // The key moves before the change walk, so an observer that re-enters report() from its
    // callback compares against the new key and cannot re-dispatch the same change.
    sg_stateKey = key;
    id track = [state respondsToSelector:@selector(track)] ? state.track : nil;
    NSString *uri = [track respondsToSelector:@selector(URI)] ? SGURIString([(SPTPlayerTrack *)track URI]) : nil;
    if (uri != sg_trackURI && ![uri isEqualToString:sg_trackURI]) {
        sg_trackURI = uri;
        SGBreadcrumb(@"player.publish.trackChange");
    }
    for (id<SGPlayerStateObserver> observer in sg_stateObservers.allObjects) tellChange(observer, state);
}

// The shape publish() and the observers read without asking. options/isLoading stay optional, the
// way keyOf has always treated them; a state missing a core selector is another Spotify's shape
// and is dropped, said once, rather than crashing the first observer to touch it.
static BOOL shapeOK(id state) {
    for (NSString *name in @[@"track", @"contextURI", @"isPaused", @"isPlaying"]) {
        if (![state respondsToSelector:NSSelectorFromString(name)]) {
            static dispatch_once_t once;
            dispatch_once(&once, ^{
                SGLog(@"player state: %@ has no %@, reports dropped", [state class], name);
            });
            return NO;
        }
    }
    id track = [(SPTPlayerState *)state track];
    if (track && ![track respondsToSelector:@selector(URI)]) {
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            SGLog(@"player state: track %@ has no URI, reports dropped", [track class]);
        });
        return NO;
    }
    return YES;
}

static void applyReport(SPTPlayerState *state, BOOL platform) {
    if (platform) sg_platformReported = YES;
    else if (sg_platformReported) return;
    publish(state);
}

// Reports queued for the main thread coalesce to the latest: position reports arrive faster than
// a busy main thread drains them, and only the newest state is worth publishing. The platform
// flag accumulates, so a platform report superseded before it ran still stands the mod's own
// observer down.
static os_unfair_lock sg_pendingLock = OS_UNFAIR_LOCK_INIT;
static SPTPlayerState *sg_pendingState;
static BOOL sg_pendingPlatform = NO;
static BOOL sg_drainScheduled = NO;
static BOOL sg_publishing = NO;

static void drainPending(void) {
    os_unfair_lock_lock(&sg_pendingLock);
    SPTPlayerState *pending = sg_pendingState;
    BOOL pendingPlatform = sg_pendingPlatform;
    sg_pendingState = nil;
    sg_pendingPlatform = NO;
    sg_drainScheduled = NO;
    sg_publishing = pending != nil;
    os_unfair_lock_unlock(&sg_pendingLock);
    if (!pending) return;
    applyReport(pending, pendingPlatform);
    // A report that arrived while publishing queued behind it; drain that one next.
    os_unfair_lock_lock(&sg_pendingLock);
    sg_publishing = NO;
    BOOL again = sg_pendingState != nil && !sg_drainScheduled;
    if (again) sg_drainScheduled = YES;
    os_unfair_lock_unlock(&sg_pendingLock);
    if (again) dispatch_async(dispatch_get_main_queue(), ^{ drainPending(); });
}

static void report(id state, BOOL platform) {
    Class stateClass = objc_getClass("SPTPlayerState");
    if (!stateClass || ![state isKindOfClass:stateClass]) return;
    if (!shapeOK(state)) return;
    os_unfair_lock_lock(&sg_pendingLock);
    // On the main thread with nothing queued or publishing, publish now, as before. Claiming
    // sg_publishing under the lock first means a report from another thread in the meantime
    // queues behind this one instead of publishing an older state after it.
    BOOL now = NSThread.isMainThread && !sg_drainScheduled && !sg_publishing && !sg_pendingState;
    if (now) sg_publishing = YES;
    os_unfair_lock_unlock(&sg_pendingLock);
    if (now) {
        applyReport(state, platform);
        os_unfair_lock_lock(&sg_pendingLock);
        sg_publishing = NO;
        BOOL again = sg_pendingState != nil && !sg_drainScheduled;
        if (again) sg_drainScheduled = YES;
        os_unfair_lock_unlock(&sg_pendingLock);
        if (again) dispatch_async(dispatch_get_main_queue(), ^{ drainPending(); });
        return;
    }
    os_unfair_lock_lock(&sg_pendingLock);
    sg_pendingState = state;
    sg_pendingPlatform = sg_pendingPlatform || platform;
    BOOL schedule = !sg_drainScheduled;
    sg_drainScheduled = YES;
    os_unfair_lock_unlock(&sg_pendingLock);
    if (schedule) dispatch_async(dispatch_get_main_queue(), ^{ drainPending(); });
}

@interface SGPlayerObserver : NSObject
@end

@implementation SGPlayerObserver
- (void)player:(id)player stateDidChange:(id)state {
    report(state, NO);
}
@end

static SGPlayerObserver *sg_ownObserver;

%hook _TtC23NowPlaying_PlatformImpl28StatefulPlayerImplementation
- (void)player:(id)player stateDidChange:(id)state {
    %orig;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SGLog(@"player state: from %@, a %@, on the main thread %d", [player class], [state class], NSThread.isMainThread);
    });
    report(state, YES);
}
%end

// Observers are added from several threads as the app starts; the first player seen is the one
// watched, the way KaraokeSource.x takes the first player the app asks.
%hook SPTEsperantoPlayer
- (void)addPlayerObserver:(id)observer {
    %orig;
    id player = self;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            sg_ownObserver = [SGPlayerObserver new];
            [(id<SPTPlayer>)player addPlayerObserver:sg_ownObserver];
            id state = [player respondsToSelector:@selector(state)] ? [(id<SPTPlayer>)player state] : nil;
            if (state) report(state, NO);
        });
    });
}
%end

%ctor {
    %init;
    SGRequireClasses(@[@"_TtC23NowPlaying_PlatformImpl28StatefulPlayerImplementation", @"SPTEsperantoPlayer", @"SPTPlayerState"]);
}
