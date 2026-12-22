#import "AxsSystemMonitorStats.h"
#import "AxsSystemMonitorBattery.h"
#import <mach/mach.h>
#import <sys/sysctl.h>
#import <sys/socket.h>
#import <sys/time.h>
#import <net/if.h>
#import <net/if_dl.h>
#import <ifaddrs.h>
#import <math.h>
#import <stdint.h>
#import <string.h>
#import <errno.h>
#import <stddef.h>
#import "AxsSystemMonitorPaths.h"

static NSString *axs_systemmonitor_statePath(void) {
    // Runtime data belongs to the mobile user, NOT the package or preferences.
    return @"/var/mobile/Library/Application Support/AxsSystemMonitor/state-v1.plist";
}
static uint64_t axs_systemmonitor_number(id value) {
    if (![value isKindOfClass:NSNumber.class]) return 0;
    double d = [value doubleValue];
    return isfinite(d) && d >= 0 && d < 1e18 ? [value unsignedLongLongValue] : 0;
}
static NSArray *axs_systemmonitor_zero(void) { return @[@0,@0,@0,@0]; }
static NSArray *axs_systemmonitor_vector(id x) {
    if (![x isKindOfClass:NSArray.class] || [x count] != 4) return axs_systemmonitor_zero();
    return @[@(axs_systemmonitor_number(x[0])), @(axs_systemmonitor_number(x[1])), @(axs_systemmonitor_number(x[2])), @(axs_systemmonitor_number(x[3]))];
}
static NSArray *axs_systemmonitor_add(id x, id y) {
    NSArray *a = axs_systemmonitor_vector(x), *b = axs_systemmonitor_vector(y);
    NSMutableArray *r = [NSMutableArray array];
    for (NSUInteger i=0;i<4;i++) [r addObject:@(axs_systemmonitor_number(a[i])+axs_systemmonitor_number(b[i]))];
    return [r copy];
}
static NSString *axs_systemmonitor_boot(void) {
    struct timeval t = {0}; size_t n=sizeof(t);
    if (sysctlbyname("kern.boottime", &t, &n, NULL, 0) != 0 || n != sizeof(t)) return nil;
    return [NSString stringWithFormat:@"%lld:%d", (long long)t.tv_sec, (int)t.tv_usec];
}
// Public Darwin interface API. Only AF_LINK entries carry interface counters.
// en0 Wi-Fi, pdp_ip* cellular; excludes virtual interfaces.
static NSDictionary *axs_systemmonitor_interfaces(void) {
    struct ifaddrs *list=NULL;
    if (getifaddrs(&list)!=0) return nil;
    NSMutableDictionary *result=[NSMutableDictionary dictionary];
    for (struct ifaddrs *ifa=list; ifa; ifa=ifa->ifa_next) {
        if (!ifa->ifa_addr || ifa->ifa_addr->sa_family!=AF_LINK || !ifa->ifa_data || !ifa->ifa_name) continue;
        if (strcmp(ifa->ifa_name,"en0")!=0 && strncmp(ifa->ifa_name,"pdp_ip",6)!=0) continue;
        unsigned int index=if_nametoindex(ifa->ifa_name);
        if (!index) continue;
        NSString *name=[NSString stringWithUTF8String:ifa->ifa_name];
        if (!name) continue;
        const struct if_data *stats=(const struct if_data *)ifa->ifa_data;
        // Separate baseline namespace from the former routing MIB implementation.
        NSString *key=[NSString stringWithFormat:@"%@:%u:ifa",name,index];
        result[key]=@[@((uint64_t)stats->ifi_ibytes),@((uint64_t)stats->ifi_obytes)];
    }
    freeifaddrs(list);
    return [result copy];
}
static NSDictionary *axs_systemmonitor_memory(void) {
    vm_statistics64_data_t vm={0}; mach_msg_type_number_t count=HOST_VM_INFO64_COUNT;
    host_t host=mach_host_self();
    kern_return_t status=host_statistics64(host, HOST_VM_INFO64,(host_info64_t)&vm,&count);
    vm_size_t page=0; kern_return_t pageStatus=host_page_size(host,&page);
    mach_port_deallocate(mach_task_self(),host);
    NSMutableDictionary *r=[@{@"physical":@([NSProcessInfo processInfo].physicalMemory)} mutableCopy];
    if (status==KERN_SUCCESS && pageStatus==KERN_SUCCESS) {
        r[@"free"]=@((uint64_t)vm.free_count*page);
        r[@"inactive"]=@((uint64_t)vm.inactive_count*page);
        r[@"active"]=@((uint64_t)vm.active_count*page);
        r[@"wired"]=@((uint64_t)vm.wire_count*page);
    }
    return r;
}
@interface AxsSystemMonitorStats ()
@property(nonatomic,strong) NSMutableDictionary *axs_systemmonitor_hours;
@property(nonatomic,strong) NSMutableDictionary *axs_systemmonitor_days;
@property(nonatomic,copy) NSDictionary *axs_systemmonitor_baseline;
@property(nonatomic,copy) NSString *axs_systemmonitor_bootID;
@property(nonatomic) NSTimeInterval axs_systemmonitor_previousTime;
@end
@implementation AxsSystemMonitorStats
- (instancetype)init {
    if ((self=[super init])) {
        NSDictionary *d=[NSDictionary dictionaryWithContentsOfFile:axs_systemmonitor_statePath()];
        BOOL valid=[d[@"version"] isEqual:@1];
        _axs_systemmonitor_hours=valid && [d[@"hours"] isKindOfClass:NSDictionary.class] ? [d[@"hours"] mutableCopy] : [NSMutableDictionary dictionary];
        _axs_systemmonitor_days=valid && [d[@"days"] isKindOfClass:NSDictionary.class] ? [d[@"days"] mutableCopy] : [NSMutableDictionary dictionary];
        _axs_systemmonitor_baseline=valid && [d[@"baseline"] isKindOfClass:NSDictionary.class] ? d[@"baseline"] : nil;
        _axs_systemmonitor_bootID=valid && [d[@"boot"] isKindOfClass:NSString.class] ? d[@"boot"] : nil;
        _axs_systemmonitor_previousTime=valid && [d[@"time"] isKindOfClass:NSNumber.class] ? [d[@"time"] doubleValue] : 0;
    }
    return self;
}
- (BOOL)axs_systemmonitor_save {
    NSString *path=axs_systemmonitor_statePath();
    NSError *error=nil;
    if (![[NSFileManager defaultManager] createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:&error]) return NO;
    NSDictionary *d=@{@"version":@1,@"hours":self.axs_systemmonitor_hours,@"days":self.axs_systemmonitor_days,
                      @"baseline":self.axs_systemmonitor_baseline?:@{},@"boot":self.axs_systemmonitor_bootID?:@"",@"time":@(self.axs_systemmonitor_previousTime)};
    NSData *data=[NSPropertyListSerialization dataWithPropertyList:d format:NSPropertyListBinaryFormat_v1_0 options:0 error:&error];
    return data && [data writeToFile:path options:NSDataWritingAtomic error:&error];
}
- (void)axs_systemmonitor_resetBaseline {
    self.axs_systemmonitor_baseline=nil; self.axs_systemmonitor_previousTime=0;
    [self axs_systemmonitor_save];
}
- (NSDictionary *)axs_systemmonitor_sample {
    NSDate *date=[NSDate date]; NSTimeInterval now=date.timeIntervalSince1970;
    long long hour=(long long)floor(now/3600);
    NSDateFormatter *f=[NSDateFormatter new]; f.locale=[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    f.calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian]; f.timeZone=[NSTimeZone localTimeZone]; f.dateFormat=@"yyyy-MM-dd";
    NSString *day=[f stringFromDate:date], *month=[day substringToIndex:7];
    NSString *hourKey=[NSString stringWithFormat:@"%lld",hour];
    NSDictionary *current=axs_systemmonitor_interfaces(); NSString *boot=axs_systemmonitor_boot();
    uint64_t bytes[4]={0}; BOOL sampled=NO;
    double gap=now-self.axs_systemmonitor_previousTime;
    if (current && boot && [boot isEqualToString:self.axs_systemmonitor_bootID] && gap>0 && gap<=300 && self.axs_systemmonitor_baseline.count) {
        for (NSString *key in current) {
            NSArray *a=current[key]; id old=self.axs_systemmonitor_baseline[key];
            if (![old isKindOfClass:NSArray.class] || [old count]!=2) continue;
            uint64_t in=axs_systemmonitor_number(a[0]), out=axs_systemmonitor_number(a[1]);
            uint64_t prevIn=axs_systemmonitor_number(old[0]), prevOut=axs_systemmonitor_number(old[1]);
            if (in<prevIn || out<prevOut) continue; // reset/wrap; no fabricated spike
            int offset=[key hasPrefix:@"pdp_ip"]?0:2;
            bytes[offset]+=in-prevIn; bytes[offset+1]+=out-prevOut; sampled=YES;
        }
    }
    if (sampled) {
        NSArray *delta=@[@(bytes[0]),@(bytes[1]),@(bytes[2]),@(bytes[3])];
        self.axs_systemmonitor_hours[hourKey]=axs_systemmonitor_add(self.axs_systemmonitor_hours[hourKey],delta);
        self.axs_systemmonitor_days[day]=axs_systemmonitor_add(self.axs_systemmonitor_days[day],delta);
    }
    self.axs_systemmonitor_baseline=current; self.axs_systemmonitor_bootID=boot; self.axs_systemmonitor_previousTime=now;
    for (NSString *key in self.axs_systemmonitor_hours.allKeys) if (key.longLongValue<hour-47 || key.longLongValue>hour) [self.axs_systemmonitor_hours removeObjectForKey:key];
    NSString *cut=[f stringFromDate:[date dateByAddingTimeInterval:-62*86400]];
    for (NSString *key in self.axs_systemmonitor_days.allKeys) if ([key compare:cut]==NSOrderedAscending || [key compare:day]==NSOrderedDescending) [self.axs_systemmonitor_days removeObjectForKey:key];
    NSArray *cycle=axs_systemmonitor_zero();
    for (NSString *key in self.axs_systemmonitor_days) if ([key hasPrefix:month]) cycle=axs_systemmonitor_add(cycle,self.axs_systemmonitor_days[key]);
    NSMutableArray *history=[NSMutableArray array];
    for (long long h=hour-23;h<=hour;h++) {
        id v=self.axs_systemmonitor_hours[[NSString stringWithFormat:@"%lld",h]];
        [history addObject:v?axs_systemmonitor_vector(v):NSNull.null];
    }
    BOOL saved=[self axs_systemmonitor_save];
    NSDictionary *disk=[[NSFileManager defaultManager] attributesOfFileSystemForPath:@"/var/mobile" error:NULL];
    return @{@"today":axs_systemmonitor_vector(self.axs_systemmonitor_days[day]),@"cycle":cycle,@"history":history,
             @"memory":axs_systemmonitor_memory(),@"disk":disk?:@{},@"date":date,@"sampled":@(sampled),@"saved":@(saved),
             @"battery":axs_systemmonitor_batteryDetails(),@"memoryTechnology":axs_systemmonitor_memoryTechnology()?:@"--"};
}
@end
