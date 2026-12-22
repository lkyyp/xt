#import "AxsSystemMonitorDevice.h"
#import <QuartzCore/QuartzCore.h>
#import <mach/mach.h>
#import <sys/socket.h>
#import <sys/sysctl.h>
#import <net/if.h>
#import <net/if_dl.h>
#import <ifaddrs.h>
#import <stdint.h>
#import <string.h>
#import <time.h>

static NSString *const AxsSystemMonitorDeviceMissing = @"--";

typedef NSDictionary<NSString *, NSArray<NSNumber *> *> AxsSystemMonitorDeviceCounters;

typedef struct {
    uint64_t down;
    uint64_t up;
    BOOL hasDown;
    BOOL hasUp;
} AxsSystemMonitorDeviceRateDelta;

static NSString *axs_systemmonitor_deviceSysctl(const char *name) {
    char buffer[128] = {0};
    size_t size = sizeof(buffer);
    if (sysctlbyname(name, buffer, &size, NULL, 0) != 0 || !size ||
        size > sizeof(buffer) || !memchr(buffer, '\0', size) || !buffer[0]) return nil;
    return [NSString stringWithUTF8String:buffer];
}

static NSString *axs_systemmonitor_deviceUptime(NSTimeInterval uptime) {
    if (uptime < 0) return AxsSystemMonitorDeviceMissing;
    unsigned long long seconds = (unsigned long long)uptime;
    unsigned long long days = seconds / 86400, hours = seconds / 3600 % 24;
    unsigned long long minutes = seconds / 60 % 60;
    return days ? [NSString stringWithFormat:@"%llu 天 %02llu:%02llu:%02llu", days, hours, minutes, seconds % 60]
                : [NSString stringWithFormat:@"%02llu:%02llu:%02llu", hours, minutes, seconds % 60];
}

static NSString *axs_systemmonitor_deviceDisk(void) {
    NSDictionary<NSFileAttributeKey, id> *attributes =
        [NSFileManager.defaultManager attributesOfFileSystemForPath:@"/var/mobile" error:NULL];
    NSNumber *total = attributes[NSFileSystemSize], *free = attributes[NSFileSystemFreeSize];
    if (!total.unsignedLongLongValue || !free || free.unsignedLongLongValue > total.unsignedLongLongValue)
        return AxsSystemMonitorDeviceMissing;
    return [NSString stringWithFormat:@"%.1f / %.1f GB", free.doubleValue / 1e9, total.doubleValue / 1e9];
}

static BOOL axs_systemmonitor_deviceReadCPU(host_cpu_load_info_data_t *sample) {
    host_t host = mach_host_self();
    if (!MACH_PORT_VALID(host)) return NO;
    mach_msg_type_number_t count = HOST_CPU_LOAD_INFO_COUNT;
    kern_return_t status = host_statistics(host, HOST_CPU_LOAD_INFO, (host_info_t)sample, &count);
    mach_port_deallocate(mach_task_self(), host);
    return status == KERN_SUCCESS && count >= HOST_CPU_LOAD_INFO_COUNT;
}

static NSString *axs_systemmonitor_deviceCPUValue(host_cpu_load_info_data_t previous,
                                                  host_cpu_load_info_data_t current) {
    uint64_t busy = 0, total = 0;
    for (unsigned int state = 0; state < CPU_STATE_MAX; state++) {
        if (current.cpu_ticks[state] < previous.cpu_ticks[state]) return AxsSystemMonitorDeviceMissing;
        uint64_t delta = (uint64_t)current.cpu_ticks[state] - previous.cpu_ticks[state];
        total += delta;
        if (state != CPU_STATE_IDLE) busy += delta;
    }
    return total ? [NSString stringWithFormat:@"%.1f%%", 100.0 * (double)busy / (double)total]
                 : AxsSystemMonitorDeviceMissing;
}

static AxsSystemMonitorDeviceCounters *axs_systemmonitor_deviceReadInterfaces(void) {
    struct ifaddrs *list = NULL;
    if (getifaddrs(&list) != 0) return nil;
    NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *result = [NSMutableDictionary dictionary];
    for (const struct ifaddrs *entry = list; entry; entry = entry->ifa_next) {
        if (!entry->ifa_name || !entry->ifa_addr || !entry->ifa_data || entry->ifa_addr->sa_family != AF_LINK) continue;
        if (strcmp(entry->ifa_name, "en0") != 0 && strncmp(entry->ifa_name, "pdp_ip", 6) != 0) continue;
        const struct sockaddr_dl *link = (const struct sockaddr_dl *)entry->ifa_addr;
        if (!link->sdl_index) continue;
        NSString *name = [NSString stringWithUTF8String:entry->ifa_name];
        if (!name) continue;
        const struct if_data *data = (const struct if_data *)entry->ifa_data;
        NSString *key = [NSString stringWithFormat:@"%@:%u", name, (unsigned int)link->sdl_index];
        result[key] = @[@(data->ifi_ibytes), @(data->ifi_obytes)];
    }
    freeifaddrs(list);
    return result;
}

static void axs_systemmonitor_deviceRateDeltas(AxsSystemMonitorDeviceCounters *previous,
                                                AxsSystemMonitorDeviceCounters *current,
                                                AxsSystemMonitorDeviceRateDelta *wifi,
                                                AxsSystemMonitorDeviceRateDelta *cellular) {
    for (NSString *key in current) {
        NSArray<NSNumber *> *before = previous[key], *after = current[key];
        if (!before) continue;
        AxsSystemMonitorDeviceRateDelta *delta = [key hasPrefix:@"en0:"] ? wifi : cellular;
        uint64_t down = after[0].unsignedLongLongValue, previousDown = before[0].unsignedLongLongValue;
        uint64_t up = after[1].unsignedLongLongValue, previousUp = before[1].unsignedLongLongValue;
        // Check each interface and direction before summing; a wrap/reset is not traffic.
        if (down >= previousDown) { delta->down += down - previousDown; delta->hasDown = YES; }
        if (up >= previousUp) { delta->up += up - previousUp; delta->hasUp = YES; }
    }
}

static NSString *axs_systemmonitor_deviceRate(uint64_t bytes, BOOL valid, NSTimeInterval elapsed) {
    if (!valid || elapsed <= 0) return AxsSystemMonitorDeviceMissing;
    double rate = (double)bytes / elapsed;
    if (rate >= 1e9) return [NSString stringWithFormat:@"%.1f GB/s", rate / 1e9];
    if (rate >= 1e6) return [NSString stringWithFormat:@"%.1f MB/s", rate / 1e6];
    if (rate >= 1e3) return [NSString stringWithFormat:@"%.1f KB/s", rate / 1e3];
    return [NSString stringWithFormat:@"%.0f B/s", rate];
}

static NSTimeInterval axs_systemmonitor_deviceMonotonic(void) {
    struct timespec now = {0};
    return clock_gettime(CLOCK_MONOTONIC, &now) == 0 ? (double)now.tv_sec + (double)now.tv_nsec / 1e9 : 0;
}

@implementation AxsSystemMonitorDeviceCard {
    NSMutableDictionary<NSString *, UILabel *> *_axs_systemmonitor_deviceValues;
    AxsSystemMonitorDeviceCounters *_axs_systemmonitor_devicePreviousInterfaces;
    NSTimeInterval _axs_systemmonitor_devicePreviousTime;
    host_cpu_load_info_data_t _axs_systemmonitor_devicePreviousCPU;
    BOOL _axs_systemmonitor_deviceHasCPU;
    BOOL _axs_systemmonitor_deviceHasIdentity;
}

- (UILabel *)axs_systemmonitor_deviceLabel:(NSString *)text frame:(CGRect)frame font:(UIFont *)font
                                     color:(UIColor *)color {
    UILabel *label = [[UILabel alloc] initWithFrame:frame];
    label.text = text;
    label.textColor = color;
    label.font = font;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = .7;
    [self addSubview:label];
    return label;
}

- (void)axs_systemmonitor_deviceValue:(NSString *)key frame:(CGRect)frame color:(UIColor *)color {
    UILabel *label = [self axs_systemmonitor_deviceLabel:AxsSystemMonitorDeviceMissing frame:frame
        font:[UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium] color:color];
    label.textAlignment = NSTextAlignmentRight;
    _axs_systemmonitor_deviceValues[key] = label;
}

- (void)axs_systemmonitor_deviceDividerAt:(CGFloat)y {
    UIView *divider = [[UIView alloc] initWithFrame:CGRectMake(16, y, 308, .5)];
    divider.backgroundColor = UIColor.separatorColor;
    [self addSubview:divider];
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.clipsToBounds = YES;
    self.layer.cornerRadius = 23;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = .7;
    self.layer.borderColor = UIColor.separatorColor.CGColor;

    UIVisualEffectView *material = [[UIVisualEffectView alloc]
        initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
    material.frame = self.bounds;
    material.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    material.userInteractionEnabled = NO;
    [self addSubview:material];

    _axs_systemmonitor_deviceValues = [NSMutableDictionary dictionary];
    UIColor *primary = UIColor.labelColor, *secondary = UIColor.secondaryLabelColor;
    UIFont *caption = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    UIFont *rowFont = [UIFont systemFontOfSize:13];
    UILabel *header = [self axs_systemmonitor_deviceLabel:@"设备信息" frame:CGRectMake(16, 11, 308, 17)
                                                     font:caption color:secondary];
    header.accessibilityTraits |= UIAccessibilityTraitHeader;
    _axs_systemmonitor_deviceValues[@"model"] = [self axs_systemmonitor_deviceLabel:AxsSystemMonitorDeviceMissing
        frame:CGRectMake(16, 29, 308, 32) font:[UIFont systemFontOfSize:25 weight:UIFontWeightSemibold] color:primary];
    _axs_systemmonitor_deviceValues[@"identifier"] = [self axs_systemmonitor_deviceLabel:@"产品型号 · --"
        frame:CGRectMake(16, 62, 308, 18) font:rowFont color:secondary];
    [self axs_systemmonitor_deviceDividerAt:86];

    NSArray<NSString *> *titles = @[@"系统版本 · 构建号", @"芯片", @"CPU 实时频率", @"物理内存",
                                   @"磁盘可用 / 总量", @"标称存储容量", @"开机时长", @"CPU 总占用"];
    NSArray<NSString *> *keys = @[@"os", @"chip", @"frequency", @"ram", @"disk", @"capacity", @"uptime", @"cpu"];
    for (NSUInteger i = 0; i < titles.count; i++) {
        CGFloat y = 92 + i * 20;
        [self axs_systemmonitor_deviceLabel:titles[i] frame:CGRectMake(16, y, 140, 19) font:rowFont color:secondary];
        [self axs_systemmonitor_deviceValue:keys[i] frame:CGRectMake(160, y, 164, 19) color:primary];
    }
    [self axs_systemmonitor_deviceDividerAt:258];

    UILabel *rates = [self axs_systemmonitor_deviceLabel:@"实时网络速率" frame:CGRectMake(16, 269, 308, 21)
        font:[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold] color:primary];
    rates.accessibilityTraits |= UIAccessibilityTraitHeader;
    UIColor *downColor = UIColor.systemIndigoColor, *upColor = UIColor.systemPinkColor;
    UILabel *downTitle = [self axs_systemmonitor_deviceLabel:@"↓ 下载" frame:CGRectMake(107, 293, 101, 18)
                                                        font:caption color:downColor];
    UILabel *upTitle = [self axs_systemmonitor_deviceLabel:@"↑ 上传" frame:CGRectMake(223, 293, 101, 18)
                                                      font:caption color:upColor];
    downTitle.textAlignment = upTitle.textAlignment = NSTextAlignmentRight;
    [self axs_systemmonitor_deviceLabel:@"Wi-Fi" frame:CGRectMake(16, 316, 84, 20) font:rowFont color:primary];
    [self axs_systemmonitor_deviceLabel:@"蜂窝网络" frame:CGRectMake(16, 340, 84, 20) font:rowFont color:primary];
    [self axs_systemmonitor_deviceValue:@"wifiDown" frame:CGRectMake(107, 316, 101, 20) color:primary];
    [self axs_systemmonitor_deviceValue:@"wifiUp" frame:CGRectMake(223, 316, 101, 20) color:primary];
    [self axs_systemmonitor_deviceValue:@"cellDown" frame:CGRectMake(107, 340, 101, 20) color:primary];
    [self axs_systemmonitor_deviceValue:@"cellUp" frame:CGRectMake(223, 340, 101, 20) color:primary];
    [self axs_systemmonitor_deviceLabel:@"仅在此页采样 · 速率为采样间隔平均值" frame:CGRectMake(16, 364, 308, 14)
                                  font:[UIFont systemFontOfSize:10] color:secondary];
    return self;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    self.layer.borderColor = UIColor.separatorColor.CGColor;
}

- (void)axs_systemmonitor_deviceResetBaseline {
    _axs_systemmonitor_devicePreviousInterfaces = nil;
    _axs_systemmonitor_devicePreviousTime = 0;
    _axs_systemmonitor_deviceHasCPU = NO;
}

- (void)setHidden:(BOOL)hidden {
    [super setHidden:hidden];
    if (hidden) [self axs_systemmonitor_deviceResetBaseline];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) [self axs_systemmonitor_deviceResetBaseline];
}

- (void)axs_systemmonitor_deviceLoadIdentity {
    NSString *product = axs_systemmonitor_deviceSysctl("hw.machine");
    BOOL known = [product isEqualToString:@"iPhone15,2"];
    _axs_systemmonitor_deviceValues[@"model"].text = known ? @"iPhone 14 Pro" : AxsSystemMonitorDeviceMissing;
    _axs_systemmonitor_deviceValues[@"identifier"].text = [NSString stringWithFormat:@"产品型号 · %@", product ?: AxsSystemMonitorDeviceMissing];
    _axs_systemmonitor_deviceValues[@"chip"].text = known ? @"Apple A16 Bionic" : AxsSystemMonitorDeviceMissing;
    _axs_systemmonitor_deviceValues[@"os"].text = [NSString stringWithFormat:@"iOS %@ (%@)",
        UIDevice.currentDevice.systemVersion ?: AxsSystemMonitorDeviceMissing,
        axs_systemmonitor_deviceSysctl("kern.osversion") ?: AxsSystemMonitorDeviceMissing];
    uint64_t ram = NSProcessInfo.processInfo.physicalMemory;
    _axs_systemmonitor_deviceValues[@"ram"].text = ram ? [NSString stringWithFormat:@"%.2f GiB%@",
        (double)ram / 1073741824.0, known ? @" · LPDDR5" : @""] : (known ? @"-- · LPDDR5" : AxsSystemMonitorDeviceMissing);
    // Retail disk capacity and instantaneous MHz are intentionally left unavailable.
    _axs_systemmonitor_deviceHasIdentity = YES;
}

- (void)axs_systemmonitor_refreshDevice {
    if (self.hidden) return;
    if (!_axs_systemmonitor_deviceHasIdentity) [self axs_systemmonitor_deviceLoadIdentity];

    host_cpu_load_info_data_t cpu = {0};
    BOOL hasCPU = axs_systemmonitor_deviceReadCPU(&cpu);
    _axs_systemmonitor_deviceValues[@"cpu"].text = (hasCPU && _axs_systemmonitor_deviceHasCPU)
        ? axs_systemmonitor_deviceCPUValue(_axs_systemmonitor_devicePreviousCPU, cpu) : AxsSystemMonitorDeviceMissing;
    _axs_systemmonitor_deviceHasCPU = hasCPU;
    _axs_systemmonitor_devicePreviousCPU = cpu;

    AxsSystemMonitorDeviceCounters *interfaces = axs_systemmonitor_deviceReadInterfaces();
    NSTimeInterval now = axs_systemmonitor_deviceMonotonic();
    NSTimeInterval elapsed = now - _axs_systemmonitor_devicePreviousTime;
    AxsSystemMonitorDeviceRateDelta wifi = {0}, cellular = {0};
    if (elapsed > 0 && _axs_systemmonitor_devicePreviousTime > 0 && _axs_systemmonitor_devicePreviousInterfaces && interfaces)
        axs_systemmonitor_deviceRateDeltas(_axs_systemmonitor_devicePreviousInterfaces, interfaces, &wifi, &cellular);
    _axs_systemmonitor_devicePreviousInterfaces = interfaces;
    _axs_systemmonitor_devicePreviousTime = now;
    _axs_systemmonitor_deviceValues[@"wifiDown"].text = axs_systemmonitor_deviceRate(wifi.down, wifi.hasDown, elapsed);
    _axs_systemmonitor_deviceValues[@"wifiUp"].text = axs_systemmonitor_deviceRate(wifi.up, wifi.hasUp, elapsed);
    _axs_systemmonitor_deviceValues[@"cellDown"].text = axs_systemmonitor_deviceRate(cellular.down, cellular.hasDown, elapsed);
    _axs_systemmonitor_deviceValues[@"cellUp"].text = axs_systemmonitor_deviceRate(cellular.up, cellular.hasUp, elapsed);

    _axs_systemmonitor_deviceValues[@"disk"].text = axs_systemmonitor_deviceDisk();
    _axs_systemmonitor_deviceValues[@"uptime"].text = axs_systemmonitor_deviceUptime(NSProcessInfo.processInfo.systemUptime);
}
@end
