.PHONY: help capture bootstrap diff apply verify nightly

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}'

capture: ## [current Mac] Inspect the Mac and write the Brewfile and the other files
	./capture.sh

bootstrap: ## [new Mac] Install Homebrew and chezmoi, and register this repository
	./bootstrap.sh

diff: ## [new Mac] See what applying will change
	chezmoi --source "$(CURDIR)" diff

apply: ## [new Mac] Apply
	chezmoi --source "$(CURDIR)" apply -v

verify: ## Check that the Mac matches the repository
	./verify.sh

nightly: ## Show the nightly job settings (./nightly.sh enable HH:MM / disable to change them)
	./nightly.sh status
