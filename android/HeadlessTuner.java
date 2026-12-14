import android.media.ImageReader;
import android.media.tv.ITvInputManager;
import android.media.tv.TvInputManager;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.ServiceManager;
import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.io.FileWriter;
import java.io.PrintWriter;
import java.lang.reflect.Constructor;

public class HeadlessTuner {
    private static TvInputManager.Session activeSession = null;
    private static ImageReader imageReader = null;
    private static String pendingChannelId = "6";

    private static synchronized void log(String msg, Throwable t) {
        try (PrintWriter pw = new PrintWriter(new FileWriter("/data/local/tmp/tuner.log", true))) {
            pw.println(msg);
            if (t != null) t.printStackTrace(pw);
        } catch (Exception ignored) {}
    }

    public static void main(String[] args) throws Exception {
        new File("/data/local/tmp/tuner.log").delete();
        if (args.length > 0) pendingChannelId = args[0];
        log("START channelId=" + pendingChannelId, null);

        new Thread(() -> {
            try {
                Class.forName("com.android.internal.os.BinderInternal")
                     .getMethod("joinThreadPool")
                     .invoke(null);
            } catch (Throwable t) {
                log("BINDER_POOL_ERROR", t);
            }
        }).start();

        Thread.sleep(100);
        if (Looper.getMainLooper() == null) {
            Looper.prepareMainLooper();
        }
        Handler handler = new Handler(Looper.getMainLooper());

        IBinder binder = ServiceManager.getService("tv_input");
        ITvInputManager service = ITvInputManager.Stub.asInterface(binder);
        Constructor<TvInputManager> ctor = TvInputManager.class.getDeclaredConstructor(ITvInputManager.class, int.class);
        ctor.setAccessible(true);
        TvInputManager manager = ctor.newInstance(service, 0);

        manager.createSession("com.tcl.tvinput/.TunerInputService/HW2", new TvInputManager.SessionCallback() {
            @Override
            public void onSessionCreated(TvInputManager.Session session) {
                try {
                    log("SESSION_CREATED", null);
                    activeSession = session;
                    if (session != null) {
                        imageReader = ImageReader.newInstance(1920, 1080, 1, 2);
                        session.setSurface(imageReader.getSurface());
                        session.setStreamVolume(0.0f);
                        if (pendingChannelId != null) {
                            session.tune(Uri.parse("content://android.media.tv/channel/" + pendingChannelId), new Bundle());
                            log("TUNED_ID=" + pendingChannelId, null);
                        }
                    }
                } catch (Throwable t) {
                    log("ON_SESSION_ERROR", t);
                }
            }

            @Override
            public void onVideoAvailable(TvInputManager.Session session) {
                log("VIDEO_LOCKED", null);
            }
        }, handler);

        new Thread(() -> {
            File cmdFile = new File("/data/local/tmp/tune_id");
            long lastMod = cmdFile.exists() ? cmdFile.lastModified() : 0;
            while (true) {
                try {
                    if (cmdFile.exists() && cmdFile.lastModified() != lastMod) {
                        lastMod = cmdFile.lastModified();
                        BufferedReader br = new BufferedReader(new FileReader(cmdFile));
                        String id = br.readLine();
                        br.close();
                        if (id != null && !id.trim().isEmpty()) {
                            pendingChannelId = id.trim();
                            if (activeSession != null) {
                                activeSession.tune(Uri.parse("content://android.media.tv/channel/" + pendingChannelId), new Bundle());
                                log("RETUNED_ID=" + pendingChannelId, null);
                            }
                        }
                    }
                    Thread.sleep(200);
                } catch (Throwable t) {
                    log("WATCHER_ERROR", t);
                }
            }
        }).start();

        Looper.loop();
    }
}
