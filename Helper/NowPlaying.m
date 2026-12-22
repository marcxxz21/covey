// Reports what macOS considers "now playing", for browsers and other apps without their own support.
//
// Apple only answers these private MediaRemote calls for its own programs, so Covey loads this library
// into /usr/bin/perl and talks to it over pipes. The approach is from
// https://github.com/ungive/mediaremote-adapter. A macOS update could end it at any time.
//
// stdout: one JSON object per line, only when something changed.  {} means nothing is playing.
// stdin:  toggle | next | previous | seek <seconds> | refresh.  Exits when stdin closes, i.e. with Covey.

#import <Foundation/Foundation.h>
#import <dlfcn.h>

typedef void (*RegisterFn)(dispatch_queue_t);
typedef void (*GetInfoFn)(dispatch_queue_t, void (^)(NSDictionary *));
typedef void (*GetPlayingFn)(dispatch_queue_t, void (^)(Boolean));
typedef void (*GetClientFn)(dispatch_queue_t, void (^)(id));
typedef Boolean (*SendFn)(int, id);
typedef void (*SeekFn)(double);

static GetInfoFn getInfo;
static GetPlayingFn getPlaying;
static GetClientFn getClient;
static NSString *lastArtwork;
static NSDictionary *lastSent;
static BOOL scheduled;

static double number(id value) {
    double d = [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : 0;
    return isfinite(d) ? d : 0;   // live streams report an infinite duration, which JSON cannot hold
}

static void print(NSDictionary *object) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:object options:0 error:nil];
    if (!data) return;
    fwrite(data.bytes, 1, data.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static void report(NSDictionary *info, BOOL playing, id client) {
    NSString *(^text)(NSString *) = ^NSString *(NSString *key) {
        id value = info[[@"kMRMediaRemoteNowPlayingInfo" stringByAppendingString:key]];
        return [value isKindOfClass:NSString.class] ? value : @"";
    };
    double (^num)(NSString *) = ^(NSString *key) {
        return number(info[[@"kMRMediaRemoteNowPlayingInfo" stringByAppendingString:key]]);
    };
    if (text(@"Title").length == 0) {
        if (lastSent.count || !lastSent) print(@{});
        lastSent = @{};
        lastArtwork = nil;
        return;
    }
    id bundle = [client respondsToSelector:@selector(bundleIdentifier)] ? [client bundleIdentifier] : nil;
    // Safari plays through a helper process; its parent is the app people know.
    if ([client respondsToSelector:NSSelectorFromString(@"parentApplicationBundleIdentifier")]) {
        NSString *parent = [client valueForKey:@"parentApplicationBundleIdentifier"];
        if ([parent isKindOfClass:NSString.class] && parent.length) bundle = parent;
    }
    NSDate *sampled = info[@"kMRMediaRemoteNowPlayingInfoTimestamp"];
    double rate = num(@"PlaybackRate");
    NSMutableDictionary *out = [@{
        @"app": bundle ?: @"", @"title": text(@"Title"), @"artist": text(@"Artist"), @"playing": @(playing),
        @"duration": @(num(@"Duration")), @"position": @(num(@"ElapsedTime")), @"rate": @(rate > 0 ? rate : 1),
        @"sampledAt": @([sampled isKindOfClass:NSDate.class] ? sampled.timeIntervalSince1970 : NSDate.date.timeIntervalSince1970),
    } mutableCopy];

    // The picture is big, so it is sent once per picture.
    NSData *art = info[@"kMRMediaRemoteNowPlayingInfoArtworkData"];
    if ([art isKindOfClass:NSData.class] && art.length) {
        NSString *key = [NSString stringWithFormat:@"%lu-%lu", (unsigned long)art.length, (unsigned long)art.hash];
        out[@"artworkID"] = key;
        if (![key isEqual:lastArtwork]) {
            lastArtwork = key;
            NSMutableDictionary *full = [out mutableCopy];
            full[@"artwork"] = [art base64EncodedStringWithOptions:0];
            lastSent = out;
            print(full);
            return;
        }
    }
    if ([out isEqual:lastSent]) return;
    lastSent = out;
    print(out);
}

static void update(void) {
    dispatch_queue_t main = dispatch_get_main_queue();
    getInfo(main, ^(NSDictionary *info) {
        getPlaying(main, ^(Boolean playing) {
            getClient(main, ^(id client) { report(info, playing, client); });
        });
    });
}

/// Changes arrive in bursts; answer once per burst.
static void scheduleUpdate(void) {
    if (scheduled) return;
    scheduled = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 100 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        scheduled = NO;
        update();
    });
}

__attribute__((visibility("default"))) void covey_now_playing(void) {
    void *lib = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW);
    RegisterFn subscribe = dlsym(lib, "MRMediaRemoteRegisterForNowPlayingNotifications");
    getInfo = dlsym(lib, "MRMediaRemoteGetNowPlayingInfo");
    getPlaying = dlsym(lib, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
    getClient = dlsym(lib, "MRMediaRemoteGetNowPlayingClient");
    SendFn send = dlsym(lib, "MRMediaRemoteSendCommand");
    SeekFn seek = dlsym(lib, "MRMediaRemoteSetElapsedTime");
    if (!lib || !subscribe || !getInfo || !getPlaying || !getClient || !send || !seek) exit(2);

    subscribe(dispatch_get_main_queue());
    for (NSString *name in @[@"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
                             @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
                             @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification"]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                                                    usingBlock:^(NSNotification *note) { scheduleUpdate(); }];
    }
    update();

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        char line[128];
        while (fgets(line, sizeof line, stdin)) {
            NSString *command = [@(line) stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            dispatch_async(dispatch_get_main_queue(), ^{
                if ([command isEqual:@"toggle"]) send(2, nil);
                else if ([command isEqual:@"next"]) send(4, nil);
                else if ([command isEqual:@"previous"]) send(5, nil);
                else if ([command hasPrefix:@"seek "]) seek([command substringFromIndex:5].doubleValue);
                scheduleUpdate();
            });
        }
        exit(0);
    });
    CFRunLoopRun();
}
