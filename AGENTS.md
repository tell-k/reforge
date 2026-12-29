# このリポジトリについて

Mac の環境を別の Mac に引っ越すためのリポジトリ。Homebrew の Brewfile と chezmoi で構成する。
全体の説明は `README.md` にある。

## 作業の手順

次の作業を頼まれたら、対応するファイルを読み、その手順に従う。

| 頼まれること | 読むファイル |
|---|---|
| いまの Mac を調べてリポジトリに反映する | `.agents/skills/reforge-capture/SKILL.md` |
| リポジトリの内容を新しい Mac に適用する | `.agents/skills/reforge-apply/SKILL.md` |
| Mac とリポジトリのズレを調べる | `.agents/skills/reforge-check/SKILL.md` |

## 守ること

- 秘密情報（トークン、鍵、パスワード）をリポジトリに入れない。値を会話に出さない。
- コミットと push は、頼まれたときだけする。
- sudo が要る操作は実行せず、コマンドをユーザーに渡す。
- シェルスクリプトは macOS 標準の bash 3.2 で動くように書く。
