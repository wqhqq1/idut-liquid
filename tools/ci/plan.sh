#!/bin/bash
# Duo 的开合是一组连续操作。普通手机和平板仍按页截图。
[ "$1" = workflow_dispatch ] && { echo "only="; echo 'devices=["phone","pad","duo"]'; exit; }
only=$(sed 's/#.*//' "$(dirname "$0")/changed.txt" | xargs)
devices=()
for page in $only; do
  if [[ "$page" != *ipad* && "$page" != duo ]]; then devices+=('"phone"'); break; fi
done
[[ "$only" == *ipad* ]] && devices+=('"pad"')
[[ " $only " == *" duo "* ]] && devices+=('"duo"')
echo "only=$only"
echo "devices=[$(IFS=,; echo "${devices[*]}")]"
