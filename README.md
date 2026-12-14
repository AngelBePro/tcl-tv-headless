# TCL TV Headless DVB-C Streamer

Headless MPEG-TS streaming from a rooted TCL Android 12 TV (Realtek RTD2875P) to `mpv` and VLC over a local HTTP tuner bridge.

## Layout
- `android/HeadlessTuner.java` — `app_process` tuner holding a headless `TvInputManager` session with `BinderInternal.joinThreadPool()`, `Looper.prepareMainLooper()`, and `ImageReader` surface.
- `android/tv_stream.sh` — On-device stream script reading from `tmpfs`.
- `pc/tv_bridge.py` — Local HTTP bridge (`127.0.0.1:8899`) handling `/tune/<_id>` and streaming `adb exec-out`.
- `pc/tv.fish` — Fish shell helper to list channels or retune via `/data/local/tmp/tune_id`.
- `systemd/tcl-tv-pipe.service` — User service managing `tv_bridge.py`.
