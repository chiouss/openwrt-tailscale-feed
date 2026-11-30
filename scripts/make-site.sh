#!/usr/bin/env bash
#
# 把各架構的編譯結果組成要發佈到 GitHub Pages 的靜態網站。
# 用法: make-site.sh <feeds 目錄> <site 輸出目錄> <上游 tag> <公鑰 pem>
#
#   <feeds 目錄>  內含 feed-<arch>/ 子目錄（download-artifact 的輸出），
#                 每個子目錄有 *.apk 與簽章過的 packages.adb
#   結果:  <site>/<arch>/{*.apk,packages.adb}, <site>/public-key.pem,
#          <site>/index.html, <site>/VERSION

set -euo pipefail

die() {
	printf 'ERROR: %s\n' "$*" >&2
	exit 1
}

[ $# -eq 4 ] || die "usage: $0 <feeds-dir> <site-dir> <tag> <public-key.pem>"

feeds=$1
site=$2
tag=$3
pubkey=$4

[ -d "$feeds" ] || die "feeds dir not found: $feeds"
[ -f "$pubkey" ] || die "public key not found: $pubkey"
[[ $tag =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "unexpected tag format: $tag"

repo=${GITHUB_REPOSITORY:-chiouss/openwrt-tailscale-feed}
owner=${repo%%/*}
name=${repo#*/}
base="https://${owner,,}.github.io/${name}"

mkdir -p "$site"
archs=()

for dir in "$feeds"/feed-*/; do
	[ -d "$dir" ] || continue
	arch=${dir%/}
	arch=${arch##*/feed-}

	ls "$dir"/*.apk >/dev/null 2>&1 || die "no .apk in $dir"
	[ -f "$dir/packages.adb" ] || die "no packages.adb in $dir"

	mkdir -p "$site/$arch"
	cp -a "$dir"/. "$site/$arch/"
	archs+=("$arch")
done

[ ${#archs[@]} -gt 0 ] || die "no feed-* directories under $feeds"

cp "$pubkey" "$site/public-key.pem"
printf '%s\n' "$tag" >"$site/VERSION"
touch "$site/.nojekyll"

{
	cat <<EOF
<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<title>tailscale feed for OpenWrt</title>
<style>body{font-family:sans-serif;max-width:46rem;margin:2rem auto;padding:0 1rem}pre{background:#f4f4f4;padding:.8rem;overflow:auto}</style>
</head><body>
<h1>tailscale feed for OpenWrt</h1>
<p>Current version: <code>${tag}</code> (built with the OpenWrt SDK from the official <code>net/tailscale</code> Makefile, bumped to this version).</p>
<h2>Router setup (apk, OpenWrt 25.12 or later)</h2>
<pre>ARCH=\$(cat /etc/apk/arch)
wget -O /etc/apk/keys/${owner,,}-tailscale.pem ${base}/public-key.pem
echo "${base}/\$ARCH/packages.adb" &gt;&gt; /etc/apk/repositories.d/customfeeds.list
apk update
apk add tailscale</pre>
<h2>Available architectures</h2>
<ul>
EOF
	for arch in "${archs[@]}"; do
		printf '<li><a href="%s/">%s</a></li>\n' "$arch" "$arch"
	done
	cat <<EOF
</ul>
</body></html>
EOF
} >"$site/index.html"

echo "site assembled in $site for ${tag}: ${archs[*]}"
