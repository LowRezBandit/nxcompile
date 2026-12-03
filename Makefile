APP_NAME = nxCompile
BUILD_DIR = build
DIST_DIR = dist
APP_BUNDLE = $(DIST_DIR)/$(APP_NAME).app

.PHONY: all clean run install test

all: $(APP_BUNDLE)

$(APP_BUNDLE):
	./build.sh

run: $(APP_BUNDLE)
	open $(APP_BUNDLE)

install: $(APP_BUNDLE)
	@rm -rf /Applications/$(APP_NAME).app
	@cp -R $(APP_BUNDLE) /Applications/$(APP_NAME).app
	@echo "Installed /Applications/$(APP_NAME).app"

test:
	swift test

clean:
	@rm -rf $(BUILD_DIR) $(DIST_DIR)
