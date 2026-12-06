## PixelMeasure — on-screen pixel measuring for macOS.
## The Xcode project is generated from project.yml (XcodeGen); never edit the .xcodeproj.

SHELL       := /bin/bash
PROJECT     := PixelMeasure
XCODEPROJ   := $(PROJECT).xcodeproj
SCHEME      := $(PROJECT)
BUILD_DIR   := build
BUNDLE_ID   := com.janosorcsik.$(PROJECT)
DEV_APP     := $(BUILD_DIR)/Build/Products/Debug/$(PROJECT) Dev.app
## Release builds keep their own cache (separate from the Debug one) so `install` is incremental.
DERIVED_REL := $(BUILD_DIR)/DerivedRelease
STAGE       := $(BUILD_DIR)/Root
BUILT_APP   := $(STAGE)/Applications/$(PROJECT).app
INSTALLED   := /Applications/$(PROJECT).app
VERSION     := $(shell awk -F'= *' '/^MARKETING_VERSION/ {print $$2; exit}' Config.xcconfig 2>/dev/null)

## Package.resolved lives inside the generated (gitignored) .xcodeproj, so it is mirrored at the
## repo root: `generate` seeds the project with the committed copy, `build` writes back whatever
## Xcode resolved, `resolve` records a fresh resolution. Commit the root copy.
RESOLVED_IN_PROJ := $(XCODEPROJ)/project.xcworkspace/xcshareddata/swiftpm/Package.resolved

XCODEBUILD := xcodebuild -project "$(XCODEPROJ)" -scheme "$(SCHEME)" -derivedDataPath "$(BUILD_DIR)" -quiet

DIST_DIR  := $(BUILD_DIR)/dist
DIST_NAME := $(PROJECT)-$(VERSION)-arm64

.DEFAULT_GOAL := help
.PHONY: help generate resolve build test run install dist uninstall logs reset-permissions clean distclean

help: ## Show this help
	@echo "$(PROJECT) $(VERSION)"
	@echo ""
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
	  | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

generate: ## Regenerate the Xcode project from project.yml
	@command -v xcodegen >/dev/null || { echo "xcodegen missing: brew install xcodegen"; exit 1; }
	xcodegen generate --spec project.yml --quiet
	@if [ -f Package.resolved ]; then \
	  mkdir -p "$(dir $(RESOLVED_IN_PROJ))"; cp Package.resolved "$(RESOLVED_IN_PROJ)"; fi

## After changing a package in project.yml: re-resolve and record the result.
resolve: generate ## Re-resolve Swift packages and update the committed Package.resolved
	xcodebuild -resolvePackageDependencies -project "$(XCODEPROJ)" -scheme "$(SCHEME)"
	cp "$(RESOLVED_IN_PROJ)" Package.resolved

build: generate ## Build the dev app (Debug, "PixelMeasure Dev", separate bundle ID)
	$(XCODEBUILD) -configuration Debug -destination 'platform=macOS,arch=arm64' build
	@cp "$(RESOLVED_IN_PROJ)" Package.resolved 2>/dev/null || true
	@echo "==> $(DEV_APP)"

test: generate ## Run the unit tests (edge detection and units; never launches the app)
	$(XCODEBUILD) -configuration Debug -destination 'platform=macOS,arch=arm64' test

run: build ## Build and (re)launch the dev app
	@pkill -x "$(PROJECT) Dev" 2>/dev/null || true
	open "$(DEV_APP)"

## `xcodebuild install`, not `archive`: archive wipes its intermediates on every run.
install: generate ## Build Release (incremental) and install to /Applications (replaces the running copy)
	xcodebuild install -project "$(XCODEPROJ)" -scheme "$(SCHEME)" -derivedDataPath "$(DERIVED_REL)" -quiet \
	  -configuration Release -destination 'platform=macOS,arch=arm64' ARCHS=arm64 ONLY_ACTIVE_ARCH=NO DSTROOT="$(CURDIR)/$(STAGE)"
	@pkill -x "$(PROJECT)" 2>/dev/null || true
	@rm -rf "$(INSTALLED)"
	cp -R "$(BUILT_APP)" "$(INSTALLED)"
	@echo "==> installed $(INSTALLED) ($(VERSION))"
	@codesign -dvv "$(INSTALLED)" 2>&1 | awk '/^Authority=/ && !signer++ || /^Runtime Version/'
	open "$(INSTALLED)"

dist: ## Package the last `make install` build as build/dist/PixelMeasure-<version>-arm64.zip (+ sha256)
	@test -d "$(BUILT_APP)" || { echo "Nothing built. Run: make install"; exit 1; }
	@mkdir -p "$(DIST_DIR)"
	@cd "$(BUILD_DIR)/Root/Applications" && rm -f "../../dist/$(DIST_NAME).zip" \
	  && ditto -c -k --keepParent "$(PROJECT).app" "../../dist/$(DIST_NAME).zip"
	@cd "$(DIST_DIR)" && shasum -a 256 "$(DIST_NAME).zip" > "$(DIST_NAME).zip.sha256"
	@echo "==> $(DIST_DIR)/$(DIST_NAME).zip"

uninstall: ## Quit and remove the installed app
	@pkill -x "$(PROJECT)" 2>/dev/null || true
	rm -rf "$(INSTALLED)"

logs: ## Stream the app's logs, dev and installed alike (Ctrl-C to stop)
	/usr/bin/log stream --style compact --level debug \
	  --predicate 'subsystem BEGINSWITH "$(BUNDLE_ID)"'

## TCC ties the Screen Recording grant to bundle ID + signature. Reset it to exercise the
## first-launch permission flow again:  make reset-permissions          (installed app)
##                                      make reset-permissions PROFILE=dev  (dev app)
reset-permissions: ## Revoke the Screen Recording grant (PROFILE=dev for the dev app)
	tccutil reset ScreenCapture $(BUNDLE_ID)$(if $(filter dev,$(PROFILE)),.debug,)

clean: ## Remove build products
	rm -rf "$(BUILD_DIR)"

distclean: clean ## Also remove the generated Xcode project
	rm -rf "$(XCODEPROJ)"
