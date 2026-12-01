# AntForestFloatLog · SpringBoard tweak (Theos / rootless)
# 编译：make  安装：make install（会自动 respring SpringBoard）

TARGET := iphone:clang:latest:15.0
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AntForestFloatLog

AntForestFloatLog_FILES = Tweak.xm AFLogFloatView.m
AntForestFloatLog_CFLAGS = -fobjc-arc
AntForestFloatLog_FRAMEWORKS = UIKit Foundation

# 只注入 SpringBoard，避免注入到所有 App 造成冲突
AntForestFloatLog_FILTERS = com.apple.springboard

include $(THEOS_MAKE_PATH)/tweak.mk
