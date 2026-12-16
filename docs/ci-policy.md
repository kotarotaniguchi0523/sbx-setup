# CI の起動と main の保護

## 通常の PR・Renovate PR

作成者による除外は設けず、main 宛ての PR を変更範囲で検証する。

| Workflow | PR で検証する変更 | main 更新後 |
|---|---|---|
| build | 全 PR に必須チェックを返す。OpenCode / Codex / Claude Code / 共通入力の変更に応じて対象イメージだけビルド | 同じ入力パスの変更時だけ対象イメージを GHCR に公開 |
| nix | flake.nix、flake.lock、nix.yml | PR で検証済みのため再実行しない |
| sisakulint | Workflow、lint 設定・実装・バージョン、自動 CI 起動スクリプト | 同じパスに限定し、SARIF を公開 |
| skills-verify | APM manifest / lock、変換・vendor・スキル本体、検証コード・baseline | 再実行しない |

`build` の PR トリガーに `paths` を付けると、対象外の PR で必須チェックが永久に pending になる。軽い変更検出と集約ジョブは全 PR で実行し、重い Docker ジョブだけを絞る。

スキルは変更したスキルを検証する。lock 更新は外部スキル、manifest・変換ツール・vendor・検証基盤・baseline の変更は全スキルを再検証する。dispatch も既定は差分で、明示的な `full: true` の場合だけ全件を要求できる。比較は main との共通祖先を使い、古い更新ブランチに存在しない main の変更を今回の差分に含めない。

fork / Dependabot では書き込み権限が制限されるため PR コメントを省略する。検証とレポート artifact は実行し、検証失敗をコメント権限の問題で隠さない。SARIF の公開は main 更新後に実行する。

## 定期処理と手動実行

schedule は変更パスのフィルターと組み合わせられないため、更新・監査専用の Workflow に分ける。いずれも main で実行する。

| Workflow | 頻度（UTC） | 対象と制限 |
|---|---|---|
| pstack-update | 毎日 03:17 | 上流 `pstack/` と同梱する `cursor-team-kit` 3 skill の tree ID を SOURCE.json の `trees` と比較し、変更時または force 指定時だけツール導入・変換・検証。PR に含めるのは `.apm` と SOURCE.json |
| apm-update | 毎日 03:30 | pstack-opencode の外部 APM 依存だけ更新。PR に含めるのは apm.yml と apm.lock.yaml |
| nix-tools-update | 毎日 03:23 | flake.nix の CLI pin だけ更新。変更時だけ Nix 導入・検証 |
| skills-audit | 月曜 00:00 | APM で固定したスキル群を専用の一時ディレクトリで全件監査。Issue・監査ブランチ・Code Scanning に報告 |
| nix-lock | 手動のみ | flake.lock だけ生成・更新。通常の定期更新は Renovate が担当 |

Renovate は時間帯を縛らず、実行のたびに PR を作る（1時間に作る PR・同時に開く PR はそれぞれ最大10本。`prHourlyLimit` / `prConcurrentLimit`）。更新系は毎日、監査（skills-audit）だけ週次。

### 更新 PR は更新元ごとに常に最新の 1 本

更新元 1 つにつき固定ブランチ 1 本・PR 1 本とする。新しい実行は同じブランチを最新の内容で上書きするので、昨日の更新 PR と今日の更新 PR が並ばず、古い内容は破棄される。差分がなくなったら `delete-branch: true` で PR ごと閉じる。

- 自前 updater（`create-pull-request` を使う Workflow）: `branch:` を固定値にし、`tools/update-branches.mjs` に登録する。`tools/update-branches.test.mjs` が「固定ブランチ 1 本・登録済み・`delete-branch: true`・schedule が毎日・App トークンで PR 作成・自動マージ予約」を検査する。新しい updater もこの形で足す。
- Renovate: 依存ごとのブランチを同じ規則で使い回し、新しい版が出たら既存 PR を更新する。メジャーは版ごとにブランチ名が変わるが、新しいメジャーが出ると古いブランチは stale として Renovate が自動で閉じる（既定の `pruneStaleBranches`）。

定期監査はスキル集合だけを対象とし、リポジトリ全体をスキャナーへ渡さない。PR の差分検証と週次の全件監査を分けることで、変更がなくても週次には固定済み依存を監査できる。

## Bot の承認不要 CI

自動更新の PR は HoshuHoo App のトークンで作成・更新し、コミットは `create-pull-request` の `sign-commits: true` で署名する。
`GITHUB_TOKEN` で作った PR の `pull_request` の実行は GitHub の仕様で承認待ち（`action_required`）になり、必須の `build` が揃わず止まる（2026-12 時点で承認待ちが 67 件溜まった）。App のトークンならこの承認は不要で、通常どおりチェックが起動する。
PR 作成後に `gh pr merge --auto --squash` で自動マージを予約し、必須の `build` が通るとマージされる。APM / pstack は `skills-verify.mjs --gate` が通ったときだけ予約する。
Renovate は minor / patch / pin / digest と脆弱性修正（リリース経過日数を待たず即時）を自動マージし、major は手動。

App の秘密鍵は Environment `hoshuhoo`（デプロイ可能なブランチは main だけ）の Secret `NEON_APP_PRIVATE_KEY`、Client ID はリポジトリの Variable `NEON_APP_CLIENT_ID` に置く。

GitHub の Actions 設定は、Actions を有効にし、使用する外部 Action を許可し、`can_approve_pull_request_reviews: true`（UI の「Allow GitHub Actions to create and approve pull requests」）を有効にする。既定トークンは read、書き込み権限は必要なジョブで個別に宣言する。fork 向け承認方針はこの自動更新の承認制御とは別の設定で、所有者・同一リポジトリの Renovate PR を承認不要にするために緩める必要はない。

## ルールセット

`.github/rulesets/main.json` が main 保護の保存版。削除・force push を禁止し、PR と署名と GitHub Actions 発行の `build` を必須にする。レビュー必須人数は 0、bypass は空。`require_extra_approval_for_unattributed_changes` は `false`（`true` だと人間が関与しない Bot PR に承認 1 件が追加で要求され、必須人数 0 でも BLOCKED のまま止まる）。個人運用の自己承認待ちを作らず、Bot にも同じチェックを要求する。

`nix` / `sisakulint` / `skills-verify` はパスによって起動しないため、現在の名前のまま必須チェックへ追加しない。追加する場合は `build` と同様に対象外にも結果を返す集約チェックを先に用意する。

2026-10-29 の確認時点では #49 / #56 の CI は成功し、両 PR の先頭コミットは unsigned、マージ状態は blocked だった。署名必須は実際のルールセットに存在していたが保存版から欠落していた。既存の未署名 PR も、新しい署名設定が main に入った後で各 updater を再実行して更新する。pstack は force 指定で再生成できる。再実行後に Verified とマージ可否を確認する。

## ローカル検証

```powershell
node --test tools/update-branches.test.mjs
node --check tools/skills-verify.mjs
node tools/sisakulint.mjs
```

公式仕様: [GITHUB_TOKEN のイベント制御](https://docs.github.com/en/actions/concepts/security/github_token)、[create-pull-request の署名](https://github.com/peter-evans/create-pull-request#action-inputs)、[Actions の設定](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository)。
