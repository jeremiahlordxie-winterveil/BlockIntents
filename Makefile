# ---------------------------------------------------------------------------
#  Makefile — BlockIntents
#
#  Builds BlockIntents.dylib, a LiveContainer-injectable tweak that hides the
#  `com.apple.developer.siri` entitlement from WeChat to avoid a launch crash.
#
#  Requires Xcode / Command Line Tools with an iOS SDK (macOS host).
#  Usage:
#      make            # builds BlockIntents.dylib (arm64)
#      make ARCHS=arm64
#      make clean      # removes build artifacts
# ---------------------------------------------------------------------------

# ---- Toolchain --------------------------------------------------------------
CC   ?= $(shell xcrun --find clang)
SDK  ?= $(shell xcrun --sdk iphoneos --show-sdk-path)

# Target architectures. arm64 covers all modern iPhones run by LiveContainer.
# arm64e (A12+) requires the special arm64e toolchain; add it only if the
# workflow runner supports it.
ARCHS ?= arm64

# Minimum iOS deployment target. Kept low so the tweak loads on most devices.
IPHONEOS_DEPLOYMENT_TARGET ?= 13.0

# ---- Output -----------------------------------------------------------------
TARGET    = BlockIntents.dylib
BUILD_DIR = build

OBJ_DIR   = $(BUILD_DIR)/objs
objs      = $(OBJ_DIR)/fishhook/fishhook.o $(OBJ_DIR)/BlockIntents.o

ARCH_FLAGS = $(foreach arch,$(ARCHS),-arch $(arch))

CFLAGS  = -O2 -Wall -Wextra -Wno-unused-parameter \
          -fobjc-arc \
          -fembed-bitcode \
          -fvisibility=hidden \
          -miphoneos-version-min=$(IPHONEOS_DEPLOYMENT_TARGET) \
          -isysroot $(SDK)

CFLAGS  += $(ARCH_FLAGS)

LDFLAGS  = $(ARCH_FLAGS)
LDFLAGS += -isysroot $(SDK)
LDFLAGS += -dynamiclib -install_name @rpath/$(TARGET)
LDFLAGS += -framework Security -framework CoreFoundation -framework Foundation
LDFLAGS += -dead_strip -lc++

.PHONY: all clean

all: $(BUILD_DIR)/$(TARGET)

$(OBJ_DIR)/fishhook/%.o: fishhook/%.c
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -c $< -o $@

$(OBJ_DIR)/%.o: %.c
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -c $< -o $@

$(BUILD_DIR)/$(TARGET): $(objs)
	$(CC) $(LDFLAGS) $^ -o $@
	@echo ""
	@echo "Built: $@"
	@file $@

clean:
	rm -rf $(BUILD_DIR)
