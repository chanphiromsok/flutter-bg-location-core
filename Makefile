# Run `make` for the list of commands.
SHELL := /bin/bash
.DEFAULT_GOAL := help

VERSION := $(shell sed -n 's/^version: *//p' pubspec.yaml)
DEVICE ?=
# The engine's source checkout.
ENGINE ?= ../i-want-to-build-a

# Installs the example app on a picked device and runs it. $(1) is ios, android or any.
# Simulators cannot run iOS release builds, so they (and Android emulators) get a debug build.
define run_on
	@picked="$$(scripts/pick-device.sh $(1) "$(DEVICE)")" || exit 1; \
	read -r id emulator <<< "$$picked"; \
	mode=--release; [ "$$emulator" = true ] && mode=--debug; \
	echo "flutter run $$mode -d $$id"; \
	cd example && flutter run $$mode -d "$$id"
endef

.PHONY: help engine devices run ios android build build-ios build-ipa build-android build-appbundle check dry-run release github-release

help: ## Show this list
	@awk -F':.*## ' '/^[a-z-]+:.*## / { printf "  make %-16s %s\n", $$1, $$2 }' $(MAKEFILE_LIST)
	@echo "  After an engine change: make engine android  (or: make engine ios)"
	@echo "  Add DEVICE=<id or name> to skip the device question."

engine: ## Build the local engine and copy it into the plugin (ENGINE=<path>)
	@[ -f "$(ENGINE)/Makefile" ] || { echo "No engine at $(ENGINE). Pass ENGINE=<path>."; exit 1; }
	@[ -z "$$(git -C "$(ENGINE)" status --porcelain)" ] || echo "Note: the engine has uncommitted changes; getBuildInfo() will show only its last commit."
	$(MAKE) -C "$(ENGINE)" maven flutter-ios-framework
	scripts/update-engine.sh "$(ENGINE)/modules/android/build/maven-repo" "$(ENGINE)/build/flutter-ios/BgLocationNative.xcframework"

devices: ## List connected devices
	@flutter devices

run: ## Run the example on any iOS or Android device
	$(call run_on,any)

ios: ## Run the example on an iOS device or simulator
	$(call run_on,ios)

android: ## Run the example on an Android device or emulator
	$(call run_on,android)

build: build-android build-ios ## Build the example for Android and iOS

build-android: ## Release APK
	cd example && flutter build apk --release

build-appbundle: ## Release App Bundle for Google Play
	cd example && flutter build appbundle --release

build-ios: ## Release iOS app without code signing
	cd example && flutter build ios --release --no-codesign

build-ipa: ## Signed IPA (needs a signing team in Xcode)
	cd example && flutter build ipa --release

check: ## Analyze and test
	flutter analyze
	flutter test

dry-run: ## Check what would be published
	flutter pub publish --dry-run

release: ## Publish the pubspec version to pub.dev and tag it
	@[ "$$(git branch --show-current)" = main ] || { echo "Release from main."; exit 1; }
	@[ -z "$$(git status --porcelain)" ] || { echo "Commit your changes first."; exit 1; }
	@grep -qxF "## $(VERSION)" CHANGELOG.md || { echo "CHANGELOG.md has no '## $(VERSION)' entry."; exit 1; }
	@! git rev-parse -q --verify "refs/tags/$(VERSION)" >/dev/null || { echo "Tag $(VERSION) exists. Raise the version in pubspec.yaml."; exit 1; }
	$(MAKE) check build dry-run
	@[ -z "$$(git status --porcelain)" ] || { echo "The build changed tracked files. Commit them first."; exit 1; }
	@read -r -p "Publish $(VERSION) to pub.dev? This cannot be undone. [y/N] " ok; [ "$$ok" = y ] || { echo "Cancelled."; exit 1; }
	flutter pub publish --force
	git tag "$(VERSION)"
	@echo "Published. Push with: git push origin main $(VERSION)"

github-release: ## Create the GitHub release with the example APK (pushes main and the tag)
	@git rev-parse -q --verify "refs/tags/$(VERSION)" >/dev/null || { echo "No tag $(VERSION). Run make release first."; exit 1; }
	@git diff --quiet "$(VERSION)" -- lib android ios pubspec.yaml example || { echo "Sources differ from tag $(VERSION). Check out the tag's code first."; exit 1; }
	@notes="$$(awk -v v="$(VERSION)" '/^## /{p=($$2==v); next} p' CHANGELOG.md)"; \
	[ -n "$$notes" ] || { echo "CHANGELOG.md has no notes for $(VERSION)."; exit 1; }; \
	read -r -p "Push main and $(VERSION), and publish the APK on the public GitHub release? [y/N] " ok; [ "$$ok" = y ] || { echo "Cancelled."; exit 1; }; \
	(cd example && flutter build apk --release) && \
	apk="example/build/bg_location_core-example-$(VERSION).apk" && \
	cp example/build/app/outputs/flutter-apk/app-release.apk "$$apk" && \
	git push origin main "$(VERSION)" && \
	if gh release view "$(VERSION)" >/dev/null 2>&1; then \
		gh release upload "$(VERSION)" "$$apk" --clobber; \
	else \
		printf '%s\n' "$$notes" | gh release create "$(VERSION)" "$$apk" --verify-tag --title "$(VERSION)" --notes-file - $(if $(findstring -,$(VERSION)),--prerelease); \
	fi
