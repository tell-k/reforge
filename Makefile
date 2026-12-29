.PHONY: help capture bootstrap diff apply verify

help: ## このヘルプを表示
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}'

capture: ## [いまの Mac] 状態を調べて Brewfile などを書き出す
	./capture.sh

bootstrap: ## [新しい Mac] Homebrew と chezmoi を入れて、このリポジトリを登録する
	./bootstrap.sh

diff: ## [新しい Mac] 適用すると何が変わるかを見る
	chezmoi --source "$(CURDIR)" diff

apply: ## [新しい Mac] 適用する
	chezmoi --source "$(CURDIR)" apply -v

verify: ## リポジトリの内容どおりになっているかを確かめる
	./verify.sh
