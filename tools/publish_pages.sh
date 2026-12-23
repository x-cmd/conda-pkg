#!/usr/bin/env bash
# 把频道推到 gh-pages 分支（孤儿提交，覆盖历史）。
#
#   tools/publish_pages.sh [频道目录]
#
# 为什么要孤儿提交：每次发版都换一批 .conda，历史里堆着旧二进制会让仓越滚越大。
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/.." && pwd)"
channel="${1:-$repo/channel}"

[ -d "$channel" ] || { echo "频道目录不存在：$channel" >&2; exit 1; }
[ -f "$channel/osx-arm64/repodata.json" ] || { echo "频道不完整（缺 repodata）" >&2; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

git -C "$work" init -q
git -C "$work" remote add origin "$(git -C "$repo" remote get-url origin)"

# CI 里 checkout 把凭据放在 http.extraheader 配置里（不在 remote URL 里）——
# 临时仓要把它抄过来，否则 push 会要用户名
extraheader="$(git -C "$repo" config --get http.https://github.com/.extraheader || true)"
if [ -n "$extraheader" ]; then
    git -C "$work" config http.https://github.com/.extraheader "$extraheader"
fi

# 只取频道内容，不带任何历史
cp -R "$channel"/. "$work"/
printf '.DS_Store\n' > "$work/.gitignore"

git -C "$work" add -A
tree="$(git -C "$work" write-tree)"

# 真正的孤儿提交：没有父提交 ⇒ 历史只有这一份，旧的二进制一并丢掉
export GIT_AUTHOR_NAME="${GIT_AUTHOR_NAME:-x-cmd-bot}"
export GIT_AUTHOR_EMAIL="${GIT_AUTHOR_EMAIL:-bot@x-cmd.com}"
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME"
export GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
commit="$(git -C "$work" commit-tree "$tree" -m "channel: 更新频道（$(date +%Y-%m-%d)）")"

git -C "$work" push -q --force origin "$commit":refs/heads/gh-pages
echo "published: $commit"
