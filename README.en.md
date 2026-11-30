# openwrt-tailscale-feed

[English](README.en.md) | [繁體中文](README.md)

An OpenWrt package feed that automatically follows the latest upstream [tailscale](https://github.com/tailscale/tailscale) release.

The official OpenWrt feed's `net/tailscale` package is updated slowly on the stable release branches. This repo closes that gap with GitHub Actions:

1. Every day at 03:17 UTC it checks the latest upstream release (it can also be triggered manually, optionally with a specific version).
2. When there is a new version, it takes `net/tailscale` from `openwrt/packages` (branch `openwrt-25.12` by default) and **changes only `PKG_VERSION`, `PKG_RELEASE` and `PKG_HASH`**. Everything else (build tags, init script, config file) is used exactly as shipped by the official package.
3. It builds an apk for each architecture with the official OpenWrt [gh-action-sdk](https://github.com/openwrt/gh-action-sdk) and signs the index (`packages.adb`) with your key.
4. It publishes the result to GitHub Pages. The router adds it as an extra feed and updates with `apk upgrade`, so signature verification and the package manager both stay in the loop.

The sources, patches and build tags all come from the public `openwrt/packages` and upstream repositories, with no extra modifications. This repo only contains the workflow and two small scripts (`scripts/`).

## One-time setup

### 1. Generate a signing key and store it as a secret

Run this on your own computer (requires `openssl` and `gh`, and you must have run `gh auth login`):

```sh
openssl ecparam -name prime256v1 -genkey -noout -out private-key.pem
gh secret set APK_PRIVATE_KEY -R chiouss/openwrt-tailscale-feed < private-key.pem
```

**Back up `private-key.pem`** (a password manager is fine) and never commit it. If the key is lost or replaced, every router has to install the new public key again. The workflow derives the public key from the private key automatically and publishes it on the site.

### 2. Enable GitHub Pages

On GitHub: **Settings → Pages → Build and deployment → Source: GitHub Actions**.

### 3. First build

**Actions → Build tailscale feed → Run workflow**. The first run takes roughly 20–40 minutes because the SDK has to build the Go toolchain first. When it succeeds, the site is available at
`https://chiouss.github.io/openwrt-tailscale-feed/`. After that the schedule checks by itself and only builds when there is a new version.

## Router setup (apk, OpenWrt 25.12 or later)

```sh
ARCH=$(cat /etc/apk/arch)
wget -O /etc/apk/keys/chiouss-tailscale.pem https://chiouss.github.io/openwrt-tailscale-feed/public-key.pem
echo "https://chiouss.github.io/openwrt-tailscale-feed/$ARCH/packages.adb" >> /etc/apk/repositories.d/customfeeds.list
apk update
apk add tailscale        # use apk upgrade for later updates
```

If `apk update` reports no signature error and `apk policy tailscale` shows the version from this feed, the setup works.

## Architecture list

Edit `matrix.arch` in `.github/workflows/build.yml`. Each name must match the contents of `/etc/apk/arch` on your router (not `apk --print-arch`, which only returns a coarse name such as `aarch64`) and must exist as an OpenWrt SDK container (see the `ARCH` description in [openwrt/gh-action-sdk](https://github.com/openwrt/gh-action-sdk)).

Only `aarch64_cortex-a53` (filogic, mt7622) is built by default. Other common architectures: `arm_cortex-a7_neon-vfpv4` (ipq40xx), `mipsel_24kc` (mt7621), `x86_64`; add them to `matrix.arch` if you need them.

## Limitations and notes

- **apk only (OpenWrt 25.12 and snapshots).** 24.10 uses opkg, and its Go version is usually too old to build a recent tailscale.
- **If any architecture fails to build, nothing is published**, `VERSION` is not updated, and the next day's run retries automatically. GitHub sends a notification for the failed workflow. A common cause is a new tailscale release that requires a newer Go than the branch's SDK provides; in that case wait for the official branch to update Go, or change `OPENWRT_BRANCH` to `master` (it is also the SDK container tag, so your router's OpenWrt version must be compatible).
- **Version rule:** an automatic build only runs when the upstream version is newer than the published one. Passing `version` manually always builds (which also allows downgrades).
- **Idle schedules:** GitHub disables scheduled workflows in a public repo after 60 days without any activity. Every published release commits `VERSION`, so this should not happen in normal operation; if upstream has no new release for a long time, re-enable the workflow manually on the Actions page.
- The site keeps only the latest version; older apk files are replaced on the next publish.
- This is a personally maintained, unofficial feed with no affiliation to OpenWrt or Tailscale.
