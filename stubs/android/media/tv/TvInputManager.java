package android.media.tv;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.view.Surface;
public final class TvInputManager {
    public TvInputManager(ITvInputManager service, int userId) {}
    public static final class Session {
        public void setSurface(Surface surface) {}
        public void setStreamVolume(float volume) {}
        public void tune(Uri channelUri, Bundle params) {}
    }
    public static abstract class SessionCallback {
        public void onSessionCreated(Session session) {}
        public void onVideoAvailable(Session session) {}
    }
    public void createSession(String inputId, SessionCallback callback, Handler handler) {}
}
