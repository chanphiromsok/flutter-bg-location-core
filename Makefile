# Run `make` for the list of commands.
SHELL := /bin/bash
.DEFAULT_GOAL := help

VERSION := $(shell sed -n 's/^version: *//p' pubspec.yaml)
DEVICE ?=

# Installs the example app on a picked device and runs it. $(1) is ios, android or any.
# Simulators cannot run iOS release builds, so they (and Android emulators) get a debug build.
define run_on
	@picked="$$(scripts/pick-device.sh $(1) "$(DEVICE)")" || exit 1; \
	read -r id emulator <<< "$$picked"; \
	mode=--release; [ "$$emulator" = true ] && mode=--debug; \
	echo "flutter run $$mode -d $$id"; \
	cd example && flutter run $$mode -d "$$id"
endef

.PHONY: help devices run ios android build build-ios build-ipa build-android build-appbundle check dry-run release

help: ## Show this list
	@awk -F':.*## ' '/^[a-z-]+:.*## / { printf "  make %-16s %s\n", $$1, $$2 }' $(MAKEFILE_LIST)
	@echo "  Add DEVICE=<id or name> to skip the device question."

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
