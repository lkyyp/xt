#import "AxsSystemMonitorConfig.h"
#import "AxsSystemMonitorPreferences.h"

@interface AxsSystemMonitorConfig ()
@property (atomic, copy) NSDictionary *snapshot;
@property (nonatomic, strong) dispatch_queue_t reloadQueue;
@end

static void axs_systemmonitor_preferencesDidChange(CFNotificationCenterRef center, void *observer,
                                          CFStringRef name, const void *object, CFDictionaryRef info) {
    AxsSystemMonitorConfig *config = (__bridge AxsSystemMonitorConfig *)observer;
    dispatch_async(config.reloadQueue, ^{
        [config axs_systemmonitor_reload];
    });
}

@implementation AxsSystemMonitorConfig

+ (instancetype)axs_systemmonitor_shared {
    static AxsSystemMonitorConfig *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _reloadQueue = dispatch_queue_create("com.axs.systemmonitor.preferences", DISPATCH_QUEUE_SERIAL);
        [self axs_systemmonitor_reload];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge const void *)self, axs_systemmonitor_preferencesDidChange,
            (__bridge CFStringRef)AxsSystemMonitorPreferencesChanged, NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
        // Close the window between the first read and observer registration.
        dispatch_async(_reloadQueue, ^{ [self axs_systemmonitor_reload]; });
    }
    return self;
}

- (void)axs_systemmonitor_reload {
    self.snapshot = axs_systemmonitor_readPreferences();
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:AxsSystemMonitorPreferencesChanged object:self];
    });
}

- (id)axs_systemmonitor_valueForKey:(NSString *)key defaultValue:(id)defaultValue {
    return self.snapshot[key] ?: defaultValue;
}

- (BOOL)axs_systemmonitor_isEnabled {
    id value = [self axs_systemmonitor_valueForKey:@"enabled" defaultValue:@(NO)];
    return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : NO;
}

- (void)dealloc {
    CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            (__bridge const void *)self);
}

@end
