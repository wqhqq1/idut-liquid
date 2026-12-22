#!/bin/bash
# 用法：publish.sh 分支名。把 out/ 放到一个单独的分支，只保留最近一次，不进主分支的历史。
branch=$1
rm -rf /tmp/previews && mkdir /tmp/previews && cp -r out/. /tmp/previews/
cd /tmp/previews
echo "commit $GITHUB_SHA run $GITHUB_RUN_NUMBER" > run.txt
git init -q -b "$branch" && git add -A
git -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" commit -qm "Run $GITHUB_RUN_NUMBER"
git push -qf "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY.git" "$branch"
