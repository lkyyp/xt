include ../AxsSystemMonitorBuild.mk
include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = AxsSystemMonitorPrefs
AxsSystemMonitorPrefs_FILES = $(wildcard *.m)
AxsSystemMonitorPrefs_CFLAGS = -fobjc-arc -I../Sources
AxsSystemMonitorPrefs_FRAMEWORKS = UIKit Foundation CoreFoundation
AxsSystemMonitorPrefs_PRIVATE_FRAMEWORKS = Preferences
AxsSystemMonitorPrefs_INSTALL_PATH = /Library/PreferenceBundles

include $(THEOS_MAKE_PATH)/bundle.mk
