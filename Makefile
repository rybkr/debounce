APP_NAME := Debounce
BUNDLE_ID ?= com.ryanbaker.debounce
VERSION ?= 0.1.1
PREFIX ?= /usr/local
MACOSX_DEPLOYMENT_TARGET ?= 11.0
SIGN_IDENTITY ?= -
APP_INSTALL_DIR ?= $(PREFIX)/Applications
BIN_INSTALL_DIR ?= $(PREFIX)/bin
LAUNCH_APP_PATH ?= $(APP_INSTALL_DIR)/$(APP_NAME).app

BUILD_DIR ?= build
SRC_DIR := src
INCLUDE_DIR := include
RESOURCE_DIR := resources

APP_BUNDLE := $(BUILD_DIR)/$(APP_NAME).app
CONTENTS_DIR := $(APP_BUNDLE)/Contents
MACOS_DIR := $(CONTENTS_DIR)/MacOS
RESOURCES_DIR := $(CONTENTS_DIR)/Resources
PLIST := $(CONTENTS_DIR)/Info.plist
EXECUTABLE := $(MACOS_DIR)/$(APP_NAME)
OBJ_DIR := $(BUILD_DIR)/obj
TOOLS_DIR := $(BUILD_DIR)/tools
ICONSET := $(BUILD_DIR)/icon.iconset
ICON_RENDERER := $(TOOLS_DIR)/render_icon
PACK_ICNS := $(TOOLS_DIR)/pack_icns
APP_ICON := $(RESOURCES_DIR)/AppIcon.icns
CODE_SIGNATURE := $(CONTENTS_DIR)/_CodeSignature/CodeResources

SOURCES := $(sort $(wildcard $(SRC_DIR)/*.mm))
OBJECTS := $(patsubst $(SRC_DIR)/%.mm,$(OBJ_DIR)/%.o,$(SOURCES))

CXX ?= clang++
CXXFLAGS += -std=c++20 -Wall -Wextra -Wpedantic -fobjc-arc
CPPFLAGS += -I$(INCLUDE_DIR) -DDEBOUNCE_VERSION=\"$(VERSION)\"
LDFLAGS ?=
FRAMEWORKS := -framework AppKit -framework ApplicationServices -framework CoreGraphics -framework Foundation
ICON_PNGS := \
	$(ICONSET)/icon_16x16.png \
	$(ICONSET)/icon_16x16@2x.png \
	$(ICONSET)/icon_32x32.png \
	$(ICONSET)/icon_32x32@2x.png \
	$(ICONSET)/icon_128x128.png \
	$(ICONSET)/icon_128x128@2x.png \
	$(ICONSET)/icon_256x256.png \
	$(ICONSET)/icon_256x256@2x.png \
	$(ICONSET)/icon_512x512.png \
	$(ICONSET)/icon_512x512@2x.png

.PHONY: all app run install uninstall clean FORCE

all: app

app: $(APP_BUNDLE)

$(APP_BUNDLE): $(CODE_SIGNATURE)

$(CODE_SIGNATURE): $(EXECUTABLE) $(PLIST) $(APP_ICON) Makefile FORCE
	codesign --force --sign "$(SIGN_IDENTITY)" "$(APP_BUNDLE)"

$(EXECUTABLE): $(OBJECTS) | $(MACOS_DIR)
	$(CXX) -mmacosx-version-min=$(MACOSX_DEPLOYMENT_TARGET) $(LDFLAGS) $(OBJECTS) $(FRAMEWORKS) -o $@

$(OBJ_DIR)/%.o: $(SRC_DIR)/%.mm $(INCLUDE_DIR)/debounce.h Makefile | $(OBJ_DIR)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -mmacosx-version-min=$(MACOSX_DEPLOYMENT_TARGET) -c $< -o $@

$(PLIST): $(RESOURCE_DIR)/Info.plist.in Makefile FORCE | $(CONTENTS_DIR)
	sed \
		-e 's|@APP_NAME@|$(APP_NAME)|g' \
		-e 's|@BUNDLE_ID@|$(BUNDLE_ID)|g' \
		-e 's|@VERSION@|$(VERSION)|g' \
		-e 's|@MACOSX_DEPLOYMENT_TARGET@|$(MACOSX_DEPLOYMENT_TARGET)|g' \
		$< > $@

$(APP_ICON): $(ICON_PNGS) $(PACK_ICNS) | $(RESOURCES_DIR)
	$(PACK_ICNS) "$@" \
		ic10 "$(ICONSET)/icon_512x512@2x.png" \
		ic14 "$(ICONSET)/icon_256x256@2x.png" \
		ic09 "$(ICONSET)/icon_512x512.png" \
		ic13 "$(ICONSET)/icon_128x128@2x.png" \
		ic08 "$(ICONSET)/icon_256x256.png" \
		ic07 "$(ICONSET)/icon_128x128.png" \
		ic12 "$(ICONSET)/icon_32x32@2x.png" \
		icp6 "$(ICONSET)/icon_32x32@2x.png" \
		icp5 "$(ICONSET)/icon_32x32.png" \
		ic11 "$(ICONSET)/icon_16x16@2x.png" \
		icp4 "$(ICONSET)/icon_16x16.png"

$(ICON_RENDERER): tools/render_icon.mm Makefile | $(TOOLS_DIR)
	$(CXX) $(CXXFLAGS) -mmacosx-version-min=$(MACOSX_DEPLOYMENT_TARGET) $< -framework AppKit -framework Foundation -o $@

$(PACK_ICNS): tools/pack_icns.cc Makefile | $(TOOLS_DIR)
	$(CXX) $(CXXFLAGS) $< -o $@

$(ICONSET)/icon_16x16.png: $(ICON_RENDERER) | $(ICONSET)
	$(ICON_RENDERER) "$@" 16

$(ICONSET)/icon_16x16@2x.png: $(ICON_RENDERER) | $(ICONSET)
	$(ICON_RENDERER) "$@" 32

$(ICONSET)/icon_32x32.png: $(ICON_RENDERER) | $(ICONSET)
	$(ICON_RENDERER) "$@" 32

$(ICONSET)/icon_32x32@2x.png: $(ICON_RENDERER) | $(ICONSET)
	$(ICON_RENDERER) "$@" 64

$(ICONSET)/icon_128x128.png: $(ICON_RENDERER) | $(ICONSET)
	$(ICON_RENDERER) "$@" 128

$(ICONSET)/icon_128x128@2x.png: $(ICON_RENDERER) | $(ICONSET)
	$(ICON_RENDERER) "$@" 256

$(ICONSET)/icon_256x256.png: $(ICON_RENDERER) | $(ICONSET)
	$(ICON_RENDERER) "$@" 256

$(ICONSET)/icon_256x256@2x.png: $(ICON_RENDERER) | $(ICONSET)
	$(ICON_RENDERER) "$@" 512

$(ICONSET)/icon_512x512.png: $(ICON_RENDERER) | $(ICONSET)
	$(ICON_RENDERER) "$@" 512

$(ICONSET)/icon_512x512@2x.png: $(ICON_RENDERER) | $(ICONSET)
	$(ICON_RENDERER) "$@" 1024

$(BUILD_DIR) $(OBJ_DIR) $(CONTENTS_DIR) $(MACOS_DIR) $(RESOURCES_DIR) $(TOOLS_DIR) $(ICONSET):
	mkdir -p $@

run: app
	open "$(APP_BUNDLE)"

install: app
	mkdir -p "$(DESTDIR)$(APP_INSTALL_DIR)" "$(DESTDIR)$(BIN_INSTALL_DIR)"
	rm -rf "$(DESTDIR)$(APP_INSTALL_DIR)/$(APP_NAME).app"
	cp -R "$(APP_BUNDLE)" "$(DESTDIR)$(APP_INSTALL_DIR)/"
	sed 's|@APP_PATH@|$(LAUNCH_APP_PATH)|g' "$(RESOURCE_DIR)/debounce.in" > "$(DESTDIR)$(BIN_INSTALL_DIR)/debounce"
	chmod 755 "$(DESTDIR)$(BIN_INSTALL_DIR)/debounce"

uninstall:
	rm -rf "$(DESTDIR)$(APP_INSTALL_DIR)/$(APP_NAME).app"
	rm -f "$(DESTDIR)$(BIN_INSTALL_DIR)/debounce"

clean:
	rm -rf "$(BUILD_DIR)"

FORCE:
