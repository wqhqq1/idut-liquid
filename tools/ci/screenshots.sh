#!/bin/bash
# 在模拟器里打开每个页面并截图。全部用演示数据，不登录，也不联网读学校数据。
# 平时只截 changed.txt 里写的那几页，手动运行编译流程时（ONLY 为空）才全部截。
# 用法：screenshots.sh phone|pad，编译前可以先用 boot-phone|boot-pad 让模拟器开机。
if [[ "$1" != boot-* ]]; then
  app=$(find build/Build/Products -maxdepth 2 -name '*.app' | head -1)
  bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
  echo "app: $app ($bundle)" | tee -a out/env.txt
  plutil -p "$app/Info.plist" > out/info-plist.txt
fi
day=2026-12-22

note() { echo "$(date +%T) $*" | tee -a out/steps.txt; }
# 模拟器偶尔会卡住，每条命令都限时。
sim() { local limit=$1; shift; perl -e 'alarm shift; exec @ARGV' "$limit" xcrun simctl "$@"; }

# 这一页这次要不要截。
want() { [ -z "$ONLY" ] || [[ " $ONLY " == *" $1 "* ]]; }

pick() { xcrun simctl list devices available | grep -E "$1" | head -1 | grep -oE '[0-9A-F-]{36}'; }

shot() { # 设备 文件名 时间 其余为启动参数
  local device=$1 name=$2 time=$3; shift 3
  want "$name" || return 0
  sim 20 status_bar "$device" override --time "$time" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 > /dev/null 2>&1
  sim 60 launch --terminate-running-process "$device" "$bundle" \
    -AppleLanguages "(zh-Hans)" -AppleLocale zh_CN -demoNow "${day}T$time" "$@" > /dev/null || echo "启动失败: $name" | tee -a out/problems.txt
  sleep "${WAIT:-5}"
  # 系统繁忙时截图可能超时，重试后再检查文件，避免误把旧图当成本次结果。
  if ! sim 50 io "$device" screenshot --type=png "out/$name.png" > /dev/null 2>&1; then
    sleep 6
    sim 60 io "$device" screenshot --type=png "out/$name.png"
  fi
  test -s "out/$name.png" || echo "截图缺失: $name" | tee -a out/problems.txt
  # 应用还活着才算正常。
  sim 20 spawn "$device" launchctl list 2>/dev/null | grep -q "$bundle" || echo "闪退: $name" | tee -a out/problems.txt
  note "$name"
}

# 保持同一进程，退后台后让演示时钟走到傍晚，分别检查中间帧和落点。
sky_return() {
  local device=$1 before after
  want 98-sky-before || want 99-sky-resume || want 100-sky-after || return 0
  before=$(sim 60 launch --terminate-running-process "$device" "$bundle" -AppleLanguages "(zh-Hans)" -AppleLocale zh_CN \
    -demo YES -demoNow "${day}T09:20" -skipBackgroundHours 9 -slowSky YES | tail -1)
  sleep 6
  sim 40 io "$device" screenshot --type=png out/98-sky-before.png > /dev/null 2>&1
  note 98-sky-before
  sim 60 launch "$device" com.apple.Preferences > /dev/null
  sleep 5
  after=$(sim 60 launch "$device" "$bundle" | tail -1)
  note "切换前后进程 $before / $after"
  if [[ -z "$before" || "$before" != "$after" ]]; then
    echo "退后台后进程改变" | tee -a out/problems.txt
  fi
  sleep 9
  sim 40 io "$device" screenshot --type=png out/99-sky-resume.png > /dev/null 2>&1
  note 99-sky-resume
  sleep 22
  sim 40 io "$device" screenshot --type=png out/100-sky-after.png > /dev/null 2>&1
  note 100-sky-after
}

prepare() { # 设备
  note "等待开机"
  sim 600 bootstatus "$1" -b > /dev/null; note "已开机"
  # 刚开机时系统还在整理数据，安装会很慢，也可能要多试一次。
  sim 400 install "$1" "$app" || { note "重新安装"; sim 400 install "$1" "$app"; } ||
    { echo "应用没装上" | tee -a out/problems.txt; exit 1; }
  note "已安装"
  # 先开一次再截图，跳过第一次启动的慢。
  sim 180 launch "$1" "$bundle" -demo YES > /dev/null; sleep 20
}

# 灵动岛只有应用不在前台时才显示，所以切到系统设置再截。
island() { # 设备 now|later 等几秒 文件名 [再等几秒 文件名]
  local device=$1 kind=$2; shift 2
  want "$2" || return 0
  sim 60 launch --terminate-running-process "$device" "$bundle" -AppleLanguages "(zh-Hans)" -AppleLocale zh_CN -demo YES -startClassTrial "$kind" ${CLASS:+-startClassName "$CLASS"} > /dev/null
  sleep $([ "$kind" = later ] && echo 4 || echo 7)
  # later 要看应用关掉以后到点还会不会上岛。
  # 弹开只有几秒，所以留在主屏幕，不再去开系统设置。
  if [ "$kind" = later ]; then sim 20 terminate "$device" "$bundle"; else sim 60 launch "$device" com.apple.Preferences > /dev/null; fi
  # 到点弹开的样子只有几秒，连拍几张，留下黑色最多的那张。
  if [ "$kind" = later ]; then
    local n; for n in $(seq 1 18); do sim 40 io "$device" screenshot --type=png "out/burst-$n.png" > /dev/null 2>&1; sleep 1; done
    python3 tools/ci/darkest.py "out/$2.png" out/burst-*.png; note "$2"; return
  fi
  # 刚开机的模拟器画第一个实时活动要好几分钟，没撑开就再等等。
  local n; while [ $# -gt 1 ]; do
    sleep "$1"
    for n in $(seq 1 12); do
      sim 40 io "$device" screenshot --type=png "out/$2.png" > /dev/null 2>&1
      python3 tools/ci/island_up.py "out/$2.png" 50000 >> out/steps.txt && break; sleep 8
    done
    note "$2"; shift 2
  done
}

phone_shots() {
  local phone; phone=$(pick 'iPhone 17 \('); prepare "$phone"
  shot "$phone" 77-buttons-electricity 09:20 -demo YES -startPage widgets -startWidgetButtons electricity
  shot "$phone" 73-electricity 09:20 -demo YES -startPage electricity
  shot "$phone" 74-electricity-dark 20:10 -demo YES -startPage electricity -appearance dark
  shot "$phone" 75-electricity-recharge 09:20 -demo YES -startSheet electricity
  shot "$phone" 76-electricity-recharge-full 09:20 -demo YES -startSheet electricity -startExpanded YES
  shot "$phone" 79-low-widgets 09:20 -demo YES -startPage widgets -startWidgetButtons low
  shot "$phone" 80-about 09:20 -demo YES -startPage about
  shot "$phone" 78-low-balance 09:20 -demo YES -startPage lowBalance
  shot "$phone" 50-net 09:20 -demo YES -startSheet network
  shot "$phone" 62-net-loading 09:20 -demo YES -startSheet network -startLoading YES
  shot "$phone" 63-net-loading-full 09:20 -demo YES -startSheet network -startLoading YES -startExpanded YES
  shot "$phone" 51-net-full 09:20 -demo YES -startSheet network -startExpanded YES
  shot "$phone" 64-net-typing 09:20 -demo YES -startSheet network -startTyping YES
  shot "$phone" 65-recharge-typing-full 09:20 -demo YES -startSheet recharge -startTyping YES -startExpanded YES
  shot "$phone" 04-timetable 09:20 -demo YES -startTab timetable
  shot "$phone" 66-course-editor 09:20 -demo YES -startTab timetable -startCourseEditor YES
  shot "$phone" 67-class-island 09:20 -demo YES -startPage classIsland
  shot "$phone" 15-widgets 09:20 -demo YES -startPage widgets
  shot "$phone" 58-buttons-network 09:20 -demo YES -startPage widgets -startWidgetButtons network
  shot "$phone" 59-buttons-balance 09:20 -demo YES -startPage widgets -startWidgetButtons balance
  shot "$phone" 53-network 09:20 -demo YES -startPage network
  shot "$phone" 94-sports-dashboard 09:20 -demo YES -startPage widgets -startWidgetButtons sports
  shot "$phone" 95-sports-dashboard-dark 20:10 -demo YES -startPage widgets -startWidgetButtons sports -appearance dark
  shot "$phone" 96-home-progress 09:20 -demo YES -homeCards '(network,sports,trends)' -addedElectricity YES
  shot "$phone" 97-home-progress-mid 09:20 -demo YES -homeCards '(network,sports,trends)' -addedElectricity YES -slowHomeProgress YES
  shot "$phone" 54-home-bottom 09:20 -demo YES -startAtBottom YES
  shot "$phone" 55-home-cards 09:20 -demo YES -startPage homeCards
  shot "$phone" 33-lock 09:20 -demo YES -startPage widgets -startAtBottom YES
  shot "$phone" 56-network-dark 20:10 -demo YES -startPage network -appearance dark
  sim 20 ui "$phone" content_size accessibility-large
  shot "$phone" 57-home-bottom-large-text 09:20 -demo YES -startAtBottom YES
  sim 20 ui "$phone" content_size large
  shot "$phone" 52-net-dark 20:10 -demo YES -startSheet network -startExpanded YES -appearance dark
  shot "$phone" 48-sports-reads 09:20 -demo YES -startPage sportsReads
  shot "$phone" 49-widget-reads 09:20 -demo YES -startPage widgetReads
  shot "$phone" 01-welcome 17:30
  WAIT=16 shot "$phone" 41-recharge 09:20 -demo YES -startSheet recharge
  shot "$phone" 81-recharge-icons 09:20 -demo YES -startSheet network -startExpanded YES -startWayIcons YES
  shot "$phone" 82-recharge-icons-dark 20:10 -demo YES -startSheet network -startExpanded YES -startWayIcons YES -appearance dark
  shot "$phone" 85-recharge-closed 00:12 -demo YES -startSheet recharge -startClosed YES
  shot "$phone" 86-network-closed 00:12 -demo YES -startSheet network -startClosed YES
  shot "$phone" 87-electricity-closed-full 00:12 -demo YES -startSheet electricity -startClosed YES -startExpanded YES
  shot "$phone" 72-recharge-loading 09:20 -demo YES -startSheet recharge -startLoading YES
  shot "$phone" 37-recharge-full 09:20 -demo YES -startSheet recharge -startExpanded YES
  shot "$phone" 42-recharge-dark 20:10 -demo YES -startSheet recharge -appearance dark
  shot "$phone" 43-paying 09:20 -demo YES -startSheet recharge -startPaying YES
  shot "$phone" 02-home 09:20 -demo YES
  sky_return "$phone"
  shot "$phone" 03-home-dark 20:10 -demo YES -appearance dark
  shot "$phone" 92-home-monthly 09:20 -demo YES -homeMetric monthlySpending
  shot "$phone" 93-home-traffic 20:10 -demo YES -homeMetric traffic -appearance dark
  # 周末没有课，下面的卡片能露出来。
  day=2026-12-26
  shot "$phone" 31-home-weekend 10:00 -demo YES
  shot "$phone" 32-home-weekend-dark 20:10 -demo YES -appearance dark
  day=2026-12-22
  WAIT=9 shot "$phone" 61-login-renewed 09:20 -demo YES -startExpiredWeb YES
  WAIT=9 shot "$phone" 71-web-recording 09:20 -demo YES -startExpiredWeb YES -recordsPages YES
  shot "$phone" 38-profile-bottom 09:20 -demo YES -startTab profile -startAtBottom YES
  shot "$phone" 05-timetable-dark 14:00 -demo YES -startTab timetable -appearance dark
  shot "$phone" 06-services 09:20 -demo YES -startTab services
  shot "$phone" 07-exams 09:20 -demo YES -startPage exams
  shot "$phone" 08-card 09:20 -demo YES -startPage card
  shot "$phone" 88-monthly-spending 20:10 -demo YES -startPage card -startMonthlySpending YES -appearance dark
  shot "$phone" 89-dashboard 09:20 -demo YES -startPage widgets -startWidgetButtons charts
  shot "$phone" 90-dashboard-dark 20:10 -demo YES -startPage widgets -startWidgetButtons charts -appearance dark
  shot "$phone" 09-profile 09:20 -demo YES -startTab profile
  shot "$phone" 10-search 09:20 -demo YES -startTab search
  shot "$phone" 13-signin 17:30 -startSignIn YES
  shot "$phone" 16-widgets-dark 20:10 -demo YES -startPage widgets -appearance dark
  shot "$phone" 19-card-filter 20:10 -demo YES -startPage card -startTradeFilter panel
  shot "$phone" 20-card-range 20:10 -demo YES -startPage card -startTradeFilter range
  # 模拟器画码很慢，要多等一会儿。
  WAIT=25 shot "$phone" 40-paycode 11:50 -demo YES -startSheet payCode
  WAIT=25 shot "$phone" 81-paycode-full 11:50 -demo YES -startSheet payCode -startExpanded YES
  shot "$phone" 82-paycode-loading 11:50 -demo YES -startSheet payCode -startLoading YES
  shot "$phone" 83-paycode-paid 11:50 -demo YES -startSheet payCode -startPaying YES
  WAIT=25 shot "$phone" 84-paycode-dark 20:10 -demo YES -startSheet payCode -appearance dark
  # 付款码的白底是不是真的做成了 HDR。
  sim 40 spawn "$phone" log show --last 4m --style compact --predicate 'eventMessage CONTAINS "iDUT-HDR"' 2>/dev/null | grep -o 'iDUT-HDR.*' | sort | uniq -c > out/hdr.txt
  shot "$phone" 36-home-actions 09:20 -demo YES -startPage homeActions
  shot "$phone" 44-sports 09:20 -demo YES -startPage sports
  shot "$phone" 45-sports-dark 20:10 -demo YES -startPage sports -appearance dark
  shot "$phone" 46-reminders 09:20 -demo YES -startPage reminders
  shot "$phone" 47-trade 20:10 -demo YES -startPage card -startTradeDetail YES
  shot "$phone" 14-card-closed 23:55 -demo YES -startPage card
  shot "$phone" 17-card-dark 20:10 -demo YES -startPage card -appearance dark -startWaterCode YES
  # 切到别的应用，看灵动岛收起时的样子。
  if want 18-island; then
    # 刚开机的模拟器画第一个实时活动要好几分钟，等到它撑开为止。
    sim 60 launch "$phone" com.apple.Preferences > /dev/null
    local n; for n in $(seq 1 24); do
      sleep 8; sim 40 io "$phone" screenshot --type=png out/18-island.png > /dev/null 2>&1
      python3 tools/ci/island_up.py out/18-island.png >> out/steps.txt && break
    done
    note 18-island
    # 小组件照着共用存储画按钮，看里面记了码在岛上没有。再开一次应用，几秒后收掉，看记的有没有跟着变。
    local shared; shared=$(sim 20 get_app_container "$phone" "$bundle" groups | awk '/group.local.idut.liquid/ {print $NF}')/local.idut.widget.json
    local said='import json,sys; print(sys.argv[2], "岛上" if json.load(open(sys.argv[1])).get("waterShownUntil") else "不在岛上")'
    python3 -c "$said" "$shared" "放上去以后记着：" >> out/steps.txt 2>&1
    sim 60 launch --terminate-running-process "$phone" "$bundle" -AppleLanguages "(zh-Hans)" -AppleLocale zh_CN -demoNow "${day}T20:10" -demo YES -startWaterCode YES -startWaterEnd 8 > /dev/null
    sleep 25; python3 -c "$said" "$shared" "收掉以后记着：" >> out/steps.txt 2>&1
    sim 40 spawn "$phone" log show --last 2m --style compact --predicate 'subsystem == "local.idut.liquid"' 2>/dev/null | cut -c1-200 | tail -5 >> out/steps.txt
    sim 60 launch "$phone" com.apple.Preferences > /dev/null; sleep 4
    sim 40 io "$phone" screenshot --type=png out/18-island-closed.png > /dev/null 2>&1
  fi
  shot "$phone" 30-shortcuts 09:20 -demo YES -startPage shortcuts
  # 放几条自动更新的记录，看“我的”里怎么写。
  local group; group=$(sim 20 get_app_container "$phone" "$bundle" groups | awk '/group.local.idut.liquid/ {print $NF}')
  if [ -d "$group" ]; then
    python3 -c 'import json,sys,time; now=time.time()-978307200; json.dump({"times":[now-60*m for m in (4,29,52,1500)]}, open(sys.argv[1]+"/local.idut.reload.balance.json","w"))' "$group"
    python3 -c 'import json,sys; json.dump({"times":[],"problem":"最近一次没读到，多半是体育平台的登录过期了，打开应用会重新登录"}, open(sys.argv[1]+"/local.idut.reload.sports.json","w"))' "$group"
    echo '{"at":0,"next":0}' > "$group/local.idut.reload.visit.sports.systemMedium.json"
  else echo "没找到共享容器: $group" >> out/steps.txt; fi
  shot "$phone" 35-auto-updates 09:20 -demo YES -startTab profile -startAtBottom YES
  sim 20 ui "$phone" content_size extra-extra-extra-large
  shot "$phone" 34-lock-large 09:20 -demo YES -startPage widgets -startAtBottom YES
  sim 20 ui "$phone" content_size accessibility-large
  shot "$phone" 11-home-large-text 09:20 -demo YES
  shot "$phone" 12-timetable-large-text 09:20 -demo YES -startTab timetable
  # 放在最后：试上岛会约好过几分钟叫醒应用，叫醒的那次不带演示参数，会盖住别的截图。
  sim 20 ui "$phone" content_size large > /dev/null 2>&1
  island "$phone" now 10 68-island-compact
  CLASS=大学物理实验 island "$phone" now 10 68-island-long
  island "$phone" now 130 69-island-in-class
  island "$phone" later 9 70-island-expanded
}

pad_shots() {
  local pad; pad=$(pick 'iPad Pro 11-inch'); prepare "$pad"
  WAIT=15 shot "$pad" 109-ipad-card 09:20 -demo YES -startPage card
  shot "$pad" 110-ipad-electricity 09:20 -demo YES -startPage electricity
  shot "$pad" 21-ipad-home 09:20 -demo YES
  shot "$pad" 31-ipad-network 09:20 -demo YES -startPage network
  shot "$pad" 91-ipad-dashboard 09:20 -demo YES -startPage widgets -startWidgetButtons charts
  shot "$pad" 26-ipad-widgets 09:20 -demo YES -startPage widgets
  shot "$pad" 22-ipad-timetable 14:00 -demo YES -startTab timetable
  shot "$pad" 23-ipad-services-dark 09:20 -demo YES -startTab services -appearance dark
  shot "$pad" 24-ipad-welcome 06:30
  shot "$pad" 25-ipad-signin 17:30 -startSignIn YES
  WAIT=14 shot "$pad" 27-ipad-paycode 11:50 -demo YES -startSheet payCode
  WAIT=9 shot "$pad" 28-ipad-recharge 09:20 -demo YES -startSheet recharge
  WAIT=9 shot "$pad" 30-ipad-net 09:20 -demo YES -startSheet network
  # 不带任何参数，和用户第一次打开一样，应该马上弹出通知权限。
  if want 29-ipad-first-launch; then
    sim 60 launch --terminate-running-process "$pad" "$bundle" > /dev/null; sleep 8
    sim 40 io "$pad" screenshot --type=png out/29-ipad-first-launch.png > /dev/null 2>&1; note 29-ipad-first-launch
  fi
}

case "$1" in
  boot-phone) xcrun simctl boot "$(pick 'iPhone 17 \(')"; exit 0 ;;
  boot-pad) xcrun simctl boot "$(pick 'iPad Pro 11-inch')"; exit 0 ;;
  phone) phone_shots ;;
  pad) pad_shots ;;
esac

mkdir -p out/crashes; cp ~/Library/Logs/DiagnosticReports/*.ips out/crashes/ 2>/dev/null
ls -la out; test ! -f out/problems.txt
