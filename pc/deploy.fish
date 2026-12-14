#!/usr/bin/env fish

set -l REPO_DIR "$HOME/tcl-tv-headless"
set -l TV_ADDR "192.168.0.140:5555"
set -l DB "/data/data/com.android.providers.tv/databases/tv.db"
set -l M3U_OUT "$HOME/tv.m3u"
set -l BUILD_ROOT "/tmp/tv_headless"
set -l OUT_DIR "$BUILD_ROOT/out"

set -l D8 (find "$HOME/Android/Sdk/build-tools" /opt/android-sdk/build-tools -name d8 2>/dev/null | head -n 1)
if test -z "$D8"
    echo "Error: d8 not found in Android SDK build-tools"
    exit 1
end

rm -rf "$OUT_DIR" "$BUILD_ROOT/classes.dex"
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

echo "Generating $M3U_OUT from tv.db..."
set -l query 'SELECT display_number, display_name, _id FROM channels WHERE input_id = "com.tcl.tvinput/.TunerInputService/HW2" AND display_number != "" ORDER BY CAST(display_number AS INTEGER);'
set -l rows (adb -s "$TV_ADDR" shell "/data/local/tmp/ghostlock_tcl --su -c 'sqlite3 -separator \"|\" $DB \"$query\"'")

if test (count $rows) -eq 0
    echo "Error: No DVB-C channels returned from tv.db"
    exit 1
end

printf "#EXTM3U\n" > "$M3U_OUT"
for row in $rows
    set -l clean (string trim -- $row)
    test -z "$clean"; and continue
    set -l parts (string split "|" -- $clean)
    if test (count $parts) -ge 3
        printf "#EXTINF:-1 tvg-chno=\"%s\",%s. %s\nhttp://127.0.0.1:8899/tune/%s\n" "$parts[1]" "$parts[1]" "$parts[2]" "$parts[3]" >> "$M3U_OUT"
    end
end
echo "Wrote DVB-C channels to $M3U_OUT"

echo "Restarting tcl-tv-pipe.service..."
systemctl --user restart tcl-tv-pipe.service
echo "Deploy complete."
