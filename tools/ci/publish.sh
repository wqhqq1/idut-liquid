#!/bin/bash
# 把截图和编译日志放到 previews 分支，只保留最近一次，不进主分支的历史。
rm -rf /tmp/previews && mkdir /tmp/previews && cp -r out/. /tmp/previews/
cd /tmp/previews
echo "提交 $GITHUB_SHA，第 $GITHUB_RUN_NUMBER 次运行" > run.txt
git init -q -b previews && git add -A
git -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" commit -qm "预览截图 #$GITHUB_RUN_NUMBER"
git push -qf "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY.git" previews
