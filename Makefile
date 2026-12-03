APP_NAME = nxCompile
BUILD_DIR = build
DIST_DIR = dist
APP_OUT ?= $(DIST_DIR)/$(APP_NAME).app
CONTENTS = $(APP_OUT)/Contents
MACOS_DIR = $(CONTENTS)/MacOS
RES_DIR = $(CONTENTS)/Resources

SRCS = $(shell find Sources -name '*.swift' | sort)
MIN_OS = 14.0

ICON_SVGS = Resources/nxCompile.svg Resources/nxCompile-dark.svg Resources/nxCompile-tinted.svg
ICONSET_DIR = Resources/Assets.xcassets/AppIcon.appiconset

.PHONY: all clean run install test

all: $(APP_OUT)

Resources/AppIcon.icns: $(ICON_SVGS) $(ICONSET_DIR)/Contents.json
	@mkdir -p $(BUILD_DIR)/icon-tmp $(BUILD_DIR)/nxCompile.iconset
	@for variant in "" "-dark" "-tinted"; do \
		svg="Resources/nxCompile$$variant.svg"; \
		base="$(BUILD_DIR)/icon-tmp/nxCompile$$variant.png"; \
		swift -e "import AppKit; let img = NSImage(contentsOfFile: \"$$svg\")!; let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!; NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep); img.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024)); NSGraphicsContext.restoreGraphicsState(); let data = rep.representation(using: .png, properties: [:])!; try data.write(to: URL(fileURLWithPath: \"$$base\"))"; \
		sips -z 16 16     "$$base" --out "$(ICONSET_DIR)/icon_16x16$$variant.png" >/dev/null; \
		sips -z 32 32     "$$base" --out "$(ICONSET_DIR)/icon_16x16@2x$$variant.png" >/dev/null; \
		sips -z 32 32     "$$base" --out "$(ICONSET_DIR)/icon_32x32$$variant.png" >/dev/null; \
		sips -z 64 64     "$$base" --out "$(ICONSET_DIR)/icon_32x32@2x$$variant.png" >/dev/null; \
		sips -z 128 128   "$$base" --out "$(ICONSET_DIR)/icon_128x128$$variant.png" >/dev/null; \
		sips -z 256 256   "$$base" --out "$(ICONSET_DIR)/icon_128x128@2x$$variant.png" >/dev/null; \
		sips -z 256 256   "$$base" --out "$(ICONSET_DIR)/icon_256x256$$variant.png" >/dev/null; \
		sips -z 512 512   "$$base" --out "$(ICONSET_DIR)/icon_256x256@2x$$variant.png" >/dev/null; \
		sips -z 512 512   "$$base" --out "$(ICONSET_DIR)/icon_512x512$$variant.png" >/dev/null; \
		cp "$$base" "$(ICONSET_DIR)/icon_512x512@2x$$variant.png"; \
	done
	@cp $(ICONSET_DIR)/icon_*.png $(BUILD_DIR)/nxCompile.iconset/
	@rm -f $(BUILD_DIR)/nxCompile.iconset/*-dark.png $(BUILD_DIR)/nxCompile.iconset/*-tinted.png
	@iconutil -c icns $(BUILD_DIR)/nxCompile.iconset -o Resources/AppIcon.icns
	@rm -rf $(BUILD_DIR)/icon-tmp $(BUILD_DIR)/nxCompile.iconset

$(APP_OUT): $(SRCS) Resources/Info.plist Resources/AppIcon.icns
	@mkdir -p $(MACOS_DIR) $(RES_DIR)
	@cp Resources/Info.plist $(CONTENTS)/Info.plist
	@cp Resources/AppIcon.icns $(RES_DIR)/AppIcon.icns
	@if command -v xcrun >/dev/null 2>&1 && xcrun --find actool >/dev/null 2>&1 && [ -d Resources/Assets.xcassets ]; then \
		PARTIAL_PLIST="$$(mktemp -t nxcompile-actool.XXXXXX.plist)"; \
		xcrun actool \
			--compile $(RES_DIR) \
			--platform macosx \
			--minimum-deployment-target $(MIN_OS) \
			--app-icon AppIcon \
			--output-partial-info-plist "$$PARTIAL_PLIST" \
			Resources/Assets.xcassets >/dev/null; \
		rm -f "$$PARTIAL_PLIST"; \
	fi
	swiftc -O -parse-as-library -framework SwiftUI -framework AppKit \
		$(SRCS) \
		-o $(MACOS_DIR)/$(APP_NAME)
	@touch $(APP_OUT)
	@echo "Built $(APP_OUT)"

run: $(APP_OUT)
	open $(APP_OUT)

install: $(APP_OUT)
	@rm -rf /Applications/$(APP_NAME).app
	@cp -R $(APP_OUT) /Applications/$(APP_NAME).app
	@echo "Installed /Applications/$(APP_NAME).app"

test:
	swift test

clean:
	@rm -rf $(BUILD_DIR) $(DIST_DIR)
