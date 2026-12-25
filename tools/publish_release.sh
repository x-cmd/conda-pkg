#!/usr/bin/env bash
# 把构建好的 .conda 上传到 release（资产名带平台前缀，避免同名覆盖）。
#
#   tools/publish_release.sh [tag] [频道目录]
#
# 为什么要带前缀：GitHub Release 的资产名不能含 "/"，
# 而各平台的包**同名**（spinip-0.4.1-0.conda 在 osx-arm64 / linux-64 / … 各一份）
# ⇒ 不加前缀会互相覆盖（实测 22 个包只剩 4 个）。
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/.." && pwd)"

tag="${1:?用法：publish_release.sh <tag> [频道目录]}"
channel="${2:-$repo/channel}"
# gh 要 owner/repo 形式（不是本地路径）
slug="$(git -C "$repo" remote get-url origin | python3 -c "
import sys, re
u = sys.stdin.read().strip()
m = re.search(r'github\.com[:/]([^/]+/[^/]+?)(?:\.git)?$', u)
print(m.group(1) if m else '')")"
[ -n "$slug" ] || slug="x-cmd/conda-pkg"

[ -d "$channel" ] || { echo "频道目录不存在：$channel" >&2; exit 1; }

gh release view "$tag" --repo "$slug" >/dev/null 2>&1 \
  || gh release create "$tag" --repo "$slug" \
       --title "conda 频道 $tag" \
       --notes "conda 生态的 .conda 包（资产名带平台前缀）；索引与映射表在仓里，worker 做 302"

n=0
for f in $(find "$channel" -name '*.conda' | sort); do
    sub="$(basename "$(dirname "$f")")"
    base="$(basename "$f")"
    tmp="/tmp/$sub-$base"
    cp "$f" "$tmp"
    gh release upload "$tag" --repo "$slug" "$tmp" --clobber >/dev/null 2>&1 && n=$((n+1))
done
echo "上传 $n 个包到 release $tag"

# 发布清单（给 gen_conda_meta.py 用）：文件名/版本/size/sha256/md5
python3 - "$repo" "$channel" <<'PY'
import hashlib, json, os, sys
repo, channel = sys.argv[1], sys.argv[2]
meta = {}
for root, dirs, files in os.walk(channel):
    for f in sorted(files):
        if not f.endswith(".conda"):
            continue
        sub = os.path.basename(root)
        data = open(os.path.join(root, f), "rb").read()
        name, version, build = f[:-len(".conda")].rsplit("-", 2)
        meta.setdefault(sub, []).append({
            "filename": f, "name": name, "version": version, "build": build,
            "size": len(data),
            "sha256": hashlib.sha256(data).hexdigest(),
            "md5": hashlib.md5(data).hexdigest(),
            "asset": f"{sub}-{f}",
        })
with open(os.path.join(repo, "release-meta.json"), "w") as out:
    json.dump(meta, out, indent=2)
    out.write("\n")
print("release-meta.json 已更新")
PY
