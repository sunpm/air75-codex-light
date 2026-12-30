# Air75 更新签名与发布

## 日常发布

Air75 使用独立的 Sparkle 密钥。完成一次配置后，发布无需打开签名用的 Mac。普通用户只需安装应用，不需要配置密钥。

1. 在 `Info.plist` 中更新显示版本 `CFBundleShortVersionString`，同时递增构建号 `CFBundleVersion`。Sparkle 用构建号判断是否有新版。
2. 将改动合入 `main`，等对应提交的[打包工作流](https://github.com/sunpm/air75-codex-light/actions/workflows/package.yml)通过。在该提交上创建并推送与应用版本匹配的标签。下面的命令会触发正式发布。

   ```bash
   version=$(plutil -extract CFBundleShortVersionString raw -o - Info.plist)
   git tag -a "v$version" -m "v$version" && git push origin "refs/tags/v$version"
   ```

3. 在 [Releases](https://github.com/sunpm/air75-codex-light/releases) 确认最新版同时包含 `air75-macos-arm64.zip` 和 `appcast.xml`。从已接入 Sparkle 的旧版本选择「检查更新…」验证下载安装。

| 触发方式 | 结果 |
| --- | --- |
| 拉取请求、推送到 main、手动运行工作流 | 仅生成 ZIP 构建产物，不读取更新私钥 |
| 推送正式标签，如 `v0.4.0` | 核对版本与公钥，打包、签名、验签，附件齐全后自动公开 Release |

应用从[最新正式版的更新清单](https://github.com/sunpm/air75-codex-light/releases/latest/download/appcast.xml)检查更新。清单中的安装包地址固定到对应版本。发布后不要单独替换 ZIP 或手改 XML，两者的签名必须匹配。Sparkle 更新签名与 Apple Developer ID 签名、公证分别配置。当前 Mac 应用使用本地临时签名。

## 查看或恢复 GitHub 配置

在 [GitHub 仓库设置](https://github.com/sunpm/air75-codex-light/settings/secrets/actions) 打开 **Settings → Secrets and variables → Actions**。维护者可在以下两个标签页检查配置。

| 位置 | 名称 | 用途 |
| --- | --- | --- |
| Secrets → Repository secrets | `SPARKLE_PRIVATE_ED_KEY` | 仅供正式标签的签名步骤使用 |
| Variables → Repository variables | `SPARKLE_PUBLIC_ED_KEY` | 核对应用内的 `SUPublicEDKey` |

应用内嵌公钥。GitHub 不提供私钥回读。重新配置仓库时从本机原有的密钥恢复，保留已有应用信任的公钥。

下面的命令在仓库根目录执行。先确认 GitHub CLI 已登录并有此仓库的管理权限。

```bash
gh auth status
./sparkle.sh
repo=sunpm/air75-codex-light
account=com.sunpm.air75-codex-light
keys=dist/sparkle/bin/generate_keys
backup="$HOME/Library/Application Support/Air75 Release/sparkle-ed25519.key"
```

核对钥匙串公钥与应用内公钥，两行输出应相同。

```bash
"$keys" --account "$account" -p
plutil -extract SUPublicEDKey raw -o - Info.plist
```

如需重新上传，用下面的命令从备份文件直接写入仓库 Secret。GitHub CLI 在本机加密后发送。不要把私钥粘贴到命令行、聊天或仓库。

```bash
gh secret set SPARKLE_PRIVATE_ED_KEY --app actions -R "$repo" < "$backup"
gh variable set SPARKLE_PUBLIC_ED_KEY -R "$repo" --body "$("$keys" --account "$account" -p)"
gh secret list -R "$repo"
gh variable list -R "$repo" --json name
```

## 本机备份与迁移

密钥原件保存在 macOS 登录钥匙串中，账户名是 `com.sunpm.air75-codex-light`。备份文件位于上面的 `$backup` 路径。它是未经单独加密的私钥文件，仅限当前账户读写。迁移到新 Mac 时使用加密存储传递该文件。

**补做备份**。在有原始钥匙串的 Mac 上执行。已有备份时保留原文件。

```bash
umask 077
mkdir -p "$(dirname "$backup")"
chmod 700 "$(dirname "$backup")"
if [ ! -e "$backup" ]; then
  "$keys" --account "$account" -x "$backup"
fi
chmod 600 "$backup"
```

**恢复钥匙串**。在新 Mac 上先按上文准备工具和变量，放好备份。仅当该账户没有签名密钥时导入，再核对公钥。

```bash
"$keys" --account "$account" -f "$backup"
"$keys" --account "$account" -p
```

**新项目首次建钥**。仅在尚无任何密钥的新项目里使用 `generate_keys --account <独立账户名>`。将输出的公钥写入该项目的 `SUPublicEDKey`，再进行备份并配置对应仓库。Air75 已有密钥，后续版本沿用同一对密钥。

## 本机验证

在独立的源码目录运行，避免覆盖正在运行的 `dist` 应用。

```bash
./package.sh
./appcast.sh
```

脚本用本机钥匙串中的私钥签署 ZIP 和 `dist/appcast.xml`，再校验两份签名。两条命令均不上传文件。若签名失败，先核对应用公钥、GitHub 变量和钥匙串的公钥，再确认 Secret 来自同一份备份。

参考 [Sparkle 更新签名](https://sparkle-project.org/documentation/)、[发布更新](https://sparkle-project.org/documentation/publishing/) 和 [GitHub Actions Secrets](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets)。
