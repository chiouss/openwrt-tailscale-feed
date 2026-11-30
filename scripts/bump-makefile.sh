#!/usr/bin/env bash
#
# 把 OpenWrt net/tailscale 的 Makefile 升到指定的上游版本。
# 用法: bump-makefile.sh <Makefile 路徑> <上游 tag，例如 v1.104.7>
#
# 做的事（與官方 feed 維護者手動升版相同）：
#   1. 下載 codeload.github.com 上該 tag 的 tarball
#   2. 計算 sha256 寫入 PKG_HASH
#   3. 更新 PKG_VERSION，並把 PKG_RELEASE 重設為 1
#   4. 把 `include ../../lang/golang/golang-package.mk` 改成以 $(TOPDIR) 為基準的路徑。
#      官方 Makefile 假設自己位於 feeds/packages/net/tailscale；放進自己的 feed 後
#      這個相對路徑不存在，SDK 會在 download 階段失敗。
# 最後會檢查這些欄位確實被改成預期值，否則以非 0 結束。

set -euo pipefail

die() {
	printf 'ERROR: %s\n' "$*" >&2
	exit 1
}

[ $# -eq 2 ] || die "usage: $0 <Makefile> <tag, e.g. v1.104.7>"

makefile=$1
tag=$2

[ -f "$makefile" ] || die "Makefile not found: $makefile"
[[ $tag =~ ^v([0-9]+\.[0-9]+\.[0-9]+)$ ]] || die "unexpected tag format: $tag"
ver=${BASH_REMATCH[1]}

for key in PKG_VERSION PKG_RELEASE PKG_HASH; do
	grep -q "^${key}:=" "$makefile" || die "$makefile has no ${key}:= line"
done

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

url="https://codeload.github.com/tailscale/tailscale/tar.gz/v${ver}"
echo "downloading $url"
curl -fsSL --retry 3 --retry-delay 5 -o "$tmp" "$url"

hash=$(sha256sum "$tmp" | cut -d' ' -f1)
[[ $hash =~ ^[0-9a-f]{64}$ ]] || die "could not compute sha256"

sed -i -E \
	-e "s/^PKG_VERSION:=.*/PKG_VERSION:=${ver}/" \
	-e "s/^PKG_RELEASE:=.*/PKG_RELEASE:=1/" \
	-e "s/^PKG_HASH:=.*/PKG_HASH:=${hash}/" \
	"$makefile"

# 官方 Makefile 用相對路徑引入 golang-package.mk，只在 feeds/packages/net/<pkg> 下成立。
sed -i 's|^include \.\./\.\./lang/golang/golang-package\.mk$|include $(TOPDIR)/feeds/packages/lang/golang/golang-package.mk|' "$makefile"

grep -Fxq 'include $(TOPDIR)/feeds/packages/lang/golang/golang-package.mk' "$makefile" ||
	die "golang-package.mk include was not rewritten (upstream Makefile layout changed?)"
grep -qx "PKG_VERSION:=${ver}" "$makefile" || die "PKG_VERSION was not updated"
grep -qx "PKG_RELEASE:=1" "$makefile" || die "PKG_RELEASE was not updated"
grep -qx "PKG_HASH:=${hash}" "$makefile" || die "PKG_HASH was not updated"

echo "bumped $makefile -> ${ver} (sha256 ${hash})"
