#import <UIKit/UIKit.h>

@interface AxsSystemMonitorDeviceCard : UIView
// Main thread; the page owner calls this on selection and while visible.
- (void)axs_systemmonitor_refreshDevice;
@end
