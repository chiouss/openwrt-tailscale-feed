# openwrt-tailscale-feed

[English](README.en.md) | [繁體中文](README.md)

自動追上游 [tailscale](https://github.com/tailscale/tailscale) 最新 release 的 OpenWrt 套件 feed。

OpenWrt 官方 feed 的 `net/tailscale` 在穩定版分支更新較慢，這個 repo 用 GitHub Actions 補上這一段：

1. 每天 03:17 UTC 檢查上游最新 release（可手動觸發，或指定版本）。
2. 有新版時，取 `openwrt/packages` 的 `net/tailscale`（預設 `openwrt-25.12` 分支），**只改 `PKG_VERSION`、`PKG_RELEASE`、`PKG_HASH`** 三個欄位，其餘（build tags、init script、設定檔）完全沿用官方。
3. 用 OpenWrt 官方 [gh-action-sdk](https://github.com/openwrt/gh-action-sdk) 為各架構編譯 apk，並用你的金鑰簽署索引（`packages.adb`）。
4. 發佈到 GitHub Pages，路由器把它當成一個額外的 feed，用 `apk upgrade` 更新，簽章驗證與套件管理器都保留。

編譯來源、patch、build tags 都在公開的 `openwrt/packages` 與上游，沒有額外修改；本 repo 只有 workflow 與兩個小腳本（`scripts/`）。

## 一次性設定

### 1. 產生簽章金鑰並設為 secret

在你自己的電腦執行（需要 `openssl` 與 `gh`，且 `gh auth login` 過）：

```sh
openssl ecparam -name prime256v1 -genkey -noout -out private-key.pem
gh secret set APK_PRIVATE_KEY -R chiouss/openwrt-tailscale-feed < private-key.pem
```

**請備份 `private-key.pem`**（密碼管理器即可），並且不要 commit。金鑰遺失或更換後，路由器必須重新安裝公鑰。公鑰會由 workflow 自動從私鑰產生並發佈在網站上。

### 2. 啟用 GitHub Pages

GitHub 網頁：**Settings → Pages → Build and deployment → Source: GitHub Actions**。

### 3. 第一次編譯

**Actions → Build tailscale feed → Run workflow**。首次約需 20～40 分鐘（SDK 要先建 Go 工具鏈）。成功後網站出現在
`https://chiouss.github.io/openwrt-tailscale-feed/`。之後排程會自己檢查，有新版才編譯。

## 路由器端設定（apk，OpenWrt 25.12 以上）

```sh
ARCH=$(cat /etc/apk/arch)
wget -O /etc/apk/keys/chiouss-tailscale.pem https://chiouss.github.io/openwrt-tailscale-feed/public-key.pem
echo "https://chiouss.github.io/openwrt-tailscale-feed/$ARCH/packages.adb" >> /etc/apk/repositories.d/customfeeds.list
apk update
apk add tailscale        # 之後用 apk upgrade 即可
```

`apk update` 沒有報簽章錯誤、`apk policy tailscale` 看得到本 feed 的版本，就代表設定成功。

## 架構清單

編輯 `.github/workflows/build.yml` 的 `matrix.arch`。名稱必須與路由器上 `/etc/apk/arch` 的內容一致（注意不是 `apk --print-arch`，後者只回傳 `aarch64` 這類粗略名稱），且在 OpenWrt SDK 容器中存在（見 [openwrt/gh-action-sdk](https://github.com/openwrt/gh-action-sdk) 的 `ARCH` 說明）。

預設只建置 `aarch64_cortex-a53`（filogic、mt7622）。其他常見架構：`arm_cortex-a7_neon-vfpv4`（ipq40xx）、`mipsel_24kc`（mt7621）、`x86_64`，需要時自行加進 `matrix.arch`。

## 限制與注意事項

- **只支援 apk（OpenWrt 25.12 及 snapshot）。** 24.10 使用 opkg，且其 Go 版本通常太舊，無法編譯新版 tailscale。
- **某個架構編譯失敗時不會發佈任何東西**，`VERSION` 不更新，隔天會自動重試；GitHub 會寄 workflow 失敗通知。常見原因是新版 tailscale 要求比該分支 SDK 更新的 Go，這時需等官方分支更新 Go，或把 `OPENWRT_BRANCH` 改成 `master`（同時是 SDK 容器標籤，路由器版本必須相容）。
- **版本規則**：只在上游版本比已發佈版本新時自動編譯；手動指定 `version` 則一律編譯（可用於降版）。
- **排程閒置**：公開 repo 若 60 天沒有任何活動，GitHub 會停用排程。每次發佈新版都會 commit `VERSION`，正常運作時不會發生；若上游長時間沒有新版，請到 Actions 頁手動重新啟用。
- 網站只保留最新一版，舊版 apk 會隨下次發佈被取代。
- 這是個人維護的非官方 feed，與 OpenWrt、Tailscale 無隸屬關係。
