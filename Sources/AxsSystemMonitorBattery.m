#import "AxsSystemMonitorBattery.h"
#import <CoreFoundation/CoreFoundation.h>
#import <dispatch/dispatch.h>
#import <mach/mach.h>
#import <sys/sysctl.h>
#import <dlfcn.h>
#import <math.h>

// The iPhoneOS SDK need not provide IOKit private headers. Resolve the
// existing read-only registry functions dynamically; denial means no data.
typedef CFMutableDictionaryRef (*AxsSystemMonitorMatch)(const char *);
typedef mach_port_t (*AxsSystemMonitorService)(mach_port_t, CFDictionaryRef);
typedef CFTypeRef (*AxsSystemMonitorProperty)(mach_port_t, CFStringRef, CFAllocatorRef, uint32_t);
typedef kern_return_t (*AxsSystemMonitorRelease)(mach_port_t);

static NSNumber *axs_systemmonitor_property(AxsSystemMonitorProperty property, mach_port_t service, CFStringRef key, double lo, double hi) {
    CFTypeRef raw=property(service,key,kCFAllocatorDefault,0);
    if (!raw) return nil;
    NSNumber *value=nil;
    if (CFGetTypeID(raw)==CFNumberGetTypeID()) {
        double n=0;
        if (CFNumberGetValue((CFNumberRef)raw,kCFNumberDoubleType,&n) && isfinite(n) && n>=lo && n<=hi) value=@(n);
    }
    CFRelease(raw);
    return value;
}

NSDictionary *axs_systemmonitor_batteryDetails(void) {
    static AxsSystemMonitorMatch match;
    static AxsSystemMonitorService service;
    static AxsSystemMonitorProperty property;
    static AxsSystemMonitorRelease release;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        void *lib=dlopen("/System/Library/Frameworks/IOKit.framework/IOKit",RTLD_LAZY|RTLD_LOCAL);
        if (!lib) return;
        match=(AxsSystemMonitorMatch)dlsym(lib,"IOServiceMatching");
        service=(AxsSystemMonitorService)dlsym(lib,"IOServiceGetMatchingService");
        property=(AxsSystemMonitorProperty)dlsym(lib,"IORegistryEntryCreateCFProperty");
        release=(AxsSystemMonitorRelease)dlsym(lib,"IOObjectRelease");
    });
    if (!match || !service || !property || !release) return @{};
    CFMutableDictionaryRef matching=match("AppleSmartBattery");
    if (!matching) return @{};
    // IOServiceGetMatchingService consumes the matching dictionary.
    mach_port_t battery=service(MACH_PORT_NULL,matching);
    if (!MACH_PORT_VALID(battery)) return @{};
    NSMutableDictionary *result=[NSMutableDictionary dictionary];
    NSNumber *design=axs_systemmonitor_property(property,battery,CFSTR("DesignCapacity"),500,20000);
    NSNumber *full=axs_systemmonitor_property(property,battery,CFSTR("AppleRawMaxCapacity"),500,20000);
    if (!full) full=axs_systemmonitor_property(property,battery,CFSTR("MaxCapacity"),500,20000);
    NSNumber *voltage=axs_systemmonitor_property(property,battery,CFSTR("Voltage"),2500,5000);
    if (voltage) result[@"volts"]=@(voltage.doubleValue/1000.0);
    if (full) result[@"capacity"]=full;
    if (design && full) {
        double pct=100.0*full.doubleValue/design.doubleValue;
        if (pct>=20 && pct<=125) result[@"healthEstimate"]=@(MIN(pct,100.0));
    }
    release(battery);
    return [result copy];
}

NSString *axs_systemmonitor_memoryTechnology(void) {
    static NSString *technology;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        char model[64]={0}; size_t size=sizeof(model);
        if (sysctlbyname("hw.machine",model,&size,NULL,0)!=0 || !size || size>sizeof(model)) return;
        model[sizeof(model)-1]='\0';
        NSString *name=[NSString stringWithUTF8String:model];
        if ([name isEqualToString:@"iPhone15,2"] || [name isEqualToString:@"iPhone15,3"]) technology=@"LPDDR5";
    });
    return technology;
}
