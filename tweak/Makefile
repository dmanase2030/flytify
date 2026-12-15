TARGET := iphone:clang:latest:15.0
ARCHS := arm64 arm64e
INSTALL_TARGET_PROCESSES := Spotify

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := SpotifyGlass

SpotifyGlass_FILES := $(shell find Sources -type f \( -name '*.x' -o -name '*.xm' -o -name '*.m' -o -name '*.mm' \) 2>/dev/null)
SpotifyGlass_FRAMEWORKS := Foundation UIKit CoreFoundation QuartzCore
SpotifyGlass_PRIVATE_FRAMEWORKS :=
SpotifyGlass_CFLAGS := -fobjc-arc -Wno-deprecated-declarations -Wno-unused-function -Wno-unused-variable -Wno-nullability-completeness -include UIKit/UIKit.h
SpotifyGlass_LDFLAGS := -undefined dynamic_lookup

include $(THEOS_MAKE_PATH)/tweak.mk
