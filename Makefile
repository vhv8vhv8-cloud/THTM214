TARGET := iphone:clang:latest:14.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = THTM

THTM_FILES = Tweak.xm
THTM_FRAMEWORKS = UIKit Foundation QuartzCore CoreGraphics
THTM_CFLAGS = -fobjc-arc
THTM_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk