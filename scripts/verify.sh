#!/bin/bash
# Acceptance check for the installed app.
# Exit codes: 0 = all passed, 1 = something failed, 2 = passed but Accessibility is not granted yet.
set -uo pipefail
cd "$(dirname "$0")/.."

APP="/Applications/MouseFlow.app"
SUPPORT="$HOME/Library/Application Support/MouseFlow"
CONFIG="$SUPPORT/config.json"
STATUS="$SUPPORT/status.json"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
fails=0; pending=0

ok()   { echo "  ✓ $1"; }
bad()  { echo "  ✗ $1"; fails=$((fails + 1)); }
wait_for_user() { echo "  … $1"; pending=$((pending + 1)); }
check() { if [ "$2" = "$3" ]; then ok "$1：$2"; else bad "$1：实际 $2，应为 $3"; fi; }
get()  { plutil -extract "$2" raw -o - "$1" 2>/dev/null || echo "缺失"; }

# Slow independent work runs side by side.
swift test > "$TMP/test.log" 2>&1 & test_job=$!
swiftc -O scripts/probe.swift -o "$TMP/probe" 2> "$TMP/probe.log" & probe_job=$!

echo "[签名]"
if codesign --verify --strict "$APP" 2>/dev/null; then ok "签名有效"; else bad "签名无效"; fi
sig=$(codesign -dvv "$APP" 2>&1)
check "Bundle ID" "$(sed -n 's/^Identifier=//p' <<< "$sig")" "com.qiyao.mouseflow"
if grep -q '^Authority=' <<< "$sig"; then ok "使用证书签名，重新构建后授权不变"; else echo "  · ad-hoc 签名：重新构建后需要重新授权"; fi
[ -s "$APP/Contents/Resources/AppIcon.icns" ] && ok "图标存在" || bad "缺少 AppIcon.icns"

echo "[单元测试]"
wait $test_job; test_exit=$?
summary=$(grep -E "Executed [0-9]+ tests" "$TMP/test.log" | tail -1 | xargs)
if [ $test_exit -eq 0 ] && [ -n "$summary" ]; then ok "$summary"; else bad "swift test 失败"; tail -30 "$TMP/test.log"; fi

echo "[进程]"
pids=$(pgrep -x MouseFlow || true)
check "实例数" "$(grep -c . <<< "$pids")" "1"
pid=$(head -1 <<< "$pids")
if [ -n "$pid" ]; then
  # CPU time used over 5 s; compiling is finished, so the machine is quiet.
  wait $probe_job
  cpu_ms() { ps -o cputime= -p "$pid" | awk -F'[:.]' '{ print ($1 * 60 + $2) * 1000 + $3 * 10 }'; }
  a=$(cpu_ms); sleep 5; b=$(cpu_ms)
  pct=$(awk "BEGIN { printf \"%.1f\", ($b - $a) / 50 }")
  if awk "BEGIN { exit !($pct < 1) }"; then ok "PID ${pid}，待机 CPU ${pct}%（5 秒平均）"; else bad "PID ${pid}，待机 CPU ${pct}%"; fi
fi

echo "[配置]"
check "launchAtLogin" "$(get "$CONFIG" general.launchAtLogin)" "true"
check "useSystemAcceleration" "$(get "$CONFIG" pointer.useSystemAcceleration)" "true"
check "sensitivity" "$(get "$CONFIG" pointer.sensitivity)" "1"
echo "  · 滚动：平滑 $(get "$CONFIG" scroll.smooth)，速度 $(get "$CONFIG" scroll.speed)，精准 $(get "$CONFIG" scroll.precise)，反向 $(get "$CONFIG" scroll.reverseDirection)，触控板模拟 $(get "$CONFIG" scroll.trackpadSimulation)"

echo "[运行状态]"
[ -x "$TMP/probe" ] || { bad "探针编译失败"; cat "$TMP/probe.log"; }
rm -f "$STATUS"; "$TMP/probe" refresh   # the app writes a fresh snapshot
for _ in $(seq 20); do [ -s "$STATUS" ] && break; sleep 0.1; done
[ -s "$STATUS" ] && ok "应用有响应" || bad "应用没有更新 status.json"
check "状态来自当前进程" "$(get "$STATUS" pid)" "$pid"
login=$(get "$STATUS" loginItem)
case "$login" in
  enabled) ok "SMAppService.mainApp.status：enabled" ;;
  requiresApproval) wait_for_user "SMAppService.mainApp.status：requiresApproval，请在 系统设置 → 通用 → 登录项 中允许" ;;
  *) bad "SMAppService.mainApp.status：$login" ;;
esac
ok "指针所在屏幕刷新率：$(get "$STATUS" refreshRate) Hz"
check "空闲时滚动定时器运行" "$(get "$STATUS" scrollTimerRunning)" "false"

echo "[事件拦截]"
"$TMP/probe" taps "${pid:-0}" > "$TMP/taps.json"
tap() { python3 -c 'import json,sys; t=[x for x in json.load(open(sys.argv[1])) if x[sys.argv[2]]]; print("on" if any(x["enabled"] for x in t) else "off" if t else "none")' "$TMP/taps.json" "$1"; }
if [ "$(get "$STATUS" accessibilityTrusted)" = "true" ]; then
  ok "辅助功能权限：已授权"
  check "滚轮与按键 tap" "$(tap wheel)" "on"
  check "指针移动 tap（应关闭，指针手感不受影响）" "$(tap motion)" "off"
  "$TMP/probe" scroll > "$TMP/scroll.json"
  if [ $? -eq 3 ]; then
    echo "  · 跳过滚动实测：运行脚本的终端没有辅助功能权限"
  else
    echo "  · 滚动实测（上下各 1 行）：$(cat "$TMP/scroll.json")"
    python3 - "$TMP/scroll.json" <<'PY' && ok "原始滚轮事件被拦截，应用收到平滑事件" || bad "滚动实测不符合预期"
import json, sys
r = json.load(open(sys.argv[1]))
sys.exit(not (r["rawReachedApps"] == 0 and r["smoothEvents"] >= 4 and r["phases"][0] == 1 and r["phases"][-1] == 4))
PY
  fi
else
  check "未授权时不安装 tap" "$(tap wheel)" "none"
  wait_for_user "辅助功能未授权：系统设置 → 隐私与安全性 → 辅助功能 → 打开 MouseFlow，然后重跑本脚本"
fi

echo
if [ $fails -gt 0 ]; then echo "结果：$fails 项失败"; exit 1; fi
if [ $pending -gt 0 ]; then echo "结果：自动检查全部通过，$pending 项等待用户操作"; exit 2; fi
echo "结果：全部通过"
