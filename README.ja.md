# reforge

![reforge: 名前と人型が彫られた鋳型に、溶けた鉄が満ちている](docs/img/hero.svg)

[English](README.md) | 日本語

macOS のプロビジョニングツール。Mac の環境（入っているもの、設定ファイル、リポジトリ、セットアップの手順）をリポジトリに持っておき、どの Mac にもその環境を作る。いまの Mac を調べて [Homebrew](https://brew.sh) の Brewfile と [chezmoi](https://www.chezmoi.io/) のソースを書き出し、必要な Mac に適用する。

主な用途:

- **新しい Mac への引っ越し**: 古い Mac を調べて、新しい Mac に適用する
- **作り直し**: クリーンインストールや修理のあとに、同じ環境を戻す
- **複数の Mac を揃える**: 仕事用と個人用の Mac を同じ環境にする、など
- **Mac の中身を把握する**: 環境を見直せる形で記録し、ズレを報告させる

dotfiles のリポジトリを持っていなくても使える。持っていない人の設定ファイルは、このリポジトリに直接取り込む。

コーディングエージェント（Claude Code、Codex CLI、GitHub Copilot CLI、Antigravity CLI、Kiro CLI）に任せて使う前提で作ってある。エージェントに初期設定を頼めば、同梱の skill が残りを進める。すべての手順を手で実行することもできる。

## システム構成

![reforge の構成図。番号は流れの順](docs/img/architecture.ja.svg)

番号は、流れの順を表す。

| 番号 | 流れ | 中身 |
|---|---|---|
| 1 | ユーザー → AI エージェント | エージェントに「reforge を初期設定して」と頼む。`reforge-setup` の skill が動く |
| 2 | AI エージェント → capture | エージェントが `scripts/capture.sh` を実行する。手で行うなら `make capture` |
| 3 | Mac → capture | Homebrew で入れたもの、アプリ、`dotfiles.list` に書いた設定ファイル、リポジトリを調べる |
| 4 | capture → 自分のリポジトリ | `Brewfile`、`home/`、`ghq.dump`、`CAPTURE.md` を書き出す。内容を確かめたあと、コミットして非公開リポジトリに push する |
| 5 | 自分のリポジトリ → 環境を作る Mac | 環境を作る Mac でリポジトリを clone する |
| 6 | AI エージェントか自分 → bootstrap | `scripts/bootstrap.sh` が Homebrew と chezmoi を入れ、リポジトリを chezmoi のソースとして登録する |
| 7 | bootstrap → apply | `make apply` がソフトを入れ、設定ファイルを置き、リポジトリを clone する |
| 8 | apply → verify | `scripts/verify.sh` が Mac とリポジトリを比べ、違いを報告する |

破線は任意の夜間ジョブ。launchd が毎晩、Homebrew の更新と同じチェックを実行する。既定では無効。

「いま使っている Mac」と「環境を作る Mac」は、同じ Mac でもよい（クリーンインストールのあとなど）。

## 必要なもの

- macOS
- Homebrew（新しい Mac では `bootstrap.sh` が入れる）
- 自分用の**非公開**リポジトリ（この雛形から「Use this template」で作る）

Brewfile とリポジトリの一覧には、使っているソフトや非公開リポジトリの名前が載る。公開リポジトリには push しない。

> [!WARNING]
> このリポジトリを fork して使わない。公開リポジトリの fork は公開になり、push したものもすべて公開される。自分用のコピーは、下の手順のとおり「Use this template」で作り、非公開にする。

## AI エージェントで始める

この雛形から非公開リポジトリを作り、その中でコーディングエージェントを開いて、reforge の初期設定を頼む。

```bash
gh repo create reforge-private --private --template tell-k/reforge --clone
cd reforge-private
claude        # codex、copilot などでもよい
```

```
> reforge の初期設定をして
```

あとは `reforge-setup` の skill が進める。リポジトリが非公開であることを確かめ、Mac を調べ、結果を一緒に確かめ、同意を得てからコミットと push をして、最後に次にやるとよいことを提案する。新しい Mac では、自分の非公開リポジトリを clone して同じことを頼むと、今度は環境の適用が始まる。

## AI エージェント向けの skill

このリポジトリのスクリプト（`capture.sh` など。「手で進める」で説明する）は、機械的にできることしかしない。「この cask は本当に同じアプリか」「言語のバージョン管理は何を使っているか」「自作の常駐処理をどう引き継ぐか」のような判断は、コーディングエージェントに任せられるように手順を skill として置いてある。

| skill | やること | 頼み方の例 |
|---|---|---|
| `reforge-setup` | 初期設定。リポジトリを非公開にしてから調べ（新しい Mac では適用し）、次にやるとよいことを提案する | 「reforge の初期設定をして」 |
| `reforge-capture` | Mac を調べてリポジトリに反映する。`capture.sh` が見ないものも調べ、必要なスクリプトを書き足す | 「Mac の状態を調べて記録して」 |
| `reforge-apply` | 新しい Mac に適用し、失敗したものを調べる | 「この Mac をセットアップして」 |
| `reforge-check` | Mac とリポジトリのズレを報告する。何も変更しない | 「ズレを確認して」 |
| `reforge-report` | どのチェックが通っていて何が違うかを示す HTML を開く。何も変更しない | 「状況を見せて」 |

skill の本体は `.agents/skills/` にある。英語で書いてあり、エージェントには使う人の言語で答えるよう指示してある。

| ツール | 読む場所 |
|---|---|
| Codex CLI、GitHub Copilot CLI、Antigravity CLI、Kiro CLI | `.agents/skills/` |
| Claude Code | `.claude/skills/`（`.agents/skills/` へのシンボリックリンク） |
| skill に対応していないツール | `AGENTS.md`（同じ手順への案内を書いてある） |

## 手で進める

コーディングエージェントを使うなら、この節は読まなくてよい。上の skill が同じことをすべて行う。ここでは同じ手順を手で進める。

### 0. 自分用のリポジトリを作る

GitHub で[このリポジトリのページ](https://github.com/tell-k/reforge)の上にある **Use this template** → **Create a new repository** を押し、**Private** を選んで作ったリポジトリを clone する。

```bash
git clone <自分の非公開リポジトリの URL> ~/reforge
cd ~/reforge
```

[GitHub CLI](https://cli.github.com/) があれば、コマンドでも同じことができる。

```bash
gh repo create reforge-private --private --template tell-k/reforge --clone
cd reforge-private
```

### 1. いまの Mac で調べる

環境をリポジトリに記録する。Mac の状態が変わったら、そのつど実行し直す。

```bash
make capture
```

次のファイルが書き出される。Mac の側は変更しない（chezmoi が無いときだけ `brew install chezmoi` を実行する）。

| ファイル | 中身 |
|---|---|
| `Brewfile` | 初回は、Homebrew で入れたもの（formula、cask、App Store のアプリ、VS Code の拡張など）。手で入れたアプリのうち同じ名前の cask があるものは、末尾にコメントで足される |
| `home/dot_*` など | `dotfiles.list` に書いた設定ファイルのうち、実在するもの |
| `ghq.dump` | 初回は、[ghq](https://github.com/x-motemen/ghq) で管理しているリポジトリの URL（ghq があるときだけ） |
| `CAPTURE.md` | 調べた結果のまとめ。手で入れたアプリ、取り込まなかった dotfiles、秘密情報らしき行の場所 |

`CAPTURE.md` を読み、`git diff` で中身を確かめてからコミットして push する。何度実行してもよい。

`Brewfile` と `ghq.dump` は、一度できたら自分で編集してよい。並べ替えても、コメントを足してもよい。2 回目からの capture は、この 2 つを書き換えず、違いだけを報告する。

- **入っているが `Brewfile` にないもの**: 末尾にコメントで足される。残すものだけ `#` を外す。残さないものはコメントのままにしておくと、次からは足されない。
- **`Brewfile` にあるが入っていないもの**: `CAPTURE.md` に一覧が出る。行は消されない。
- **clone してあるが `ghq.dump` にないもの**: `CAPTURE.md` に一覧が出る。どの Mac にも要るものだけ足す。

編集を捨てて、Mac の状態から 2 つを書き直すには `./scripts/capture.sh --reset` を実行する。

### 2. Mac に適用する

環境を作りたい Mac で実行する。新しい Mac、クリーンインストールしたあとの Mac、同じ環境に揃えたい 2 台目の Mac など。

```bash
git clone <自分の非公開リポジトリの URL> ~/reforge
cd ~/reforge
make bootstrap   # Homebrew と chezmoi を入れて、このリポジトリを登録する
make diff        # 何が変わるかを見る
make apply       # 適用する
make verify      # 入ったかを確かめる
```

`make apply` は次の順に動く。

1. `brew bundle` で Brewfile の中身を入れる
2. 設定ファイルをホームディレクトリに配置する
3. `ghq import` でリポジトリを clone する

## リポジトリにないもの

`make verify` が見つけるのは、リポジトリにあるのに Mac にないもの。逆の向きは次のコマンドで調べる。

```bash
make unmanaged
```

`scripts/unmanaged.sh` が、リポジトリが持っていないパッケージ、アプリ、設定（`~/.*`、`~/.config`、`~/Library/LaunchAgents`）を一覧にする。見るのは名前だけで、ファイルの中身は読まない。何も変更しない。パッケージや cask を一覧から外したいときは、その行を `Brewfile` に足す。コメントにした行でもよい。

夜間ジョブは `--record` を付けて動かす。前回より増えたものを `~/.local/state/reforge/unmanaged.tsv`（Mac ごと。リポジトリには入らない）に記録し、1 つにつき 1 回だけ macOS の通知で知らせる。初回は記録だけする。

## 状況のレポート

```bash
make report
```

`scripts/report.sh` が、その場かぎりの HTML を書き出してブラウザで開く。`verify` が通っているか、通っていないチェックはどれで何が原因か（入っていないもの、内容が違う設定ファイル、clone していないリポジトリ）、Mac にあってリポジトリにないもの、夜間ジョブの状態、`chezmoi doctor` の結果が分かる。1 分ほどかかる。何も変更しない。

HTML はリポジトリではなく一時ディレクトリに書き出す。使っているソフトやリポジトリの名前が載るので、公開しないこと。

ページは英語で出る。`./scripts/report.sh --lang ja` で日本語になる。エージェントに頼んだときは、`reforge-report` の skill が、エージェントとやりとりしている言語で出す。文面は `scripts/report.lang/<言語>.txt` にある。ファイルがまだ無い言語は、エージェントが `en.txt` を写して訳す。

## 夜間ジョブ（任意）

毎晩、Mac を最新にしてチェックさせることができる。既定では無効。`reforge-setup` が、有効にするか、何時に動かすかを聞く。自分で有効にすることもできる。

```bash
./scripts/nightly.sh enable 04:00               # 毎晩 4:00 に Homebrew のパッケージを更新してからチェックする
./scripts/nightly.sh enable 04:00 --no-upgrade  # チェックだけ行う
./scripts/nightly.sh status
./scripts/nightly.sh disable
```

ジョブは毎晩、`brew update`、`brew upgrade --formula`、`brew cleanup` を実行し（`--no-upgrade` のときは省く）、続けて `chezmoi doctor`、`./scripts/verify.sh`、`./scripts/unmanaged.sh --record` を実行する。出力は `~/Library/Logs/reforge-nightly.log` に書かれ、チェックが失敗したときと、リポジトリにないものが増えたときに macOS の通知が出る。その時刻に Mac が起きている必要がある。

設定は `nightly.conf` に保存される。コミットしておくと、このリポジトリから環境を作るどの Mac にも、`make apply` で同じジョブが登録される。

ジョブは、登録したときのターミナルの `PATH` を使う。入っているコマンドを夜間のチェックが見つけられないとき（nvm で Node のバージョンを変えたあとや、シェルの設定を読み込む前に登録した新しい Mac など）は、新しいターミナルで `./scripts/nightly.sh sync` を実行する。

## 引き継がないもの

`capture.sh` は次のものを見ない。必要なら `reforge-capture` に頼むか、手でスクリプトを足す。

- 秘密情報（SSH の鍵、トークン、`.env`、各種の認証情報）。別の安全な方法で移す
- アプリの中のデータとサインインの状態
- 言語のバージョン管理（mise、rbenv、nvm など）で入れたもの
- macOS の設定（Dock、キーボード、Finder など）
- `~/Library/LaunchAgents` に置いた自作の常駐処理
- `/Applications` にあって cask が見つからなかったアプリ（`CAPTURE.md` に一覧が出る）

## カスタマイズ

### 取り込む設定ファイルを増やす

`dotfiles.list` にホームディレクトリからの相対パスを足して、`make capture` をやり直す。

### 処理を足す

Homebrew で入れるものは Brewfile、設定ファイルは dotfiles が受け持つ。それ以外に、新しい Mac で**実行しておきたいこと**はスクリプトにする。新しい Mac を次のようにしたいときに足す。

- 言語のバージョンを同じにする（mise、rbenv、nvm など）
- グローバルに入れたコマンドを同じにする（`npm -g`、`pipx`、`cargo install` など）
- macOS の設定を同じにする（Dock、キーリピート、Finder。`defaults write`）
- 同じ常駐処理を動かす（`~/Library/LaunchAgents` に置いた自作のもの）
- dotfiles のリポジトリを clone して適用する
- サービスを設定する（nginx、dnsmasq など）

#### エージェントに頼む

引き継ぎたいことをそのまま伝える。`reforge-capture` の skill がいまの Mac の状態を調べてスクリプトを書き、何が実行されるかを見せる。

```
> Node と Ruby のバージョンを新しい Mac に引き継いで
> Dock とキーリピートの設定を、新しい Mac でも同じにして
> npm でグローバルに入れたものを、新しい Mac にも入れて
> 自作の launchd のジョブを、新しい Mac にも登録して
> dotfiles のリポジトリを clone して、セットアップまで実行するようにして
```

何を引き継ぐとよいか分からないときは、「ほかに新しい Mac に引き継いだほうがいいものはある？」と聞くと、エージェントが見つけたものを一覧にする。

#### 手で書く

スクリプトは chezmoi の `run_onchange_` スクリプトにして、`home/` ディレクトリに置く。`make apply` で初回に実行され、そのあとは中身が変わったときだけ実行される。

```
home/run_onchange_before_NN-<名前>.sh.tmpl   設定ファイルを配置する前に実行
home/run_onchange_after_NN-<名前>.sh.tmpl    設定ファイルを配置した後に実行
```

| 使うもの | どういう処理か | 例 |
|---|---|---|
| `before_` | 何かをインストールする処理。設定ファイルが届く前に済ませたい処理 | 言語のバージョンを入れる、グローバルのパッケージを入れる |
| `after_` | 設定ファイルが配置されていないとできない処理 | リポジトリに置いた plist の launchd ジョブを登録する、`defaults` を適用する、git の設定が要るリポジトリを clone する |

- `NN` は、`before_` の中、`after_` の中での順番を決める。`before_01` が `brew bundle` なので、Homebrew で入れたものを使う処理は `before_02` 以降にする。
- 2 回実行しても同じ結果になるように書く。スクリプトを編集するたびに、もう一度実行される。
- 別のファイルが変わったときに実行し直したい場合は、既存のスクリプトと同じように、そのファイルのハッシュをコメントに埋め込む。

```bash
{{ $root := dir .chezmoi.sourceDir -}}
# Brewfile hash: {{ include (joinPath $root "Brewfile") | sha256sum }}
```

`$root` はリポジトリの一番上を指す。`home/` の中のファイルは、名前だけで include できる。

`make apply` の前に、`make diff` で何が実行されるかを確かめる。

## ファイル構成

```
README.md, README.ja.md, LICENSE, AGENTS.md, Makefile

Brewfile         Homebrew で入れるもの                         初回の capture が書き出す。あとは自分で編集する
ghq.dump         リポジトリの一覧                              初回の capture が書き出す。あとは自分で編集する
CAPTURE.md       前回の capture の結果                         capture が書き出す
dotfiles.list    取り込む設定ファイルの一覧                    自分で編集する
nightly.conf     任意の夜間ジョブの設定                        scripts/nightly.sh で変える

scripts/         道具
  capture.sh       いまの Mac を調べて、上のファイルを書き出す
  bootstrap.sh     環境を作る Mac で最初に 1 回実行する
  verify.sh        リポジトリの内容どおりになっているかを確かめる
  unmanaged.sh     Mac にあるのにリポジトリにないものを一覧にする
  report.sh        チェックの結果を示す HTML を開く
  report.lang/     そのページの文面。言語ごとに 1 ファイル
  nightly.sh       任意の夜間ジョブ

home/            chezmoi がホームディレクトリに適用するもの
  dot_* など       設定ファイル。capture が書き出す
  run_onchange_before_01-brew-bundle.sh.tmpl    brew bundle（Brewfile が変わったとき）
  run_onchange_after_01-import-repos.sh.tmpl    ghq import（ghq.dump が変わったとき）
  run_onchange_after_02-nightly.sh.tmpl         夜間ジョブの登録と解除（nightly.conf が変わったとき）
  .chezmoi.toml.tmpl                            chezmoi の設定（このリポジトリの場所を記録する）

.chezmoiroot     chezmoi のソースが home/ であることを示す
.agents/skills/  AI エージェント向けの手順（.claude/skills はここへのリンク）
```

## 経緯

reforge の前身は [blister-pack](https://github.com/tell-k/blister-pack)。Ansible の playbook で Mac をプロビジョニングし、Serverspec で結果を確かめる雛形だった。考え方は記事「[Macの開発環境構築(Ansible + Serverspec + Travis CI)](https://qiita.com/tell-k/items/a449f60ad3494fda00fa)」にまとめてある。reforge は同じことを Brewfile、chezmoi、シェルスクリプトで行い、いまの Mac を調べる手順とエージェント向けの skill を加えた。

## 作者

tell-k \<ffk2005 at gmail.com\>

## ライセンス

[MIT](LICENSE)
