#!/usr/bin/env python3
import http.server
import socketserver
import subprocess
import threading
import time

TV_ADDR = "192.168.0.140:5555"
tune_lock = threading.Lock()
active_gen = 0

def adb(*args, detach=False):
    cmd = ["adb", "-s", TV_ADDR, "shell"]
    if detach:
        cmd.append("-n")
    cmd.extend(args)
    return subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)

def tune_channel(ch_id):
    subprocess.run(["adb", "connect", TV_ADDR], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    res = adb("ps -A | grep '[a]pp_process'")
    if not res.stdout.strip():
        adb("am force-stop com.tcl.tv")
        adb("trap '' HUP; CLASSPATH=/data/local/tmp/HeadlessTuner.dex /system/bin/app_process /data/local/tmp HeadlessTuner " + ch_id + " </dev/null >/dev/null 2>&1 &", detach=True)
        time.sleep(2.0)
    else:
        adb("echo " + ch_id + " > /data/local/tmp/tune_id")
        time.sleep(0.5)

class TunerHandler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def do_GET(self):
        global active_gen
        if not self.path.startswith("/tune/"):
            self.send_error(404)
            return
        ch_id = self.path.split("/tune/", 1)[1].strip()
        if not ch_id.isdigit():
            self.send_error(400)
            return
        with tune_lock:
            active_gen += 1
            my_gen = active_gen
            tune_channel(ch_id)
        self.send_response(200)
        self.send_header("Content-Type", "video/mp2t")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Connection", "close")
        self.end_headers()
        stream_proc = subprocess.Popen(
            ["adb", "-s", TV_ADDR, "exec-out", "sh /data/local/tmp/tv_stream.sh"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            bufsize=0
        )
        try:
            while active_gen == my_gen:
                chunk = stream_proc.stdout.read(65536)
                if not chunk:
                    break
                self.wfile.write(chunk)
        except (BrokenPipeError, ConnectionResetError):
            pass
        finally:
            stream_proc.terminate()
            stream_proc.wait()
    def log_message(self, fmt, *args):
        pass

class ThreadedHTTPServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True

if __name__ == "__main__":
    server = ThreadedHTTPServer(("127.0.0.1", 8899), TunerHandler)
    print("TV HTTP bridge listening on http://127.0.0.1:8899")
    server.serve_forever()
