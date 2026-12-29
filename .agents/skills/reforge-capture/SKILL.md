---
name: reforge-capture
description: いまの Mac の状態を調べて、このリポジトリ（Brewfile、dotfiles、ghq.dump、追加スクリプト）に反映する。「Mac の状態を調べて」「引っ越しの準備をして」「新しく入れたものを反映して」「Brewfile を更新して」のときに使う。
---

# reforge-capture

いまの Mac を調べ、別の Mac で同じ状態を作れるように、このリポジトリを更新する。
Mac の側は変更しない。変更するのはこのリポジトリのファイルだけ。

## 手順

1. `./capture.sh` を実行する。Brewfile、dotfiles、ghq.dump、CAPTURE.md が書き出される。
2. `CAPTURE.md` と `git diff`（初回は `git status`）を読み、次の順に片付ける。判断が要るものは、ユーザーに聞いてから変える。
   - **秘密情報らしき行**: 最初に見る。該当行を読み、本物ならその行を消すか、ファイルを `chezmoi --source . forget` で外して `dotfiles.list` からも消す。値を会話に出さない。
   - **手で入れたアプリ**: Brewfile 末尾のコメントになっている cask の候補を、`brew info --cask <名前>` で同じアプリか確かめる。合っていれば `#` を外す。cask が見つからなかったアプリは `brew search --cask <語>` で別名を探す。
   - **Brewfile の整理**: もう使っていないものをユーザーに聞いて消す。Brewfile から消すだけで、Mac からはアンインストールしない。
   - **シンボリックリンクの dotfiles**: リンク先の仕組み（dotfiles リポジトリなど）を新しい Mac でどう入れるかを決める。リポジトリなら clone して適用するスクリプトを足す。
3. `capture.sh` が見ないものを調べる。見つけたものを一覧にしてユーザーに見せ、引き継ぐと言われたものだけ反映する。
   - `dotfiles.list` に無い設定: `ls -A ~` と `ls ~/.config` を見て、引き継ぐものを `dotfiles.list` に足し、`./capture.sh` をもう一度実行する。
   - 言語のバージョン管理（mise、asdf、rbenv、nodenv、pyenv、nvm、volta、rustup など）と、いま入っているバージョン。
   - brew 以外で入れたコマンド: `npm ls -g --depth=0`、`pipx list`、`uv tool list`、`cargo install --list`、`gem list` など、その Mac にあるものだけ。
   - `~/Library/LaunchAgents` にある自作の常駐処理。
   - 手で変えた macOS の設定（Dock、キーリピート、Finder など）。`defaults read` で値を確かめる。
4. 3 で引き継ぐと決めたものは、`run_onchange_before_NN-<名前>.sh.tmpl`（brew bundle の前後に走らせるもの）か `run_onchange_after_NN-<名前>.sh.tmpl`（dotfiles の配置後に走らせるもの）として書く。既存の 2 つのスクリプトの書き方に合わせる。何度実行しても同じ結果になるように書く。
5. 最後に `git status` と `git diff --stat` を見せ、何を足したか、新しい Mac で手作業が残るものは何かを報告する。コミットと push は、ユーザーに頼まれたときだけする。

## 守ること

- 秘密情報（トークン、鍵、パスワード、`.env`、`~/.ssh` の鍵、`~/.aws/credentials` など）をリポジトリに入れない。
- リモートが公開リポジトリのときは、push の前にユーザーに知らせる。Brewfile と ghq.dump には、使っているソフトと非公開リポジトリの名前が載る。
- `capture.sh` は Brewfile、ghq.dump、CAPTURE.md を毎回書き直す。手で直した Brewfile の差分は、実行後に `git diff Brewfile` で確かめ、消えた手直しを戻す。
