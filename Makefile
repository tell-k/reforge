.PHONY: help capture bootstrap diff apply verify unmanaged report nightly

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}'

capture: ## Inspect this Mac and write the Brewfile and the other files
	./scripts/capture.sh

bootstrap: ## [Mac to provision] Install Homebrew and chezmoi, and register this repository
	./scripts/bootstrap.sh

diff: ## [Mac to provision] See what applying will change
	chezmoi --source "$(CURDIR)" diff

apply: ## [Mac to provision] Apply
	chezmoi --source "$(CURDIR)" apply -v

verify: ## Check that the Mac matches the repository
	./scripts/verify.sh

unmanaged: ## List what is on this Mac but not in the repository
	./scripts/unmanaged.sh

report: ## Open an HTML page that shows how this Mac compares with the repository
	./scripts/report.sh

nightly: ## Show the nightly job settings (./scripts/nightly.sh enable HH:MM / disable to change them)
	./scripts/nightly.sh status
