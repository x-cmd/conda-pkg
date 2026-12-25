# conda-pkg —— x-cmd 打包 CLI 的 conda 频道

> 一个频道覆盖 **conda / mamba / micromamba / pixi**（它们共用同一套频道协议）。

频道地址：`https://x-cmd.github.io/conda-pkg`

## 用户侧

```sh
# pixi —— 全局装（当 brew / scoop 用）
pixi global install -c https://x-cmd.github.io/conda-pkg zhhz
pixi global install -c https://x-cmd.github.io/conda-pkg spinip token-actuary

# conda / mamba / micromamba —— 装进一个环境
conda create -y -p ./env -c https://x-cmd.github.io/conda-pkg zhhz
micromamba create -y -p ./env -c https://x-cmd.github.io/conda-pkg zhhz

# 或者把频道加进配置，之后直接 conda install
conda config --add channels https://x-cmd.github.io/conda-pkg
```

项目级（pixi.toml）：

```toml
[project]
channels = ["https://x-cmd.github.io/conda-pkg", "conda-forge"]
```

## 频道长什么样

```
<频道>/
├── noarch/          repodata.json(.zst) + current_repodata.json
├── linux-64/        同上 + <包>.conda
├── linux-aarch64/
├── osx-64/
├── osx-arm64/
└── win-64/
```

平台标识按 conda 的规矩（`linux-amd64 → linux-64` 之类），
映射表在 `tools/build_conda.py` 里。

## 包是怎么来的

上游的预编译产物（release 里的 tar.xz）→ 校验 sha256 → 封成 `.conda` → 生成索引。

`.conda` 是 zip 容器：

```
metadata.json              {"conda_pkg_format_version": 2}
info-<包>-<版本>-<build>.tar.zst    info/{index.json,paths.json,about.json,files}
pkg-<包>-<版本>-<build>.tar.zst     bin/<命令>
```

**零依赖**：`depends: []`，不声明任何运行时依赖 —— 装上不影响用户已有的
conda-forge 依赖树。产物本身就是静态链接的二进制。

## 仓库里放什么、不放什么

**这个仓只放 metadata。**

| 放 | 不放 |
|---|---|
| 清单（`manifest/*.yml`）—— 每个 pkg 的版本、平台、sha256 | 二进制（`.conda`）|
| 频道索引的生成与发布（`tools/gen_repodata.py`、`publish_pages.sh`）| 打包器（`build_conda.py` 在母版仓 `x-cmd-pkg/mneme/tools/`）|
| 断言脚本（`tools/assert-*.sh`）| 频道产物（`channel/` 在 .gitignore 里）|

产物构建（把上游二进制封成 `.conda`）在**母版仓**：
`x-cmd-pkg/mneme/tools/build_conda.py`；清单由同一仓的
`tools/render_manifest.py` 从「包描述 + release 清单」渲染而来。

### 频道怎么组装的（现状）

```
索引   <subdir>/repodata.json[.zst]   → gh-pages（只放索引，几 KB）
包     <subdir>-<包名>-<版本>.conda      → GitHub Release（资产名带平台前缀，避免同名覆盖）
映射   packages.json                    → 仓里：<subdir>/<包名>.conda → release 资产 URL
```

客户端（conda / pixi / micromamba）请求 `https://x-cmd.com/conda/<subdir>/<包>.conda`
⇒ **worker 查 packages.json 后 302 到 release 资产** ⇒ 客户端不需要认绝对 URL，
包也不在任何 git 仓里。与 deb / rpm / apk / pacman 生态同一套机制。

发布流程：

```sh
# 1. 构建 .conda（打包器在母版仓）
X_CMD_BUILD_CONDA=../x-cmd-pkg/mneme/tools/build_conda.py bash tools/build_channel.sh

# 2. 上传包到 release（资产名带平台前缀）
#    见 tools/publish_release.sh

# 3. 生成索引 + 映射表，提交进仓
python3 tools/gen_conda_meta.py --meta release-meta.json --tag v0.1.0

# 4. 发布索引到 gh-pages
bash tools/publish_pages.sh
```

**注意**：不要生成 `repodata.json.zst` —— pixi 0.87 看到 `.zst` 会按 repodata v3
（sparse）解析而失败（我们的是 v1 结构）。

频道产物发布在 **gh-pages 分支**（孤儿提交，每次覆盖 ⇒ 历史不留旧二进制）。

### 为什么 `.conda` 不能放 GitHub Release

试过（2026-12-25）：把包上传到 release、索引里写绝对 URL，**pixi 装不上** ——
它仍然去频道目录找包（404）。原因有两条：

1. **conda 客户端只认「与索引同目录」的相对路径**（rattler 忽略 repodata 里的 `url`）。
2. **GitHub Release 表达不了目录树**：资产名不能含 `/`；
   而且各平台同名（`spinip-0.4.1-0.conda` 在 osx-arm64 / linux-64 / … 各一份）
   会互相覆盖 —— 实测 22 个包上传后只剩 4 个。

⇒ conda 频道必须放在**目录型存储**上：GitHub Pages（现状）或对象存储
（Cloudflare R2 / 阿里云 OSS）。要彻底做到「包不在任何 git 仓里」，
就把频道搬到 R2/OSS，频道 URL 仍是 `https://x-cmd.com/conda/`（worker 代理）。

其它生态（deb / rpm / apk / pacman）能放 release，是因为**目录结构由 worker 合成**：
worker 收到 `/deb/pool/...` 才 302 到 release 资产 ⇒ release 不需要表达目录树。

## 加一个包

1. 在 `manifest/<包>.yml` 写清单：

```yaml
name: zhhz
homepage: https://github.com/ljh-sh/zhhz
license: Apache-2.0
releases:
  - version: "0.8.4"
    assets:
      darwin.arm64.0:
        url: https://.../zhhz-aarch64-apple-darwin.tar.xz
        sha256: b27740...
```

2. 构建 + 发布：

```sh
bash tools/build_channel.sh     # 下载 → 封包 → 出索引
bash tools/publish_pages.sh     # 推到 gh-pages
```

CI 里（`.github/workflows/publish.yml`）改完 manifest 推 main 就自动跑这两步。

## 目录

```
manifest/            清单（人写的源）
tools/build_conda.py 封 .conda
tools/gen_repodata.py 出索引
tools/build_channel.sh 全量构建
tools/publish_pages.sh 推到 gh-pages
```
