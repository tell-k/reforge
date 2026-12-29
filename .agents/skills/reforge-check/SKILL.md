---
name: reforge-check
description: この Mac とリポジトリのズレを調べて報告する。何も変更しない。「ズレを確認して」「Brewfile と合っているか見て」「いまの状態をチェックして」のときに使う。
---

# reforge-check

Mac とリポジトリのどちらも変更せずに、ズレだけを調べる。

## 手順

1. `make verify` を実行する。リポジトリにあって Mac に無いもの（未導入の formula / cask、配置されていない dotfiles、未取得のリポジトリ）が分かる。
2. Mac にあってリポジトリに無いものを調べる。
   - `brew bundle dump --file=-` の出力と `Brewfile` を比べ、Brewfile に無い行を挙げる。
   - `chezmoi --source . diff` で、Mac の側で書き換えられた dotfiles を挙げる。
3. 結果を「リポジトリにあって Mac に無い」「Mac にあってリポジトリに無い」「中身が違う」の 3 つに分けて報告する。直し方は、Mac に合わせるなら `reforge-capture`、リポジトリに合わせるなら `reforge-apply` を案内する。
