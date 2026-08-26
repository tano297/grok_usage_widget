# Grok Usage Widget — common tasks. Run `make help` for the list.
DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer
export DEVELOPER_DIR

.DEFAULT_GOAL := help

.PHONY: help check live install build clean

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
	  awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}'

check: ## Run data-layer checks against synthetic fixtures
	swift run DataLayerCheck

live: ## Read your live limits through Grok's ACP billing extension
	swift run DataLayerCheck --live

install: ## Configure, build, install to /Applications, and launch
	./scripts/install.sh

build: ## Generate the Xcode project and build the app + widget
	./scripts/configure.sh
	xcodebuild -project GrokUsage.xcodeproj -scheme GrokUsage \
	  -configuration Debug -destination 'platform=macOS' -allowProvisioningUpdates build

clean: ## Remove generated build artifacts
	rm -rf .build GrokUsage.xcodeproj
