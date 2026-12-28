#!/bin/bash
# 用法：publish.sh 分支名。把 out/ 放到一个单独的分支，只保留最近一次，不进主分支的历史。
# 截图分支里没有重截的页面留着上一次的，这次截了哪些看 steps.txt。
branch=$1
remote="https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY.git"
rm -rf /tmp/previews /tmp/earlier && mkdir /tmp/previews
if [[ "$branch" == previews-* && "$branch" != previews-duo ]] && git clone -q --depth 1 -b "$branch" "$remote" /tmp/earlier 2> /dev/null; then cp /tmp/earlier/*.png /tmp/previews/ 2> /dev/null; fi
cp -r out/. /tmp/previews/
cd /tmp/previews
echo "commit $GITHUB_SHA run $GITHUB_RUN_NUMBER" > run.txt
git init -q -b "$branch" && git add -A
git -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" commit -qm "Run $GITHUB_RUN_NUMBER"
git push -qf "$remote" "$branch"
