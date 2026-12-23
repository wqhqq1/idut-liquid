#!/bin/bash
# 看 changed.txt，决定这次截哪些页面、要开哪些模拟器。手动运行时全部截。
[ "$1" = workflow_dispatch ] && { echo "only="; echo 'devices=["phone","pad"]'; exit; }
only=$(sed 's/#.*//' "$(dirname "$0")/changed.txt" | xargs)
devices=()
for page in $only; do [[ "$page" == *ipad* ]] || { devices+=('"phone"'); break; }; done
[[ "$only" == *ipad* ]] && devices+=('"pad"')
echo "only=$only"
echo "devices=[$(IFS=,; echo "${devices[*]}")]"
