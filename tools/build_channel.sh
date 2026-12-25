#!/usr/bin/env bash
# 构建整个频道：下载上游产物 → 封 .conda → 生成各 subdir 的索引。
#
#   tools/build_channel.sh [输出目录]
#
# 环境变量：
#   X_CMD_CONDA_ASSET_DIR   已有资产的本地目录（有就用它，不联网）
#   X_CMD_CONDA_ONLY        只做这些 subdir（空格分隔）
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
# .conda 的打包器（本仓 tools/ 下；母版仓也有一份，那边放渲染器）。
# 产物（.conda）**不进这个仓** ⇒ 这里只有工具与 metadata。
BUILDER="${X_CMD_BUILD_CONDA:-$here/build_conda.py}"
[ -f "$BUILDER" ] || { echo "找不到 build_conda.py（设 X_CMD_BUILD_CONDA 指到它）" >&2; exit 1; }
repo="$(cd "$here/.." && pwd)"
out="${1:-$repo/channel}"
asset_dir="${X_CMD_CONDA_ASSET_DIR:-}"

rm -rf "$out"
mkdir -p "$out/noarch"

only_args=""
if [ -n "${X_CMD_CONDA_ONLY:-}" ]; then
    for s in $X_CMD_CONDA_ONLY; do only_args="$only_args --only $s"; done
fi

for manifest in "$repo"/manifest/*.yml; do
    [ -e "$manifest" ] || continue
    echo "==> build $(basename "$manifest")"
    if [ -n "$asset_dir" ]; then
        python3 "$BUILDER" "$manifest" --out-dir "$out" --asset-dir "$asset_dir" $only_args
    else
        python3 "$BUILDER" "$manifest" --out-dir "$out" $only_args
    fi
done

python3 "$here/gen_repodata.py" --channel "$out"
echo "channel ready: $out"
