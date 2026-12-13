# WeatherClock —— RootHide(roothide) 越狱 tweak
# 在装有 roothide/theos 的环境执行：make clean package THEOS_PACKAGE_SCHEME=roothide

ARCHS = arm64 arm64e
TARGET = iphone:clang:16.0:16.0

include $(THEOS)/makefiles/common.mk

# ---- tweak 实例：注入 SpringBoard ----
TWEAK_NAME = WeatherClock

WeatherClock_FILES = \
	WeatherClock/Tweak.m \
	WeatherClock/WeatherClockView.m \
	WeatherClock/WCWeatherFXView.m \
	WeatherClock/WeatherManager.m \
	WeatherClock/WeatherClockPrefs.m \
	WeatherClock/SpeedMonitor.m \
	WeatherClock/BatteryInfo.m \
	WeatherClock/NowPlaying.m \
	WeatherClock/RainAlert.m \
	WeatherClock/DeviceStatus.m

WeatherClock_FRAMEWORKS = UIKit Foundation CoreFoundation QuartzCore IOKit CoreLocation SystemConfiguration
WeatherClock_LIBRARIES = sqlite3
WeatherClock_CFLAGS = -fobjc-arc -fno-exceptions -fno-rtti -Wno-unused-parameter -Wno-deprecated-declarations

# ---- preference bundle 实例：设置面板控制器二进制 ----
BUNDLE_NAME = WeatherClockPrefs
WeatherClockPrefs_FILES = WeatherClock/WeatherClockPrefListController.m WeatherClock/WCRowOrderController.m WeatherClock/WCCityListController.m WeatherClock/WCCardDragController.m
WeatherClockPrefs_INSTALL_PATH = /Library/PreferenceBundles
WeatherClockPrefs_BUNDLE_RESOURCE_FILES = Resources/SponsorQR.png
WeatherClockPrefs_FRAMEWORKS = UIKit
WeatherClockPrefs_CFLAGS = -IWeatherClock/Headers
# PSListController 由系统 Preferences 框架在运行时提供，链接期动态查找放行
WeatherClockPrefs_LDFLAGS = -undefined dynamic_lookup
WeatherClockPrefs_CODESIGN_FLAGS = -SWeatherClock/WeatherClock.entitlements

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/bundle.mk

# 打包后把生成的 deb 复制到工程 packages/ 目录
after-package::
	@mkdir -p packages
	@cp -f $(THEOS_PACKAGE_DIR)/$(TWEAK_NAME)_*.deb packages/ 2>/dev/null || true
	@echo "==> 产物见 packages/ 目录"
