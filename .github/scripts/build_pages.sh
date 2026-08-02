#!/bin/bash
set -euo pipefail

#GH_PAGES_BASE_URL='<will be given from ci variable>'

LISTING_NAME="$(jq -r '.name' listing.json)"
LISTING_ID="$(jq -r '.id' listing.json)"
LISTING_AUTHOR="$(jq -r '.author' listing.json)"
LISTING_DESCRIPTION="$(jq -r '.description // ""' listing.json | sed 's/"/\&quot;/g')"
# 公開対象リポジトリ（owner/repo）。pushd 後は listing.json を参照できないため先に読む。
LISTING_REPOSITORIES="$(jq -r '.repositories[]' listing.json)"

rm -rf public && mkdir public
pushd public

# vpm.json: listing関連キーの設定
vpm_json="{}"
vpm_json="$(echo "$vpm_json" | jq --arg v "$LISTING_NAME" '.name = $v')"
vpm_json="$(echo "$vpm_json" | jq --arg v "$LISTING_ID" '.id = $v')"
vpm_json="$(echo "$vpm_json" | jq --arg v "$LISTING_AUTHOR" '.author = $v')"
vpm_json="$(echo "$vpm_json" | jq --arg v "$GH_PAGES_BASE_URL/vpm.json" '.url = $v')"

# vpm.json: 各リポジトリのリリースのpackage.jsonとzipファイルのURLを組み込み
imported=0
while IFS= read -r repo; do
  # repositoriesが空の場合、変数の展開で空行が1件流れてくるため読み飛ばす
  [ -n "$repo" ] || continue

  # 全ページをまとめて取得し変数に受ける（API取得失敗時は set -e でここで停止する）。
  # --slurp は各ページのJSON配列を [[...],[...]] の配列として返すため、後段で .[][] で展開する。
  releases_json="$(gh api --paginate --slurp "repos/${repo}/releases")"

  while IFS= read -r release; do
    tag="$(echo "$release" | jq -r '.tag_name')"
    package_url="$(echo "$release" | jq -r 'first(.assets[] | select(.name == "package.json") | .browser_download_url) // ""')"
    zip_name="$(echo "$release" | jq -r 'first(.assets[] | select(.name | endswith(".zip")) | .name) // ""')"
    zip_sha256="$(echo "$release" | jq -r 'first(.assets[] | select(.name | endswith(".zip")) | .digest) // ""' | cut -d: -f2)"

    if [ -n "$package_url" ] && [ -n "$zip_name" ]; then
      # package.jsonはリリースアセットのURLから直接取得する（取得失敗時は set -e で停止）
      package_content="$(curl -fsSL "$package_url")"
      package_content="$(echo "$package_content" | jq --arg v "https://github.com/${repo}/releases/download/$tag/$zip_name" '.url = $v')"
      package_content="$(echo "$package_content" | jq --arg v "$zip_sha256" '.zipSHA256 = $v')"

      # パッケージIDはリポジトリごとに異なるため、取得したpackage.jsonから読む
      package_id="$(echo "$package_content" | jq -r '.name')"

      vpm_json="$(echo "$vpm_json" | jq --argjson d "$package_content" ".packages.\"${package_id}\".versions.\"${tag:1}\" = \$d")"
      imported=$((imported + 1))
    fi
  done < <(echo "$releases_json" | jq -c '.[][] | select(.draft == false)')
done < <(echo "$LISTING_REPOSITORIES")

# 1件も取り込めなかった場合は、空リスティングの配信を防ぐためビルドを失敗させる
if [ "$imported" -eq 0 ]; then
  echo "ERROR: no releases were imported into vpm.json." >&2
  exit 1
fi

echo "$vpm_json" > vpm.json

# index.html: 収録パッケージ一覧の行を生成（各パッケージの最新バージョンを表示）
package_rows="$(echo "$vpm_json" | jq -r '
  .packages | to_entries[]
  | (.value.versions | to_entries | sort_by(.key | split(".") | map(tonumber? // 0)) | last) as $latest
  | "      <tr><td>\($latest.value.displayName // .key)</td><td>\($latest.key)</td></tr>"
')"

cat > index.html <<HTML
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="description" content="${LISTING_DESCRIPTION}">
  <meta http-equiv="refresh" content="0;URL=vcc://vpm/addRepo?url=${GH_PAGES_BASE_URL}/vpm.json">
  <title>${LISTING_NAME}</title>
</head>
<body>
  <main>
    <h1>${LISTING_NAME}</h1>
    <table>
      <tr>
        <td>${GH_PAGES_BASE_URL}/vpm.json</td>
        <td><a href="vcc://vpm/addRepo?url=${GH_PAGES_BASE_URL}/vpm.json">[Add to VCC]</a></td>
      </tr>
    </table>
    <table>
${package_rows}
    </table>
  </main>
</body>
</html>
HTML
popd
