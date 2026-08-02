# vpm-listing

pioka の VPM パッケージ群をまとめて配信する VPM Listing リポジトリ。

各パッケージリポジトリの GitHub Releases から `package.json` と zip を収集し、単一の `vpm.json` を生成して GitHub Pages に公開する。

## パッケージの追加

`listing.json` の `repositories` に `owner/repo` を追加し、`main` にマージしたうえで `Deploy Listing` ワークフローを workflow_dispatch で実行する。

対象リポジトリのリリースには、アセットとして `package.json` と `*.zip` の両方が必要（両方が揃っているリリースのみ取り込まれる）。バージョンキーはタグ名の先頭1文字を除いた値になるため、タグは `v0.1.0` の形式にすること。

## 更新

リスティングはリリース時に自動更新されない。パッケージをリリースしたあとに `Deploy Listing` を手動実行する。
