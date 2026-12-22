#pragma once

#import <Foundation/Foundation.h>

@interface AxsSystemMonitorConfig : NSObject
+ (instancetype)axs_systemmonitor_shared;
- (BOOL)axs_systemmonitor_isEnabled;
- (id)axs_systemmonitor_valueForKey:(NSString *)key defaultValue:(id)defaultValue;
- (void)axs_systemmonitor_reload;
@end
