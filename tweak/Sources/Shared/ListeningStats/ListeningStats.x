// ListeningStats.h says what Listening stats is. This is the recording: PlayerState's observer is told
// when the track or playing changes, never the position, so a play's length is the wall-clock time it
// spent playing, and it is written down when the next track takes over.
//
// ponytail: a track on repeat one never changes the state's track, so its replays are not counted, and a
// play cut off by Spotify being killed is lost; position polling would catch both.
#import "Core/SGCore.h"
#import "Shared/Player/PlayerState.h"
#import "ListeningStats.h"
#import "SGPlayLog.h"

SGPlayLog *SGListeningLog(void) {
    static SGPlayLog *log;
    if (!log) {
        NSString *support = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
        log = [[SGPlayLog alloc] initWithPath:[support stringByAppendingPathComponent:@"Vitrine/Listening.tsv"]];
    }
    return log;
}

static NSString *stringIn(id value) {
    return [value isKindOfClass:NSString.class] ? value : nil;
}

@interface SGPlayRecorder : NSObject <SGPlayerStateObserver>
@end

@implementation SGPlayRecorder {
    SGPlay *_play;
    double _duration, _listened;
    CFAbsoluteTime _since;   // when it started playing, 0 while it is not
}

// Songs and local files; not ads, episodes or the silence between.
static BOOL isMusic(NSString *uri) {
    return [uri hasPrefix:@"spotify:track:"] || [uri hasPrefix:@"spotify:local:"];
}

// The metadata can come after the track does, so what is missing is filled in on every report.
// Every read is shape-checked first: another Spotify's track may carry metadata that is not a
// dictionary, or lack a getter this one has, and subscripting either would crash the recorder.
- (void)fill:(SPTPlayerState *)state {
    SPTPlayerTrack *track = [state respondsToSelector:@selector(track)] ? state.track : nil;
    id rawMetadata = [track respondsToSelector:@selector(metadata)] ? track.metadata : nil;
    NSDictionary *metadata = [rawMetadata isKindOfClass:NSDictionary.class] ? rawMetadata : nil;
    NSString *trackTitle = [track respondsToSelector:@selector(trackTitle)] ? stringIn(track.trackTitle) : nil;
    NSString *artistName = [track respondsToSelector:@selector(artistName)] ? stringIn(track.artistName) : nil;
    if (!_play.title.length) _play.title = trackTitle ?: stringIn(metadata[@"title"]) ?: @"";
    if (!_play.artist.length) _play.artist = stringIn(metadata[@"artist_name"]) ?: artistName ?: @"";
    if (!_play.album.length) _play.album = stringIn(metadata[@"album_title"]) ?: @"";
    if (_duration <= 0 && [state respondsToSelector:@selector(duration)]) {
        double duration = state.duration;
        if (isfinite(duration) && duration > 0) _duration = duration;
    }
}

- (void)finish {
    if (_play && _play.title.length && _play.artist.length && SGPlayCounts(_listened, _duration) && SGEnabled(SGKeyListeningStats)) {
        _play.end = (int64_t)time(NULL);
        _play.ms = (int64_t)(_listened * 1000);
        [SGListeningLog() record:_play];
    }
    _play = nil;
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (_since) _listened += now - _since;
    _since = 0;
    SPTPlayerTrack *track = [state respondsToSelector:@selector(track)] ? state.track : nil;
    NSString *uri = [track respondsToSelector:@selector(URI)] ? SGURIString(track.URI) : nil;
    if (![uri isEqualToString:_play.uri]) {
        [self finish];
        if (isMusic(uri)) {
            _play = [SGPlay new];
            _play.uri = uri;
            _duration = _listened = 0;
        }
    }
    if (!_play) return;
    [self fill:state];
    BOOL loading = [state respondsToSelector:@selector(isLoading)] && state.isLoading;
    BOOL playing = [state respondsToSelector:@selector(isPlaying)] && state.isPlaying;
    BOOL paused = [state respondsToSelector:@selector(isPaused)] && state.isPaused;
    if (playing && !paused && !loading) _since = now;
}

- (void)terminate {
    if (_since) _listened += CFAbsoluteTimeGetCurrent() - _since;
    _since = 0;
    [self finish];
}

@end

%ctor {
    static SGPlayRecorder *recorder;
    recorder = [SGPlayRecorder new];
    SGAddPlayerStateObserver(recorder);
    [NSNotificationCenter.defaultCenter addObserver:recorder selector:@selector(terminate) name:UIApplicationWillTerminateNotification object:nil];
}
