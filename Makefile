DEBUG = 0
FINALPACKAGE = 1

ARCHS = arm64 arm64e

# Share the SDK and deployment targets with the PreferenceBundle.
include AxsSystemMonitorBuild.mk
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AxsSystemMonitor
AxsSystemMonitor_FILES = $(wildcard Hooks/*.xm Sources/*.m)
AxsSystemMonitor_CFLAGS = -fobjc-arc -I./Headers -I./Sources
AxsSystemMonitor_FRAMEWORKS = UIKit Foundation CoreFoundation QuartzCore
AxsSystemMonitor_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += AxsSystemMonitorPrefs
include $(THEOS_MAKE_PATH)/aggregate.mk
