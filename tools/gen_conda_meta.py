#!/usr/bin/env python3
"""由发布清单生成 conda 频道的两样 metadata：

  packages.json          映射表：协议路径 → release 资产 URL（worker 据此 302）
  <subdir>/repodata.json 索引：客户端读的频道索引（包不在这里，只有索引）

用法：
    python3 tools/gen_conda_meta.py --meta release-meta.json --tag v0.1.0

release-meta.json 由发布流程生成（每个包：filename/name/version/build/size/sha256/asset）。
"""

import argparse
import json
import os

try:
    import zstandard
except ImportError:
    raise SystemExit("需要 zstandard：pip3 install zstandard")

# 索引里给客户端的文件名（客户端自己拼 <channel>/<subdir>/<这个文件名>）
INDEX_NAME = "packages.conda"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--meta", default="release-meta.json")
    ap.add_argument("--tag", required=True, help="release tag")
    ap.add_argument("--repo", default="x-cmd/conda-pkg")
    ap.add_argument("--out-root", default=".")
    args = ap.parse_args()

    with open(args.meta, encoding="utf-8") as f:
        meta = json.load(f)

    base = f"https://github.com/{args.repo}/releases/download/{args.tag}"
    mapping = {}
    for subdir, pkgs in meta.items():
        index = {
            "info": {"subdir": subdir},
            "packages": {},
            "packages.conda": {},
            "removed": [],
        }
        for p in pkgs:
            asset_url = f"{base}/{p['asset']}"
            # 客户端请求的是 <channel>/<subdir>/<filename>（它不认索引里的绝对 url）
            protocol_path = f"{subdir}/{p['filename']}"
            mapping[protocol_path] = asset_url
            index["packages.conda"][p["filename"]] = {
                "build": p["build"],
                "build_number": 0,
                "depends": [],
                "constrains": [],
                "license": "Apache-2.0",
                # 注：不要写 "digest" 字段 —— pixi 0.87 见到它会按 sparse repodata(v3) 解析而失败
                "md5": p.get("md5", ""),
                "name": p["name"],
                "sha256": p["sha256"],
                "size": p["size"],
                "subdir": subdir,
                "timestamp": p.get("timestamp", 1767225600000),
                "version": p["version"],
                # 注：不要写 "url" 字段 —— pixi 见到它会改走另一条解析路径（sparse repodata）
                # 而失败。客户端自己拼 <channel>/<subdir>/<file>，由 worker 302 到 release。
            }
        d = os.path.join(args.out_root, subdir)
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "repodata.json"), "w", encoding="utf-8") as f:
            json.dump(index, f, indent=2, sort_keys=True)
            f.write("\n")
        # .zst 也要给：pixi 0.87 只读 repodata.json.zst，不回落 .json
        # （内容是 v1 结构，没问题；别加 "digest" 字段 —— 那个会让它按 v3(sparse) 解析而失败）
        cctx = zstandard.ZstdCompressor(level=19)
        with open(os.path.join(d, "repodata.json.zst"), "wb") as f:
            f.write(cctx.compress(json.dumps(index, indent=2, sort_keys=True).encode()))
        print(f"{subdir}: {len(index['packages.conda'])} packages")

    # noarch：客户端一定会去问它，空的也要有
    d = os.path.join(args.out_root, "noarch")
    os.makedirs(d, exist_ok=True)
    empty = {"info": {"subdir": "noarch"}, "packages": {}, "packages.conda": {}, "removed": []}
    with open(os.path.join(d, "repodata.json"), "w", encoding="utf-8") as f:
        json.dump(empty, f, indent=2, sort_keys=True)
        f.write("\n")
    cctx = zstandard.ZstdCompressor(level=19)
    with open(os.path.join(d, "repodata.json.zst"), "wb") as f:
        f.write(cctx.compress(json.dumps(empty, indent=2, sort_keys=True).encode()))
    print("noarch: 0 packages")

    with open(os.path.join(args.out_root, "packages.json"), "w", encoding="utf-8") as f:
        json.dump({"conda": dict(sorted(mapping.items()))}, f, indent=2)
        f.write("\n")
    print(f"packages.json: {len(mapping)} 条映射")


if __name__ == "__main__":
    main()
