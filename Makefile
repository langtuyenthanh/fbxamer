TARGET := iphone:clang:latest:15.0
ARCHS := arm64
INSTALL_TARGET_PROCESSES = Facebook

# Sideload: không phụ thuộc CydiaSubstrate/ElleKit — tự swizzle bằng objc runtime.
LOGOS_DEFAULT_GENERATOR = internal
THEOS_PACKAGE_SCHEME ?= rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = fbxamer

fbxamer_FILES = $(shell find Sources -name '*.m' -o -name '*.c')
fbxamer_CFLAGS = -fobjc-arc -ISources -ISources/Features -ISources/UI -ISources/Vendor -Wno-deprecated-declarations -Wno-unguarded-availability-new -Wno-error
fbxamer_FRAMEWORKS = UIKit Foundation AVFoundation Photos QuartzCore Security
fbxamer_LOGOS_DEFAULT_GENERATOR = internal

include $(THEOS_MAKE_PATH)/tweak.mk
