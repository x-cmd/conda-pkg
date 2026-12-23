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

| 放 | 不放 |
|---|---|
| 清单（`manifest/*.yml`）| 二进制 |
| 工具脚本（`tools/`）| 频道产物（`channel/` 在 .gitignore 里）|

频道产物发布在 **gh-pages 分支**（孤儿提交，每次覆盖 ⇒ 历史不留旧二进制）。
等总体积超过 1GB（Pages 的软限制），把 `.conda` 挪到 GitHub Release，
索引里写绝对 URL —— `tools/gen_repodata.py --url-map` 就是干这个的，
客户端（rattler / conda）都认 repodata 里的绝对 URL。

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
