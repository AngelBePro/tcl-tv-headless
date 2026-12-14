function tv --description "List or headlessly tune TCL DVB-C channels"
    set -l TV_ADDR "192.168.0.140:5555"
    set -l SU "/data/local/tmp/ghostlock_tcl --su -c"
    set -l DB "/data/data/com.android.providers.tv/databases/tv.db"

    adb connect $TV_ADDR >/dev/null 2>&1

    if test (count $argv) -eq 0
        adb -s $TV_ADDR shell "$SU \"sqlite3 -column -header $DB 'SELECT display_number AS CH, display_name AS NAME, _id AS ID FROM channels ORDER BY CAST(display_number AS INTEGER);'\""
        return
    end

    set -l ch_num $argv[1]
    set -l ch_id (adb -s $TV_ADDR shell "$SU \"sqlite3 $DB 'SELECT _id FROM channels WHERE display_number = \\\"$ch_num\\\" LIMIT 1;'\"" | string trim)

    if test -z "$ch_id"
        echo "Channel $ch_num not found in tv.db"
        return 1
    end

    set -l running (adb -s $TV_ADDR shell "ps -A | grep '[a]pp_process'")
    if test -z "$running"
        adb -s $TV_ADDR shell "am force-stop com.tcl.tv"
        adb -s $TV_ADDR shell -n "trap '' HUP; CLASSPATH=/data/local/tmp/HeadlessTuner.dex /system/bin/app_process /data/local/tmp HeadlessTuner $ch_id </dev/null >/dev/null 2>&1 &"
        sleep 2
    else
        adb -s $TV_ADDR shell "echo $ch_id > /data/local/tmp/tune_id"
    end

    echo "Headlessly tuned channel $ch_num (_id=$ch_id)"
end
