#pragma once
#import <Foundation/Foundation.h>

// Owned by one serial worker queue; immutable snapshots cross to the UI.
@interface AxsSystemMonitorStats : NSObject
- (NSDictionary *)axs_systemmonitor_sample;
- (void)axs_systemmonitor_resetBaseline;
@end
