# WeatherClock —— RootHide(roothide) 越狱 tweak
# 在装有 roothide/theos 的环境执行：make clean package THEOS_PACKAGE_SCHEME=roothide

ARCHS = arm64 arm64e
TARGET = iphone:clang:16.0:14.0

# 若 Theos 路径未在环境变量中指定，可在这里写死，例如：
# THEOS = /opt/theos

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = WeatherClock

WeatherClock_FILES = \
	WeatherClock/Tweak.xm \
	WeatherClock/WeatherClockView.m \
	WeatherClock/WeatherManager.m \
	WeatherClock/WeatherClockPrefs.m \
	WeatherClock/SpeedMonitor.m

WeatherClock_FRAMEWORKS = UIKit CoreLocation
# Weather 为私有框架，代码里用运行时(NSClassFromString)调用，避免编译期强链接导致链接失败
WeatherClock_CFLAGS = -fobjc-arc -Wno-unused-parameter -Wno-deprecated-declarations
WeatherClock_PRIVATE_FRAMEWORKS =
WeatherClock_CODESIGN_FLAGS = -SWeatherClock/WeatherClock.entitlements

include $(THEOS_MAKE_PATH)/tweak.mk

# 打包后把生成的 deb 复制到工程 packages/ 目录
after-package::
	@mkdir -p packages
	@cp -f $(THEOS_PACKAGE_DIR)/$(TWEAK_NAME)_*.deb packages/ 2>/dev/null || true
	@echo "==> 产物见 packages/ 目录"
