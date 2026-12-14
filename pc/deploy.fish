#!/usr/bin/env fish

set -l REPO_DIR "$HOME/tcl-tv-headless"
set -l TV_ADDR "192.168.0.140:5555"
set -l M3U_OUT "$HOME/tv.m3u"
set -l BUILD_ROOT "/tmp/tv_headless"
set -l OUT_DIR "$BUILD_ROOT/out"
set -l LOCAL_DB "$BUILD_ROOT/tv.db"
set -l GEN_PY "$BUILD_ROOT/generate_m3u.py"

set -l D8 (find "$HOME/Android/Sdk/build-tools" /opt/android-sdk/build-tools -name d8 2>/dev/null | head -n 1)
if test -z "$D8"
    echo "Error: d8 not found in Android SDK build-tools"
    exit 1
end

rm -rf "$OUT_DIR" "$BUILD_ROOT/classes.dex" "$LOCAL_DB" "$GEN_PY"
mkdir -p "$OUT_DIR"

echo "Compiling HeadlessTuner.java..."
javac --release 8 -Xlint:-options -sourcepath "$REPO_DIR/stubs" -d "$OUT_DIR" "$REPO_DIR/android/HeadlessTuner.java"; or exit 1

set -l LIB_ARGS
if test -f "$BUILD_ROOT/framework.jar"
    set -a LIB_ARGS --lib "$BUILD_ROOT/framework.jar"
end
set -l ANDROID_JAR (find "$HOME/Android/Sdk/platforms" /opt/android-sdk/platforms -name "android.jar" 2>/dev/null | tail -n 1)
if test -n "$ANDROID_JAR"
    set -a LIB_ARGS --lib "$ANDROID_JAR"
end

echo "Packaging DEX with $D8..."
"$D8" $LIB_ARGS --output "$BUILD_ROOT" "$OUT_DIR"/HeadlessTuner*.class; or exit 1

echo "Connecting to $TV_ADDR..."
adb connect "$TV_ADDR" >/dev/null 2>&1
adb -s "$TV_ADDR" push "$BUILD_ROOT/classes.dex" /data/local/tmp/HeadlessTuner.dex; or exit 1

echo "Pulling tv.db from TV..."
adb -s "$TV_ADDR" shell "/data/local/tmp/ghostlock_tcl --su -c 'cp /data/data/com.android.providers.tv/databases/tv.db /data/local/tmp/tv.db && chmod 644 /data/local/tmp/tv.db'"; or exit 1
adb -s "$TV_ADDR" pull /data/local/tmp/tv.db "$LOCAL_DB"; or exit 1
adb -s "$TV_ADDR" shell "/data/local/tmp/ghostlock_tcl --su -c 'rm -f /data/local/tmp/tv.db'" >/dev/null 2>&1

python3 -c '
import sqlite3, sys
conn = sqlite3.connect("/tmp/tv_headless/tv.db")
rows = conn.execute(
    "SELECT display_number, display_name, _id FROM channels "
    "WHERE input_id = '\''com.tcl.tvinput/.TunerInputService/HW2'\'' "
    "AND display_number IS NOT NULL AND display_number != '\'''\'' "
    "ORDER BY CAST(display_number AS INTEGER)"
).fetchall()
conn.close()
lines = ["#EXTM3U"]
for chno, name, cid in rows:
    lines.append(f"#EXTINF:-1 tvg-chno=\"{chno}\",{chno}. {name}")
    lines.append(f"http://127.0.0.1:8899/tune/{cid}")
with open("/home/angelbepro/tv.m3u", "w", encoding="utf-8") as f:
    f.write("\n".join(lines) + "\n")
print(f"Wrote {len(rows)} DVB-C channels to /home/angelbepro/tv.m3u")
sys.exit(0 if rows else 1)
'
set -l py_status $status
rm -f "$LOCAL_DB"
if test "$py_status" -ne 0
    echo "Error: No DVB-C channels written to $M3U_OUT"
    exit 1
end

echo "Restarting tcl-tv-pipe.service..."
systemctl --user restart tcl-tv-pipe.service
echo "Deploy complete."
