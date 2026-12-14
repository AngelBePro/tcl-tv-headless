#!/system/bin/sh
GL="/data/local/tmp/ghostlock_tcl"

if ! "$GL" --su -c "true" >/dev/null 2>&1; then
  "$GL" --root --daemonize >/dev/null 2>&1
  sleep 1
fi

"$GL" --su -c "mount -t tmpfs -o remount,size=256M tmpfs /tmp" >/dev/null 2>&1

TAIL_PID=""
N=1

cleanup() {
  kill "$TAIL_PID" 2>/dev/null
  "$GL" --su -c "echo \"record_ts_en=0 tp=0\" > /proc/rhal_tp/dbg && rm -f /tmp/live_*.ts" >/dev/null 2>&1
}
trap cleanup EXIT INT TERM

"$GL" --su -c "echo \"record_ts_en=0 tp=0\" > /proc/rhal_tp/dbg && rm -f /tmp/live_*.ts" >/dev/null 2>&1

while true; do
  CUR="/tmp/live_${N}.ts"
  "$GL" --su -c "echo \"record_ts_en=1 tp=0 tspath=$CUR\" > /proc/rhal_tp/dbg" >/dev/null 2>&1

  W=0
  while [ ! -e "$CUR" ] && [ "$W" -lt 5 ]; do
    sleep 1
    W=$((W + 1))
  done

  if [ ! -e "$CUR" ]; then
    exit 1
  fi

  "$GL" --su -c "chmod 666 \"$CUR\"" >/dev/null 2>&1
  tail -c +1 -f "$CUR" 2>/dev/null &
  NEW_TAIL=$!

  if [ -n "$TAIL_PID" ]; then
    sleep 1
    kill "$TAIL_PID" 2>/dev/null
    "$GL" --su -c "rm -f \"$PREV\"" >/dev/null 2>&1
  fi

  TAIL_PID=$NEW_TAIL
  PREV=$CUR
  N=$((N + 1))

  sleep 90
  "$GL" --su -c "echo \"record_ts_en=0 tp=0\" > /proc/rhal_tp/dbg" >/dev/null 2>&1
done
