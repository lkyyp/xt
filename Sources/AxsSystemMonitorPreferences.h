#pragma once

#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import "AxsSystemMonitorPaths.h"

static NSString * const AxsSystemMonitorPreferencesDomain = @"com.axs.systemmonitor";
static NSString * const AxsSystemMonitorPreferencesChanged = @"com.axs.systemmonitor.preferences-changed";

static inline NSDictionary *axs_systemmonitor_readPreferences(void) {
    NSString *path = axs_systemmonitor_preferencesPath();
    NSDictionary *values = path.length > 0 ? [NSDictionary dictionaryWithContentsOfFile:path] : nil;
    if ([values isKindOfClass:[NSDictionary class]]) {
        return values;
    }
    // Compatibility fallback, not a second writable file location.
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:AxsSystemMonitorPreferencesDomain];
    [defaults synchronize];
    return [defaults persistentDomainForName:AxsSystemMonitorPreferencesDomain] ?: @{};
}

// The PreferenceBundle is the only caller allowed to write.
static inline BOOL axs_systemmonitor_writePreferences(NSDictionary<NSString *,id> *changes, NSError **error) {
    NSString *path = axs_systemmonitor_preferencesPath();
    if (changes.count == 0 || path.length == 0) {
        if (error) {
            *error = [NSError errorWithDomain:AxsSystemMonitorPreferencesDomain code:1
                                    userInfo:@{NSLocalizedDescriptionKey: @"Invalid preference path or key"}];
        }
        return NO;
    }
    NSFileManager *manager = [NSFileManager defaultManager];
    NSMutableDictionary *values;
    if ([manager fileExistsAtPath:path]) {
        NSData *existing = [NSData dataWithContentsOfFile:path options:0 error:error];
        id decoded = existing ? [NSPropertyListSerialization propertyListWithData:existing
                         options:NSPropertyListMutableContainers format:NULL error:error] : nil;
        if (![decoded isKindOfClass:[NSDictionary class]]) {
            if (error && !*error) {
                *error = [NSError errorWithDomain:AxsSystemMonitorPreferencesDomain code:2
                                        userInfo:@{NSLocalizedDescriptionKey: @"Preferences are not a dictionary"}];
            }
            return NO;
        }
        values = [decoded mutableCopy];
    } else {
        values = [axs_systemmonitor_readPreferences() mutableCopy];
    }
    // The retired weather page no longer needs these legacy settings.
    [values removeObjectsForKeys:@[@"weatherAPIKey", @"weatherCity", @"weatherLatitude", @"weatherLongitude", @"weatherGreeting", @"weatherRefreshMinutes"]];
    for (NSString *key in changes) {
        id value=changes[key];
        if (value && value!=NSNull.null) values[key]=value;
        else [values removeObjectForKey:key];
    }
    if (![manager createDirectoryAtPath:[path stringByDeletingLastPathComponent]
            withIntermediateDirectories:YES attributes:nil error:error]) {
        return NO;
    }
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:values
                         format:NSPropertyListBinaryFormat_v1_0 options:0 error:error];
    if (!data || ![data writeToFile:path options:NSDataWritingAtomic error:error]) {
        return NO;
    }
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:AxsSystemMonitorPreferencesDomain];
    // Mirror the whole snapshot so cfprefsd cannot flush stale unrelated keys.
    [defaults setPersistentDomain:values forName:AxsSystemMonitorPreferencesDomain];
    [defaults synchronize];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)AxsSystemMonitorPreferencesChanged, NULL, NULL, true);
    return YES;
}

static inline BOOL axs_systemmonitor_writePreference(NSString *key,id value,NSError **error) {
    if (!key.length) return NO;
    return axs_systemmonitor_writePreferences(@{key:value?:NSNull.null},error);
}
