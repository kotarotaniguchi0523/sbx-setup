# sbx 共通環境 セットアップ

Docker Sandboxes (sbx) のテンプレートと共通設定。Skill はすべて **APM（Agent Package Manager）経由**。
入口は **`sbx env`**（宣言的ファイル + 1コマンド）で、ビルドから sbx への取り込みまで一気通貫。

## AnyProjects 連携（実験中・マージ保留）

**本採用の判断が済むまで、この変更をマージしないでください。**

macOS で `tools/sbx-up.sh` を使うと、Sandbox 名ごとに T3 Code と Codex の保存先を分けます。
`sbxenv.mac.yaml` の相対パスはリポジトリを `~/ghq/github.com/<owner>/<repo>` に置く前提です。
別の場所で使う場合は、作成前に `plan` でマウント元を確認してください。

- `~/.local/state/sbx/<name>/t3/anyprojects/app/server/cli.js` を配置済みの環境だけ、起動時に AnyProjects Kit を追加します。サーバー本体、Linux 用の依存関係、認証情報は同梱しません。
- 既存の Sandbox では `tools/anyprojects-start.sh <name>` で起動と接続を確認できます。SSH の接続先は `<name>.sbx` です。
- 履歴は同じマウント内の `anyprojects/data` に残ります。再作成時は同じ名前と保存先を使い、複数のサーバーで同じデータベースを開かないでください。保存先を削除した場合に備え、必要なデータは別途バックアップしてください。

本採用前に、使い捨ての環境で削除・再作成後の会話の復元、エージェントへの送信、サーバーの配布・更新手順を確認します。

## 構成

```
sbx-setup/
├── sbxenv.yaml             # 入口（共通 = Windows 版）。agent / template（GHCR）
├── sbxenv.claude.yaml      # Claude Code 用の追加レイヤー（GHCR の claude テンプレート＋会話保持 mixin）
├── sbxenv.codex.yaml       # Codex 用の追加レイヤー（GHCR の codex テンプレート＋会話保持 mixin）
├── sbxenv.mac.yaml         # macOS 版の追加レイヤー（ホスト専用の MCP・ホストのスキルなど）。sbxenv.yaml の後に重ねる
├── kits/ssh-agent/         # ホストの SSH エージェント（1Password）を転送する mixin kit（macOS 版で使用）
├── kits/host-skills/       # ホストのグローバル Skill（読み取り専用マウント）を起動時にリンクする mixin kit（macOS 版で使用）
├── kits/git-identity/      # ホストの Git の user.name / user.email だけを渡す mixin kit（共通）
├── kits/agent-tools/       # Context7・Exa の通信許可だけの mixin kit（共通）
├── kits/codex-sessions/    # Codex の会話ログをホストに置く mixin kit（claude agent で Codex を併用する場合）
├── kits/opencode-sessions/ # OpenCode v2 の会話（opencode.db）をホストに置く mixin kit（共通。公式の無い分の代替）
├── docker-bake.hcl         # ローカル並列ビルド（テンプレート開発時のみ）
├── flake.nix / flake.lock  # 依存を Nix 管理（CLI 一式・Node.js 26）
├── common-opencode/        # OpenCode 用 kit（Dockerfile 内で pstack 変換）
├── common-codex/           # Codex 用 kit
├── common-claude/          # Claude Code 用 kit（Claude Code 本体は base テンプレート同梱のものを使用）
├── pstack-opencode/        # 本家 pstack を OpenCode 向けに変換する APM パッケージ
│   ├── tools/convert.mjs            # git（sparse・shallow）で本家を取得し .apm/ を生成
│   ├── tools/templates/AGENTS.md    # routing（opencode/AGENTS.md の元）
│   └── opencode/AGENTS.md           # routing（生成物）
├── tools/                  # sisakulint / portable Go / npm・OpenCode 固定 / flake 更新スクリプト
├── docs/nix.md             # Nix 方針と sbx への影響
├── .github/workflows/      # build / sisakulint / nix / nix-lock / nix-tools-update / pstack-update
├── lefthook.yml            # ローカル Git hooks（betterleaks / sisakulint）
└── renovate.json
```

- `.apm/` は**コミットする**（本家更新を PR でレビューでき、ビルドは再生成するため決定的）。
- `.tools/`、`tools/npm/**/node_modules`、`*.tar`、`.cache/` はコミットしない。

## 決定事項

| 項目 | 決定 |
|------|------|
| 入口 | `sbx env run` / `sbx env create`（Windows: `sbxenv.yaml` / macOS: `sbxenv.yaml` + `sbxenv.mac.yaml`。Claude Code は `sbxenv.claude.yaml`、Codex は `sbxenv.codex.yaml` を重ねる） |
| エージェント | **OpenCode v2**（公式インストーラ。Docker 自身の `sbx/opencode` workload と同じ配布経路。sbx 0.54+ は v2 が標準）既定 / codex（`--env-arg agent=codex`）/ Claude Code（`--env-arg agent=claude`。本体は base テンプレート `docker/sandbox-templates:claude-code-docker` 同梱のもの。中で Docker が動く） |
| MCP | context7 / **artifactshare**・**exa**（リモート, OAuth）/ **repo-knowledge**（ホストで stdio 実行）。いずれも sbx MCP gateway 経由で全サンドボックス共通 |
| CLI | git/gh, uv, mise, nix, cf, difit, waza, apm, agent-browser, ax, depgraph, node/npm（**Node.js 26（公式ビルド）+ npm 12**） |
| 依存管理 | **Nix**（`flake.nix` の `bundle`）＋ npm のみ `package-lock`（`npm ci`） |
| Skill | テンプレートには APM で焼き込み。macOS ではホストのグローバル Skill も読み取り専用で読み込む（`kits/host-skills`。sbx skills ストアは使わない） |
| pstack | OpenCode: ビルド時に本家 `cursor/plugins/pstack` を変換。Claude Code（macOS）: ホストの mac-host-setup が入れたプラグインを読み取り専用でマウント（`sbxenv.mac.yaml`） |
| 変換の実行 | **sbx テンプレートのビルド内**（Dockerfile 内で `node tools/convert.mjs`） |
| ビルド/取り込み | CI（`build.yml`）が GHCR に公開し、sbx が作成時に直接 pull（`pullPolicy: always`）。ローカルでは build しない |
| CI | **GitHub Actions**（build[必須] / sisakulint / nix / nix-lock / nix-tools-update / pstack-update cron） |
| routing | `~/.config/opencode/AGENTS.md`（常設指示） |
| サイト許可 | 現状維持 + brew/nix/cloudflare |
| 署名 | SSH 署名（`gpg.format=ssh`）。ruleset で**署名コミット必須** |
| 不採用 | PowerShell / WSL / actrun / Docker Compose |

## 利用ツール / リポジトリ

このリポジトリ（**<https://github.com/kotarotaniguchi0523/sbx-setup>**）で使うツールと配布元。

| ツール | 用途 | 提供元 | URL |
|---|---|---|---|
| Nix / nixpkgs | 依存管理 | flake | https://github.com/NixOS/nix · https://github.com/NixOS/nixpkgs |
| mise | ランタイム管理 | 公式イメージ（jdxcode/mise） | https://github.com/jdx/mise |
| APM (apm-cli) | Skill 管理 | Nix | https://github.com/microsoft/apm |
| pnpm | パッケージ管理 | 公式イメージ（ghcr.io/pnpm/pnpm） | https://github.com/pnpm/pnpm |
| agent-browser | ブラウザ操作 | Nix | https://github.com/vercel-labs/agent-browser |
| obscura | ヘッドレスブラウザ（agent-browser の engine） | Nix | https://github.com/h4ckf0r0day/obscura |
| ffmpeg | 録画（agent-browser record） | Nix | https://ffmpeg.org |
| fd | ファイル検索 | Nix | https://github.com/sharkdp/fd |
| typos | スペル検査 | Nix | https://github.com/crate-ci/typos |
| lefthook | Git hooks | Nix / host | https://github.com/evilmartians/lefthook |
| betterleaks | シークレット検査 | host（Windows: winget / macOS: mac-host-setup） | https://github.com/betterleaks/betterleaks |
| sisakulint | GH Actions SAST | 自前導出 | https://github.com/sisaku-security/sisakulint |
| waza | agent eval | 自前導出 | https://github.com/microsoft/waza |
| ax | HTTP クライアント | 自前導出 | https://github.com/yusukebe/ax |
| depgraph | 依存グラフ CLI / 読み取り専用 MCP | 自前導出 | https://github.com/TamaT-LLC/depgraph-cli |
| repo-knowledge-mcp | PR レビュー知見の MCP | npm（ホストで `npx` 実行） | https://github.com/TamaT-LLC/repo-knowledge-mcp |
| Artifact Share | 成果物の共有（リモート MCP） | artifactshare.com | https://artifactshare.com |
| cf | Cloudflare CLI | npm | https://github.com/cloudflare/cf |
| difit | diff ビューア | npm | https://github.com/yoshiko-pg/difit |
| pstack（本家） | 変換元 | 上流 | https://github.com/cursor/plugins |
| Docker Sandboxes (sbx) | 実行基盤 | Docker | https://docs.docker.com/ai/sandboxes/ |
| Renovate | 依存更新 | Mend App | https://github.com/renovatebot/renovate |

- 一覧は**このリポジトリで追加・管理しているもの**のみ。base イメージ（`docker/sandbox-templates`）が元から提供する **エージェント（opencode / codex / claude）・jq / ripgrep / gh / uv・python / git / curl** は除外（base は digest ピンなので据え置き）。
- **Node.js / npm は1系統のみ**: base が持つ Node（claude-code は apt の nodejs/npm、codex / opencode は `/usr/local` の公式 Node）はビルド時に削除し、Nix で取り込んだ **Node.js 26 の公式ビルド**（nodejs.org の tarball を SHASUMS256 で固定。nixpkgs の v26 は版が遅れるため）＋ `/usr/local` に入れた **npm 12** だけを PATH に置く（`which -a node` / `which -a npm` が1件であることをビルドで検証）。
- **pnpm**: ワークスペースは virtiofs で symlink 不可のため、`pnpm` を**薄いラッパー**で包み、**pnpm 実行時だけ** `PNPM_CONFIG_NODE_LINKER=hoisted` ＋ `PNPM_CONFIG_PREFER_SYMLINKED_EXECUTABLES=false` を当てる。`PNPM_CONFIG_*` は **pnpm 専用の環境変数名前空間**で、pnpm 専用のグローバル設定ファイルは置かない → npm / yarn / Go / uv / 他言語には**一切関与しない**。

## 実行（入口は `sbx env`）

Windows / macOS どちらのホストでも同じ手順で使える（コマンド例は Windows は `bat`、macOS は `zsh`）。
ホスト側に必要なツール（Docker Desktop・sbx・lefthook・betterleaks 等）の導入は、このリポジトリではなく
ホストのセットアップ（Windows: `win-host-setup` / macOS: `mac-host-setup`）が担う。

**どこからでも（パス指定なし）**:

```sh
sbx env run
```

`~/.sbxenv.yaml`（ユーザー既定）を読み、**カレントディレクトリをワークスペースにマウント**して、
GHCR の最新テンプレートを pull してサンドボックスを作成するまでを1コマンドで行う（ローカルでは build しない）。
サンドボックス名は自動（`<agent>-<workspace-basename>`）。

opencode / codex / Claude Code を切り替えたい場合は、リポジトリ同梱のパラメータ付きファイルを使う:

```bat
sbx env run sbx-setup\sbxenv.yaml --name common-opencode --env-arg workspace=%USERPROFILE%\projects
sbx env run sbx-setup\sbxenv.yaml sbx-setup\sbxenv.codex.yaml --name common-codex ^
  --env-arg workspace=%USERPROFILE%\projects
sbx env run sbx-setup\sbxenv.yaml sbx-setup\sbxenv.claude.yaml --name common-claude ^
  --env-arg workspace=%USERPROFILE%\projects
```

macOS は共通ファイルの**後に** `sbxenv.mac.yaml` を重ねる（sbx がファイル順にマージし、`mcp.servers` などのリストは追記される）。
`sbxenv.mac.yaml` にはホストでしか動かないもの（repo-knowledge MCP・1Password・ホストのプラグインとスキルの読み取り専用マウント）だけを置き、テンプレートイメージには何も足さない。

```zsh
# macOS
sbx env run sbx-setup/sbxenv.yaml sbx-setup/sbxenv.mac.yaml --name common-opencode --env-arg stateName=common-opencode \
  --env-arg workspace=$HOME/projects
sbx env run sbx-setup/sbxenv.yaml sbx-setup/sbxenv.mac.yaml sbx-setup/sbxenv.codex.yaml \
  --name common-codex --env-arg stateName=common-codex --env-arg workspace=$HOME/projects
sbx env run sbx-setup/sbxenv.yaml sbx-setup/sbxenv.mac.yaml sbx-setup/sbxenv.claude.yaml \
  --name common-claude --env-arg stateName=common-claude --env-arg workspace=$HOME/projects
```

`create` / `exec` / `rm` も同じファイルを同じ順で渡す。

未アタッチで作成だけなら `sbx env create --force ...`、削除は `sbx env rm ...`。

- いずれのファイルも `sandboxOptions.skills: off`（sbx の共有 skills ストアを使わない。sbx v0.51 はストアを `~/.claude/skills` の上に読み取り専用でマウントし、APM で焼き込んだ skills が見えなくなるため。ホストの Skill は下記「ホストのグローバル Skill」の方法で読み込む）。
- イメージ更新は `sbx env rm` → `sbx env run`（同じファイル・同じ `--name`）で作り直す。既存のサンドボックスには反映されない。

## 会話の保持（Claude Code / Codex / OpenCode / Antigravity）

`sbxenv.claude.yaml` を重ねると公式 mixin `docker.io/sbx/claude-sessions:1.0.0` が付き、`~/.claude/{projects,sessions,todos,shell-snapshots,statsig}` が sbx 管理のホスト側ディレクトリに保存される。作り直しても `/resume` で続きから再開できる。
`sbxenv.codex.yaml` も同様に公式 mixin `docker.io/sbx/codex-sessions:1.1.0` で `~/.codex/{sessions,archived_sessions}` をホスト側に保存する（認証・設定は移さない）。
どちらの公式 mixin もそのエージェントを要求するため共通ファイルには置かない。
OpenCode 用の公式 sessions mixin はまだ無いので、共通ファイルにローカル mixin [`kits/opencode-sessions`](kits/opencode-sessions/opencode-sessions.yaml) を入れてある。OpenCode v2 の会話 DB（`~/.local/share/opencode/opencode.db` + WAL/SHM）と `storage/session_diff` をホスト側に symlink で保持し、作り直しても会話が消えない（認証 `auth.json` と設定 `opencode.json` は sandbox 内に留める）。

- `common-claude` イメージには `common-claude/mise.toml` で **Codex (`codex`)** と **Antigravity (`agy`)** も `mise`（`aqua` バックエンド）経由で同梱しており、1 つのサンドボックス内の T3 Code から Claude / Codex / Antigravity を併用できる（`~/.local/bin/{codex,agy}` が mise shim へリンクされているため、サンドボックス内で `mise upgrade codex agy` すれば再ビルドなしで更新できる）。
- `agent: claude` のサンドボックスで Codex の会話ログも残したい場合は、ローカル mixin [`kits/codex-sessions`](kits/codex-sessions/codex-sessions.yaml) とサンドボックスごとの `mounts: { /home/agent/codex-history: <host dir> }` を重ねる（公式 `codex-sessions` と同じく `sessions` / `archived_sessions` のみ永続化し、認証・設定は残さない）。
- T3 Code 経由の Antigravity は会話ログ・認証とも `~/.t3/userdata/providers/antigravity/` に保存されるため、[`kits/t3-state`](kits/t3-state/t3-state.yaml)（`/home/agent/.t3`）でそのまま永続化される。

## ホストのグローバル Skill（macOS 版のみ）

ホストの mac-host-setup が配置したグローバル Skill（`~/.claude/skills` = Claude Code、`~/.agents/skills` = Codex）を、サンドボックスから**読み取り専用**で使う。

- `sbxenv.mac.yaml` の `additionalWorkspaces` が2つのディレクトリを `/opt/host-skills/.claude/skills` / `/opt/host-skills/.agents/skills` に `readOnly: true` でマウントする（ホームからの相対配置を保つので、`~/.claude/skills/x -> ../../.agents/skills/x` のような相対 symlink も解決する）。サンドボックスからホストの Skill は書き換えられない。
- `kits/host-skills`（mixin）の起動フック（毎回の起動時、agent ユーザー）が、各 Skill をサンドボックスの `~/.claude/skills` と `~/.agents/skills` に symlink する。Claude Code・Codex・OpenCode（両方を互換パスとして読む）がそのまま見つける。
- **テンプレートに焼き込んだ Skill が優先**（同じ名前のホスト Skill はリンクしない）。焼き込み版はイメージ内の CLI（agent-browser など）の版と対応しているため。
- ホスト専用の Skill はリンクしない（kit の `exclude` 引数。既定: `agent-desktop agent-desktop-macos artifactshare kanary nushell openpath`）。macOS アプリ・ホストのツールが前提のもの、`nu` がイメージに無いもの、サンドボックス内で CLI ログインを促す artifactshare（中では MCP を使う）。`SKILL.md` の無いディレクトリ（Claude の `synced` など）も対象外。変えるときは `kits: - source: ./kits/host-skills` に `args: { exclude: "..." }` を付ける。
- ホストでの編集はすぐ見える。追加・削除はサンドボックスの再起動（`sbx stop` → 再接続）でリンクが作り直される。
- sbx の skills ストア（`sandboxOptions.skills: readonly` + `sbx skills import`）は使わない。ストアが `~/.claude/skills` 全体を覆って焼き込み Skill を隠し、中身も import 時点のコピーで古くなるため。`host-mount@1` も読み取り専用にできないため使わない。
- Windows（`sbxenv.yaml` 単体）には影響しない。Antigravity 用（`~/.gemini/antigravity-cli/skills`）はこのリポジトリに Antigravity のサンドボックスが無いのでマウントしない。

## ホストと共有するもの / しないもの

| 項目 | 状態 | 理由 |
|---|---|---|
| グローバル Skill | macOS: 読み取り専用で共有（上記） | |
| Claude Code プラグイン（pstack） | macOS: 読み取り専用で共有（`/opt/host-claude-plugins`） | |
| Git の user.name / user.email | 共有（`kits/git-identity`、`git-identity@1`） | 名前とメールだけ。`.gitconfig` 本体・認証・署名鍵は渡らない。未設定のホストでは付かずに起動 |
| SSH エージェント | macOS: git の署名と `git@github.com` だけ | 鍵はホストに残る |
| GitHub / Cloudflare / Doppler のトークン | ホストのプロキシが注入 | 値はサンドボックスに入らない |
| MCP（artifactshare / exa / repo-knowledge） | sbx MCP gateway | 認証はホスト側 |
| 会話（Claude Code / Codex） | 公式 sessions mixin | |
| 会話（OpenCode v2） | ローカル mixin（[`kits/opencode-sessions`](kits/opencode-sessions/opencode-sessions.yaml)）。DB（opencode.db + WAL/SHM）と session_diff のみ | 公式の opencode-sessions が無いため。認証（`auth.json`）は移さない |
| sbx skills ストア | 使わない | 焼き込み Skill を隠す・コピーが古くなる |
| ホストの `~/.claude/settings.json` / `CLAUDE.md` / `~/.codex/config.toml` | 共有しない | ホスト専用のパス・hook・権限設定を含み、中で壊れるか権限を広げる |
| パッケージキャッシュ（npm / uv / nix） | 共有しない | 共有できるのは書き込み可能な `host-mount@1` だけで、別のサンドボックスへの汚染経路になる |
| クリップボード（`clipboard.imagePaste` / `textCopy`） | 既定の off のまま | ホストのクリップボードの秘密を読める・ホストへ書ける。ホスト全体の設定（`sbx settings`）なのでこのリポジトリでは変えない |

## 手動でビルド / 取り込みする場合（テンプレート開発時）

通常は不要。ローカルで作ったテンプレートを試すときだけ使い、`--env-arg template=common-claude:dev --env-arg pullPolicy=never` で指定する。

```bat
cd sbx-setup
docker buildx build -f common-opencode\common-opencode.yaml -t common-opencode:dev .
docker buildx build -f common-codex\common-codex.yaml       -t common-codex:dev    .
docker buildx build -f common-claude\common-claude.yaml     -t common-claude:dev   .
docker image save common-opencode:dev common-codex:dev common-claude:dev -o "%TEMP%\templates.tar"
sbx template load "%TEMP%\templates.tar"
sbx template ls
```

```zsh
# macOS
cd sbx-setup
docker buildx bake
docker image save common-opencode:dev common-codex:dev common-claude:dev -o "${TMPDIR:-/tmp}/templates.tar"
sbx template load "${TMPDIR:-/tmp}/templates.tar"
sbx template ls
```

> build context はリポジトリ直下（`.`）。Dockerfile が `flake.nix` / `flake.lock` を参照するため。

## サンドボックスを作る（補足）

`sbx env` 以外の入口:

```bat
REM GHCR のテンプレートで直接起動（ビルドしない。会話保持 kit は付かない）
sbx run -t ghcr.io/kotarotaniguchi0523/common-opencode:dev opencode %USERPROFILE%\projects
sbx run -t ghcr.io/kotarotaniguchi0523/common-codex:dev    codex    %USERPROFILE%\projects
sbx run -t ghcr.io/kotarotaniguchi0523/common-claude:dev   claude   %USERPROFILE%\projects

REM TUI ダッシュボード（作成/一覧/attach）。テンプレート選択が出れば上記の :dev を選ぶ
sbx tui
```

```zsh
# macOS
sbx run -t ghcr.io/kotarotaniguchi0523/common-opencode:dev opencode $HOME/projects
sbx run -t ghcr.io/kotarotaniguchi0523/common-codex:dev    codex    $HOME/projects
sbx run -t ghcr.io/kotarotaniguchi0523/common-claude:dev   claude   $HOME/projects
sbx tui
```

## APM で導入される Skill

外部 Skill の更新は `.github/workflows/apm-update.yml` が毎日12:30（日本時間）に確認する。
`apm outdated` の結果を実行ログに残し、`apm update --yes` で既定ブランチの最新コミットと
内容ハッシュを解決する。変更があれば `chore/apm-update` の同じPRを作成・更新し、
APM + SkillSpector の検証結果を添付する。`GITHUB_TOKEN` で作ったPRは通常のPRイベントを
発火しないため、必須の `build` は明示的に起動する。手動実行は
`gh workflow run apm-update.yml`。失敗時は Actions の `apm-update` ログを確認する。

Renovate の APM manager は `#<ref>` のない依存をスキップするため、このプロジェクトの
既定ブランチ追従は上記ワークフローが担当する（https://docs.renovatebot.com/modules/manager/apm/）。

| パッケージ | 形 | 対象 | skills |
|---|---|---|---|
| `pstack-opencode` | ビルド内生成（ローカル `/opt`） | opencode | 58 |
| `mizchi/explainer` | GitHub 依存 | opencode / codex / claude | 5 |
| `nanaism/yomiyasu` | GitHub 依存 | opencode / codex / claude | 1 |
| `vercel-labs/agent-browser` | GitHub 依存 | opencode / codex / claude | 1 |
| `yusukebe/ax` | GitHub 依存 | opencode / codex / claude | 1 |
| `microsoft/waza` | GitHub 依存 | opencode / codex / claude | 3 |
| `microsoft/apm`（`apm-usage`） | GitHub 依存（パス指定） | opencode / codex / claude | 1 |

配置先: opencode → `~/.config/opencode/skills/`（agents は `~/.config/opencode/agents/`）、
codex → `~/.agents/skills/`、claude → `~/.claude/skills/`。

### pstack の変換（自動・決定的）

`pstack-opencode/tools/convert.mjs` が git の sparse・shallow fetch（`pstack/` と、pstack 本文が使うよう指示する
`cursor-team-kit` の `deslop`・`control-cli`・`control-ui` のみ。`SOURCE.json` の commit 固定）で
本家を**バイト単位でそのまま**取得し、frontmatter 正規化・Cursor 専用フィールド除去・**本文の Claude ツール名／パス置換**・
`references/opencode-tools.md` 注入・agents の subagent 化・routing 生成を行って `.apm/` を出力する。
モデル名（`opus`/`grok`）や `/loop`、`subagent_type` は複合IDを壊すため残置し、対応表で読み替える。
scripts や lock ファイルなど `.md` 以外は無変換でコピーする（以前の Repomix 取得は lock / `.dot` を落とし末尾改行を削るため廃止）。
`.apm/` は上流のミラーなので Renovate の更新対象外（`renovate.json` で無効化）。

`pstack-update` は上流 commit ではなく **取得対象ディレクトリごとの tree ID**（`SOURCE.json` の `trees`）を比較するため、
`cursor/plugins` の無関係なプラグインだけが更新された日は PR を作らない（上記3 skill の更新は検知する）。

## ネットワーク許可

サンドボックスの許可ホストは **kit 記述子**（`common-opencode/common-opencode.yaml` /
`common-codex/common-codex.yaml` / `common-claude/common-claude.yaml` の `network-policy` capability）で宣言する。
`sbxenv.yaml` には書けない（`network:` は未知フィールド）。

既定で許可:
- `github.com` / `api.github.com` / `uploads.github.com` / `raw.githubusercontent.com` / `objects.githubusercontent.com` / `release-assets.githubusercontent.com` / `codeload.github.com`（gh・APM・git・`depgraph mcp setup` のリリース取得）
- `api.cloudflare.com`（`cf`）
- `cache.nixos.org` / `nixos.org`（サンドボックス内の `nix`）
- `registry.npmjs.org`（npm / pnpm）

追加で許可したい場合は host 側で:

```bat
sbx policy allow network "pypi.org:443,files.pythonhosted.org:443"
```

## MCP

MCP サーバーは **sbx の MCP gateway** に登録し、opencode / codex / claude の全サンドボックスで共通に使う。
認証情報はホスト側に置かれ、**サンドボックスにはトークンを入れない**。

```bat
sbx mcp ls   REM context7 / artifactshare / exa / repo-knowledge が並ぶこと
```

| サーバー | 実行場所 | 認証 | 宣言 |
|---|---|---|---|
| context7 | リモート | API キーを `sbx secret set`（平文保存しない） | 手動登録 |
| artifactshare | リモート（`https://artifactshare.com/mcp`） | OAuth。**ホストで1回だけ** `sbx mcp auth artifactshare` | `sbxenv.yaml`（共通） |
| exa | リモート（`https://mcp.exa.ai/mcp`） | OAuth。**ホストで1回だけ** `sbx mcp auth exa` | `sbxenv.yaml`（共通） |
| repo-knowledge | **ホスト**（`npx -y @tamat-llc/repo-knowledge-mcp@<ver>`） | ホストの `gh` ログインをそのまま使う（追加の秘密情報なし） | `sbxenv.mac.yaml`（**macOS のみ**） |

### Artifact Share

- URL 型の登録は**ホスト全体**に残る（`sbx env rm` でも消えない）。OAuth の更新も gateway が行う。
- サンドボックス内では CLI（`npm exec ... artifactshare`）ではなく **MCP を使う**（CLI 用のトークンをサンドボックスへ入れないため）。

### repo-knowledge-mcp（macOS 版のみ）

- **ホストで動かす**ため、知識ストア（`~/.repo-knowledge/`）はホストに1つ。ホストの Claude Code / Codex と全サンドボックスが同じルールを読み、サンドボックスを消しても知識は残る。
- 前提: ホストに Node.js（22.13+ / 24+）と `gh auth login` 済みの `gh`。上流が Windows 非対応のため **macOS / Linux ホスト専用**。
- 初回は対象リポジトリでホストから guided setup を実行する（TTY が必要。外部送信・reviewer 信頼は既定 `No`）:

  ```zsh
  cd /path/to/repository
  npx -y @tamat-llc/repo-knowledge-mcp@0.4.4 setup
  ```

  蒸留は Provider CLI を使わない **host-assisted**（サンドボックス内のエージェントに `prepare_distillation` → `submit_distillation` を依頼）を推奨。承認（`review`）はホストの TTY で行う。
- **同時に使えるのは1サンドボックスのみ**: ホスト実行（`command`）の MCP は環境ごとの所有になり、別の環境が同じ名前を登録できない（sbxenv には名前をサンドボックスごとに変える変数がない）。2つ目の環境では `sbx env plan` が名前の衝突で止まる。
- 作成直後は承認前のため組み込みがスキップされることがある。`sbx mcp ls` で `ready` を確認してから `sbx mcp load repo-knowledge --sandbox <name>` で読み込む。
- `sbx env` の plan は解決済みの `npx` の実体パスを固定して承認する。ホストの Node を更新してパスが変わると再承認を求められる。
- バージョンは `sbxenv.mac.yaml` に固定し、Renovate（`customManagers`）が追従する。

### depgraph（サンドボックス内）

`depgraph` / `depgraph-mcp` は全テンプレートに焼き込み済み（公式リリースを Nix で hash 検証）。
解析はワークスペースに対して行うため、MCP はサンドボックス内で**リポジトリごとに**登録する:

```sh
cd /path/to/repository
depgraph mcp setup --host claude   # opencode は手動設定、codex は --host codex
depgraph mcp status --host claude
```

登録されるサーバーは読み取り専用で、プロジェクトのコードは実行しない。

## 1Password（macOS 版のみ）

`op` もどの鍵も**イメージには入れない**。ホストの 1Password を sbx 経由で使う（`sbxenv.mac.yaml`）。

### SSH 鍵（git 署名・ssh）

ホストの 1Password SSH エージェントを sbx がサンドボックスへ転送する。エージェント kit（`docker.io/sbx/claude` など）は転送を要求しないため、`kits/ssh-agent`（`ssh-agent@1` だけを要求する mixin）を `sbxenv.mac.yaml` で読み込む。許可は **git の署名と `git@github.com` へのログインだけ**に絞ってある（それ以外の署名要求は拒否）。初回のみホストで:

```zsh
# 1Password アプリ: 設定 → 開発者 →「SSH エージェントを使用」を ON
sbx settings set ssh.agentSocketPath \
  "$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
sbx daemon restart   # 実行中のサンドボックスは停止する
```

- `sbxenv.mac.yaml` の `env`（`GIT_CONFIG_*`）で、サンドボックス内の git が**エージェントの先頭の鍵（`ssh-add -L`）で全コミットに署名**する。個人の鍵やメールはファイルに書かない。
- エージェントが転送されていないとコミットは**失敗する**（署名なしで出ていかない。main は署名必須）。
- 使う鍵は GitHub の **Signing Key** に登録しておく（`gh ssh-key add <pub> --type signing`）。

### API キー

`secrets` の参照先に 1Password を使える（`ref: op://Vault/Item/field`）。ホストの `op`（`/usr/local/bin` など絶対パスの PATH 上）が値を取り出し、sbx のプロキシが注入するので**値はサンドボックスに入らない**。
環境作成時に参照が解決できるか検証されるため、実在するアイテムだけを書く。対応する `bindings`（注入先ドメイン）も `sbxenv.yaml` に宣言する。書式例は `sbxenv.mac.yaml` のコメントを参照。

## GitHub 認証（gh / git）

サンドボックス内で `gh auth login` は不要。ホスト側プロキシが GitHub トークンを `GH_TOKEN` として注入する（opencode/codex/claude 全 descriptor で `github` credential を宣言済み）。

```sh
sbx secret set github --command "gh auth token"
```

## ローカルの安全チェック（Git hooks）

初回のみ `lefthook install` で hooks を有効化する。**ホスト側のみ**で動作し、テンプレートイメージには含めない。

```bat
REM Windows（win-host-setup 未使用時）
winget install --exact --id evilmartians.lefthook --accept-package-agreements
winget install --exact --id Betterleaks.Betterleaks --accept-package-agreements
lefthook install
```

```zsh
# macOS（lefthook / betterleaks は mac-host-setup で導入済みの前提。
# リポジトリの devShell からも使える: nix develop）
lefthook install
```

- **pre-commit**
  - `betterleaks git --staged` … ステージ済みのシークレット漏洩を検査（Gitleaks 作者による後継スキャナ）。
  - `node tools/sisakulint.mjs` … `.github/workflows/**` を変更したときだけ GitHub Actions のセキュリティ解析（OWASP CI/CD Top 10・SAST・taint 解析）。
- **pre-push**
  - `betterleaks git` … リポジトリ全履歴を検査。

### sisakulint は repo 限定で導入

`node tools/sisakulint.mjs` は初回実行時に**`.tools/`（gitignore）内だけ**に導入する。グローバルには何も入れない。

- Go が無ければポータブル Go（`tools/golang.version`）を `.tools/go` へダウンロード
- `go install .../sisakulint@v<tools/sisakulint.version>` で `.tools/bin` にビルド
- バージョンは Renovate が更新（`tools/sisakulint.version` / `tools/golang.version`）
- 手動実行: `node tools/sisakulint.mjs -fix dry-run`（差分確認）/ `-fix on`（自動修正）/ `-init`（設定生成）
- ignore ポリシー: `tools/sisakulint.ignore`

### 個人情報の混入防止

個人情報（Windows ユーザー名・ローカルパス・個人メール等）を **commit / push でブロック**する。

- パターン: `tools/pii.txt`（1行1正規表現、`#` コメント可）
- 検査: `node tools/pii-check.mjs --staged`（pre-commit）/ `node tools/pii-check.mjs`（pre-push, 全トラック対象）
- パターン追加は `tools/pii.txt` に1行足すだけ（パターン定義ファイル自身はスキャン対象外）
- **方針**: 過去コミットの履歴に残った旧表記は**書き換えない**（コミット author メールは公開済みで匿名化にならず、履歴書き換えのコスト/リスクが利得を上回るため）。再発防止はこの hook で行う。

## CI / セキュリティ / 依存更新

- `.github/workflows/build.yml` … opencode / codex / claude を **matrix で並列**ビルド。集約ジョブ `build` が必須チェック。PR はビルドのみ、main はビルド＋ghcr push（**provenance + SBOM** 付き）
- `.github/workflows/sisakulint.yml` … GH Actions の SAST（`fail-on: high`）。SARIF は自前生成し `codeql-action` v4 で Code Scanning へ
- `.github/workflows/nix.yml` … `flake.nix` の devShell を検証
- `.github/workflows/skills-audit.yml` … **毎日（09:00 JST）＋手動**で全 skills を監査。SkillSpector は **APM の外部スキャナ統合**（`apm audit --external skillspector`。APM がオフライン＝`--no-llm` で実行し SARIF を取り込む。API キー・OpenCode ログインは**不要**）。**毎 push では走らせない**。結果は **GitHub Issue「Skill security audit」を毎回更新**（人間向け）＋ **`audit/skills` ブランチに日付付きで保存** ＋ SARIF を Code Scanning へ
- `.github/workflows/skills-verify.yml` … PR で **skill / lock の差分だけ**を APM 経由で検証し、結果を **PR にコメント**（upsert）。**Changelog 形式**（日付・バージョン・変更・**検出箇所**＝ファイル:行＋パーマリンク）で出力し、誤検知は **`tools/skillspector-baseline.yaml`** で抑制、**残った error のみゲート**
- `.github/workflows/apm-update.yml` … 毎日 `apm update`（外部 skill の ref を更新）→ 差分検証 → PR
- `.github/workflows/pstack-update.yml` … 毎日 03:17 UTC に本家 `cursor/plugins` の `pstack/` の tree 変化を検知し PR を作成
- `renovate.json` … Dependabot / OSV alerts 連携（`vulnerabilityAlerts`）／**依存ごとに 1 PR**／**時間帯の制限なし（同じ更新元の PR は常に最新1本。1時間に作る PR・同時に開く PR は最大10本）**／**リリース後1日待ってから PR**（`minimumReleaseAge: "1 day"` + `internalChecksFilter: strict`）。security 修正は即時／major を含むすべての更新と security は必須の `build` が通れば自動マージ
- base イメージは **digest ピン**。pstack / base / npm / sisakulint / Go / waza / ax / depgraph / repo-knowledge-mcp を追従
- 署名: コミットは **SSH 署名**（`gpg.format=ssh`）。GitHub の Signing Key に `id_ed25519.pub` を登録すると Verified 表示

## Nix（依存管理）

`flake.nix` でこのリポジトリの依存を管理する。

- devShell: `nodejs-official` (Node.js 26 公式ビルド) / `go` / `git` / `gh` / `curl` / `jq` / `lefthook` / `betterleaks`（Linux は `docker-client`）
- `bundle`（イメージに入れる CLI 一式）: nixpkgs の `uv` `gh` `apm-cli` `agent-browser` ほか ＋ 自前導出 `waza` `ax` `depgraph` `sisakulint`
- ※ `mise` / `pnpm` は Nix ではなく**ベンダー公式イメージ**から `COPY --from` で取り込む（`jdxcode/mise`, `ghcr.io/pnpm/pnpm`。どちらも単体バイナリで、nixpkgs より上流の追随が速い）。digest ピンは base イメージと同じく Renovate が更新
- `nix build .#bundle`（個別は `.#waza` `.#ax` `.#sisakulint`）
- ※ npm 固定版の例外: `@opencode/cli`(v2) / `cf`(Cloudflare 公式) / `difit`（npm パッケージが自己完結しないため）。`tools/npm/*/package.json` ＋ `package-lock.json` を **`npm ci`** で導入。**Node.js 26 は Nix 管理（公式ビルド）**、**npm は `12.2.0`（最新）をレジストリから導入**（npm 12 は nixpkgs 未収録のため。Renovate が追従）
- `.github/workflows/nix.yml` が検証、`.github/workflows/nix-lock.yml` が `flake.lock` を生成（PR）
- `.github/workflows/nix-tools-update.yml` が `flake.nix` の固定 CLI（waza/ax/sisakulint）の version＋hash を更新（PR）
- Renovate が `flake.lock`（nixpkgs）を追従。固定 CLI のハッシュは Renovate では再計算できないため専用ワークフローが担当

方針と **sbx への影響**は [`docs/nix.md`](docs/nix.md) を参照。
※ Windows は Nix 非対応（WSL 等が必要）。開発機では `tools/*.version` ＋ winget を併用。macOS は Nix がそのまま使える（`nix develop` で devShell）。

## 更新

- 本家 pstack: `pstack-update` workflow（毎日）が検知して PR。手元で試すときは `docker buildx bake` で再変換
- 外部 skill（explainer / yomiyasu / agent-browser / ax / waza / apm-usage）: **`apm-update` workflow（毎日）が `apm update` で `pstack-opencode/apm.lock.yaml` を更新して PR**（lock で exact SHA ＋ content_hash 固定）
- Nix のツール（uv / gh / apm-cli / agent-browser ほか）: `flake.lock`（Renovate が nixpkgs を追従）
- 自前固定 CLI（waza / ax / sisakulint / depgraph）とイメージの Node.js（v26 系の最新）: `nix-tools-update` workflow が version＋hash を更新（PR。depgraph は asset ごとの `.sha256`、Node.js は `SHASUMS256.txt` を読む）
- repo-knowledge-mcp: `sbxenv.mac.yaml` の `npx` 固定版を Renovate が更新
- npm の例外（`@opencode/cli` / cf / difit）: `tools/npm/*/package-lock.json` を Renovate が更新
- base イメージ（`docker/sandbox-templates`）: digest ピンを Renovate が更新
- 公式イメージ由来の CLI（`mise` / `pnpm`）: Dockerfile の `COPY --from` の digest を Renovate が更新
- ローカル pstack（パス依存）は `apm update` の対象外（`pstack-update` が再変換して PR）

## 未検証・注意

- Nix 由来ツールとサンドボックス内 `nix` の動作はローカル/CI で確認済み（単一ユーザー install は `/nix` を agent 所有にして解決）。
- 本家 poteto-mode は Cursor 前提部分があり、OpenCode でマルチモデル連携の挙動は未検証。
- pstack は OpenCode（イメージに変換して同梱）と、macOS の Claude Code（`sbxenv.mac.yaml` がホストの `~/.local/share/mac-host-setup/claude-plugins` を `/opt/host-claude-plugins` に読み取り専用でマウントし、`CLAUDE_CODE_PLUGIN_DIRS` で読ませる。版はホストの mac-host-setup の宣言に従う）。codex と Windows の Claude Code には未導入。
- Claude Code はサンドボックス内で `claude --dangerously-skip-permissions` で起動する（base テンプレートと同じ。隔離はサンドボックスが担う）。Claude Code 本体のバージョンは base イメージの digest ピンに従い、Renovate が更新する。
- 自動更新 PR は `sign-commits: true` で GitHub に署名させ、main の署名必須ルールに対応する。

## 自動更新PRのCI

`apm-update` / `pstack-update` / `nix-lock` / `nix-tools-update` は main 上で実行し、HoshuHoo App のトークンで署名付きコミットの PR を作成・更新して、自動マージを予約する。
App のトークンで作った PR は `pull_request` のチェックが承認待ち（`action_required`）にならず、必須の `build` が通るとマージされる。APM・pstack は `skills-verify.mjs --gate` が通ったときだけ自動マージを予約する。
App の秘密鍵は Environment `hoshuhoo`（main だけがデプロイ可能）の Secret `NEON_APP_PRIVATE_KEY`、Client ID は Variable `NEON_APP_CLIENT_ID`。

通常の PR と Renovate PR は `pull_request` で同じ検証を受ける。必須の `build` は全 PR に結果を返し、Docker ビルド自体は変更したイメージだけ実行する。ドキュメントのみならイメージのビルドを省略する。
詳しい起動条件、定期処理、ルールセットの運用は [CI 運用方針](docs/ci-policy.md) を参照。
