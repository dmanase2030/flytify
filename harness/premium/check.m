// Checks Spoof Premium's rewrite (Shared/AdBlock/Premium.m) against a bootstrap and a customize body
// built the way Spotify builds them, with no Spotify and no phone: the protobuf walker and the rules
// are the production ones. Run harness/premium/build.sh on macOS.
#import <Foundation/Foundation.h>
#include <stdio.h>
#import "Shared/AdBlock/Protobuf.h"
#import "Shared/AdBlock/AdBlock.h"

static int failures, checks;

static void expect(BOOL condition, NSString *what) {
    checks++;
    if (condition) return;
    failures++;
    fprintf(stderr, "FAIL %s\n", what.UTF8String);
}

#pragma mark - building Spotify's messages

static NSData *boolValue(BOOL on) {
    return on ? SGPBSerialize(@[SGPBVarint(1, 1)]) : [NSData data];
}

// AccountAttribute: 2 a bool, 4 a string.
static NSData *attribute(id value) {
    SGPBField *field = [value isKindOfClass:NSString.class] ? SGPBString(4, value) : SGPBVarint(2, [value boolValue]);
    return SGPBSerialize(@[field]);
}

// A map entry: 1 the key, 2 the attribute.
static NSData *entry(NSString *key, id value) {
    return SGPBSerialize(@[SGPBString(1, key), SGPBBytes(2, attribute(value))]);
}

// An AssignedValue: 1 { 1 scope, 2 name }, and one of 3 bool, 4 int, 5 enum.
static NSData *assigned(NSString *scope, NSString *name, uint32_t kind, id value) {
    NSData *identifier = SGPBSerialize(@[SGPBString(1, scope), SGPBString(2, name)]);
    SGPBField *carried;
    switch (kind) {
        case 3: carried = SGPBBytes(3, boolValue([value boolValue])); break;
        case 4: carried = SGPBBytes(4, SGPBSerialize(@[SGPBVarint(1, [value unsignedLongLongValue])])); break;
        default: carried = SGPBBytes(5, SGPBSerialize(@[SGPBString(1, value)])); break;
    }
    return SGPBSerialize(@[SGPBBytes(1, identifier), carried]);
}

static NSData *ucsResponse(NSArray<NSData *> *values, NSArray<NSData *> *entries) {
    NSMutableArray<SGPBField *> *configuration = [NSMutableArray array];
    for (NSData *value in values) [configuration addObject:SGPBBytes(3, value)];
    NSData *resolve = SGPBSerialize(@[SGPBBytes(1, SGPBSerialize(configuration))]);
    NSMutableArray<SGPBField *> *attributes = [NSMutableArray array];
    for (NSData *item in entries) [attributes addObject:SGPBBytes(1, item)];
    return SGPBSerialize(@[SGPBBytes(1, resolve), SGPBBytes(3, SGPBSerialize(attributes))]);
}

// 2 { 1 { 1 { 1 UcsResponse } } }
static NSData *bootstrap(NSData *ucs) {
    NSData *message = SGPBSerialize(@[SGPBBytes(1, ucs)]);
    NSData *oneMore = SGPBSerialize(@[SGPBBytes(1, message)]);
    return SGPBSerialize(@[SGPBBytes(2, SGPBSerialize(@[SGPBBytes(1, oneMore)]))]);
}

// 1 UcsResponse
static NSData *customize(NSData *ucs) {
    return SGPBSerialize(@[SGPBBytes(1, ucs)]);
}

#pragma mark - reading it back

static NSData *inside(NSData *message, uint32_t number) {
    if (!message.length) return nil;
    SGPBField *field = SGPBFirst(SGPBParse(message), number);
    return field.wire == 2 ? field.payload : nil;
}

// The account's attributes as key -> a string or an NSNumber, out of a UcsResponse.
static NSDictionary<NSString *, id> *attributesIn(NSData *ucs) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    NSData *attributes = inside(ucs, 3);
    if (!attributes.length) return out;
    for (SGPBField *field in SGPBParse(attributes)) {
        if (field.number != 1 || field.wire != 2) continue;
        NSArray<SGPBField *> *item = SGPBParse(field.payload);
        NSString *key = SGPBText(SGPBFirst(item, 1));
        SGPBField *attributeField = SGPBFirst(item, 2);
        if (!key || !attributeField) continue;
        NSArray<SGPBField *> *carried = SGPBParse(attributeField.payload);
        SGPBField *value = SGPBFirst(carried, 4);
        if (value) out[key] = SGPBText(value) ?: @"";
        else if ((value = SGPBFirst(carried, 2))) out[key] = @(value.varint != 0);
        else out[key] = [NSNull null];
    }
    return out;
}

// The assigned values as "scope.name" -> "true"/"false"/an int/a word, out of a UcsResponse.
static NSDictionary<NSString *, NSString *> *valuesIn(NSData *ucs) {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    NSData *configuration = inside(inside(ucs, 1), 1);
    if (!configuration.length) return out;
    for (SGPBField *field in SGPBParse(configuration)) {
        if (field.number != 3 || field.wire != 2) continue;
        NSArray<SGPBField *> *value = SGPBParse(field.payload);
        NSData *identifier = SGPBFirst(value, 1).payload;
        if (!identifier.length) continue;
        NSArray<SGPBField *> *parts = SGPBParse(identifier);
        NSString *key = [NSString stringWithFormat:@"%@.%@", SGPBText(SGPBFirst(parts, 1)) ?: @"", SGPBText(SGPBFirst(parts, 2)) ?: @""];
        SGPBField *carried;
        if ((carried = SGPBFirst(value, 3))) out[key] = SGPBFirst(SGPBParse(carried.payload), 1).varint ? @"true" : @"false";
        else if ((carried = SGPBFirst(value, 4))) out[key] = @(SGPBFirst(SGPBParse(carried.payload), 1).varint).stringValue;
        else if ((carried = SGPBFirst(value, 5))) out[key] = SGPBText(SGPBFirst(SGPBParse(carried.payload), 1)) ?: @"";
        else out[key] = @"(empty)";
    }
    return out;
}

static NSDictionary *bootstrapAttributes(NSData *body) { return attributesIn(inside(inside(inside(body, 2), 1), 1)); }
static NSDictionary *bootstrapValues(NSData *body) { return valuesIn(inside(inside(inside(body, 2), 1), 1)); }
static NSDictionary *customizeAttributes(NSData *body) { return attributesIn(inside(body, 1)); }

#pragma mark - the account under test

static NSData *freeAccount(void) {
    return ucsResponse(@[
        assigned(@"ios-feature-queue", @"shuffle", 3, @YES),
        assigned(@"", @"enable_common_capping", 3, @YES),
        assigned(@"", @"pick_and_shuffle_timecap", 4, @(600)),
        assigned(@"", @"playback_timeout_action", 5, @"LogOut"),
        assigned(@"", @"ads", 3, @YES),
        assigned(@"", @"enable_audio_ads", 3, @YES),
        assigned(@"", @"on_demand_playback", 3, @YES),
        assigned(@"core-ads", @"enable_state_fetch_system", 3, @YES),
        assigned(@"ios-feature-settings", @"crossfade_enabled", 3, @NO),
        assigned(@"ios-feature-settings", @"some_other_switch", 3, @YES),
    ], @[
        entry(@"type", @"free"),
        entry(@"name", @"Spotify Free"),
        entry(@"catalogue", @"free"),
        entry(@"on-demand", @NO),
        entry(@"ads", @YES),
        entry(@"player-license", @"free"),
        entry(@"streaming-rules", @"capped"),
        entry(@"smart-shuffle", @YES),
        entry(@"is-premium-eligible-v3", @YES),
        entry(@"keep-me", @"untouched"),
    ]);
}

#pragma mark - the checks

static void checkAttributes(void) {
    expect([bootstrapAttributes(bootstrap(freeAccount()))[@"type"] isEqual:@"free"], @"the account under test starts free");

    NSData *patched = SGPatchBootstrap(bootstrap(freeAccount()));
    expect(patched.length > 0, @"the bootstrap is rewritten, not refused");
    NSDictionary *after = bootstrapAttributes(patched);

    expect([after[@"type"] isEqual:@"premium"], @"type becomes premium");
    expect([after[@"catalogue"] isEqual:@"premium"], @"catalogue becomes premium");
    expect([after[@"name"] isEqual:@"Spotify Premium"], @"the account is named Spotify Premium");
    expect([after[@"financial-product"] isEqual:@"pr:premium,tc:0"], @"financial-product is a Premium one");
    expect([after[@"player-license"] isEqual:@"premium"], @"player-license becomes premium");
    expect([after[@"player-license-v2"] isEqual:@"premium"], @"player-license-v2 becomes premium");
    expect([after[@"streaming-rules"] isEqual:@""], @"streaming-rules is emptied");
    expect([after[@"on-demand"] isEqual:@YES], @"on-demand is on: any song can be started");
    expect([after[@"unrestricted"] isEqual:@YES], @"the account is unrestricted");
    expect([after[@"shuffle-eligible"] isEqual:@YES], @"shuffle is eligible");
    expect([after[@"ads"] isEqual:@NO], @"ads are off");
    expect([after[@"ab-ad-player-targeting"] isEqual:@"0"], @"ad player targeting is off");
    expect([after[@"restrict-advertising-id-transmission"] isEqual:@YES], @"advertising id transmission is restricted");
    expect([after[@"can_use_superbird"] isEqual:@YES], @"superbird is allowed");
    expect([after[@"product-expiry"] length] > 10, @"product-expiry is a date");
    expect([after[@"subscription-enddate"] length] > 10, @"subscription-enddate is a date");
    expect(after[@"smart-shuffle"] == nil, @"smart-shuffle is stripped");
    expect(after[@"is-premium-eligible-v3"] == nil, @"is-premium-eligible-vN is stripped");
    expect([after[@"keep-me"] isEqual:@"untouched"], @"an attribute the rules do not name is left alone");
    expect(after[@"offline"] == nil, @"offline is not claimed: the server still decides downloads");
    expect(after[@"high-bitrate"] == nil, @"high-bitrate is not claimed: the server still decides quality");
}

static void checkValues(void) {
    expect([bootstrapValues(bootstrap(freeAccount()))[@"ios-feature-queue.shuffle"] isEqual:@"true"], @"the queue's own values are read");

    NSDictionary *after = bootstrapValues(SGPatchBootstrap(bootstrap(freeAccount())));

    expect(after[@"ios-feature-queue.shuffle"] == nil, @"a scope-wide removal takes ios-feature-queue with it");
    expect(after[@"enable_common_capping"] == nil, @"capping is removed");
    expect(after[@"pick_and_shuffle_timecap"] == nil, @"the pick and shuffle time cap is removed");
    expect([after[@"playback_timeout_action"] isEqual:@"Nothing"], @"a timed-out playback does nothing instead of logging out");
    expect([after[@"ads"] isEqual:@"false"], @"the ads flag is set false");
    expect([after[@"enable_audio_ads"] isEqual:@"false"], @"audio ads are set false");
    expect([after[@"on_demand_playback"] isEqual:@"true"], @"on-demand playback is set true");
    expect([after[@"core-ads.enable_state_fetch_system"] isEqual:@"false"], @"the core stops fetching ad state");
    expect([after[@"ios-feature-settings.crossfade_enabled"] isEqual:@"true"], @"crossfade is forced on");
    expect([after[@"ios-feature-settings.automix_enabled"] isEqual:@"true"], @"automix is forced on, though the server left it out");
    expect([after[@"core-playback-setup.crossfade_enabled"] isEqual:@"true"], @"the player core's crossfade is forced on");
    expect([after[@"core-automix.automix_enabled"] isEqual:@"true"], @"the player core's automix is forced on");
    expect([after[@"ios-feature-settings.some_other_switch"] isEqual:@"true"], @"a value no rule names is left alone");
}

static void checkCustomize(void) {
    expect([customizeAttributes(customize(freeAccount()))[@"type"] isEqual:@"free"], @"the customize body starts free");

    NSData *patched = SGPatchCustomize(customize(freeAccount()));
    expect(patched.length > 0, @"the customize body is rewritten");
    NSDictionary *after = customizeAttributes(patched);
    expect([after[@"type"] isEqual:@"premium"], @"customize's type becomes premium");
    expect([after[@"on-demand"] isEqual:@YES], @"customize's on-demand is on");
}

static void checkRefusals(void) {
    NSData *garbage = [@"not a protobuf message" dataUsingEncoding:NSUTF8StringEncoding];
    expect(SGPatchBootstrap(garbage) == nil, @"a body that is not a message is refused, so it passes through");
    expect(SGPatchCustomize(garbage) == nil, @"a customize body that is not a message is refused");
    expect(SGPatchBootstrap([NSData data]) == nil, @"an empty body is refused");

    // A bootstrap whose response is empty is still the shape the rewrite knows.
    NSData *empty = SGPBSerialize(@[SGPBBytes(2, SGPBSerialize(@[SGPBBytes(1, SGPBSerialize(@[SGPBBytes(1, [NSData data])]))]))]);
    NSData *patched = SGPatchBootstrap(empty);
    expect(patched.length > 0, @"an empty response is still a message");
    expect([bootstrapAttributes(patched)[@"type"] isEqual:@"premium"], @"an empty account becomes Premium");
}

int main(void) {
    @autoreleasepool {
        checkAttributes();
        checkValues();
        checkCustomize();
        checkRefusals();
        printf("%d checks, %d failed\n", checks, failures);
    }
    return failures ? 1 : 0;
}
