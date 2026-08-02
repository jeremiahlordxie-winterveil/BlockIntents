# ---------------------------------------------------------------------------
#  Makefile — BlockIntents
#
#  Builds BlockIntents.dylib, a LiveContainer-injectable tweak that stops
#  WeChat from crashing when it touches SiriKit classes (INPreferences /
#  INVocabulary) whose entitlement a personal certificate does not include.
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
ARCHS ?= arm64

# Minimum iOS deployment target. Kept low so the tweak loads on most devices.
IPHONEOS_DEPLOYMENT_TARGET ?= 13.0

# ---- Output -----------------------------------------------------------------
TARGET    = BlockIntents.dylib
BUILD_DIR = build

OBJ_DIR   = $(BUILD_DIR)/objs
SRC       = BlockIntents.m
OBJ       = $(OBJ_DIR)/BlockIntents.o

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
# Foundation provides the Objective-C runtime functions we use (objc_getClass,
# method_exchangeImplementations, …).  We deliberately do NOT link Intents.
LDFLAGS += -framework Foundation -fobjc-arc
LDFLAGS += -dead_strip

.PHONY: all clean

all: $(BUILD_DIR)/$(TARGET)

$(OBJ_DIR)/%.o: %.m
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -c $< -o $@

$(BUILD_DIR)/$(TARGET): $(OBJ)
	$(CC) $(LDFLAGS) $^ -o $@
	@echo ""
	@echo "Built: $@"
	@file $@

clean:
	rm -rf $(BUILD_DIR)
