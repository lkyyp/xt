#pragma once
#import <UIKit/UIKit.h>
@interface AxsSystemMonitorCard : UIView
- (void)axs_systemmonitor_update:(NSDictionary *)snapshot battery:(float)battery dailyQuota:(double)dailyQuota cycleQuota:(double)cycleQuota;
@end
@interface AxsSystemMonitorOverlay : UIView
@property(nonatomic) CGFloat axs_systemmonitor_scale;
@property(nonatomic,strong,readonly) AxsSystemMonitorCard *axs_systemmonitor_card;
@property(nonatomic,copy) void (^axs_systemmonitor_onInteraction)(BOOL holding);
@property(nonatomic,copy) void (^axs_systemmonitor_onPageChange)(BOOL device);
- (void)axs_systemmonitor_showDevice:(BOOL)device;
- (void)axs_systemmonitor_refreshDevice;
@end
