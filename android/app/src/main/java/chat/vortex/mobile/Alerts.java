package chat.vortex.mobile;

import android.app.*;
import android.content.*;
import android.media.AudioAttributes;
import android.media.RingtoneManager;
import android.os.*;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import javax.net.ssl.HttpsURLConnection;
import org.json.*;

// Optional, user-visible listener. This key is only valid for the alert feed.
public final class Alerts extends Service {
    static final String OPEN="chat.vortex.mobile.NOTICE";
    private static final String STOP="chat.vortex.mobile.DISABLE";
    private static final int RUNNING=51, RING=52, TEST=53;
    private static final int FLAGS=PendingIntent.FLAG_IMMUTABLE|PendingIntent.FLAG_UPDATE_CURRENT;
    private NotificationManager manager;
    private volatile HttpsURLConnection connection;
    private volatile boolean finished;
    private Thread worker;
    private String ring="";
    static SharedPreferences prefs(Context c){return c.getSharedPreferences("alerts",MODE_PRIVATE);}
    static boolean allowed(Context c){return c.getSystemService(NotificationManager.class).areNotificationsEnabled();}
    static boolean enabled(Context c){return prefs(c).contains("key") && allowed(c);}
    static void start(Context c){
        try { c.startForegroundService(new Intent(c,Alerts.class)); }
        catch(IllegalStateException|SecurityException e){disable(c);}
    }
    static void disable(Context c){
        prefs(c).edit().clear().apply();
        c.stopService(new Intent(c,Alerts.class));
        c.getSystemService(NotificationManager.class).cancelAll();
    }
    @Override public IBinder onBind(Intent intent){return null;}
    @Override public void onCreate(){
        super.onCreate();
        manager=getSystemService(NotificationManager.class);
        manager.createNotificationChannel(new NotificationChannel("connection","Фоновая связь",NotificationManager.IMPORTANCE_LOW));
        manager.createNotificationChannel(new NotificationChannel("messages","Сообщения",NotificationManager.IMPORTANCE_HIGH));
        NotificationChannel calls=new NotificationChannel("calls","Звонки",NotificationManager.IMPORTANCE_HIGH);
        calls.enableVibration(true);
        calls.setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
            new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE).build());
        manager.createNotificationChannel(calls);
    }
    private Notification.Builder basic(String channel,String title,String body,int request,JSONObject event) {
        Intent open=new Intent(this,MainActivity.class).setAction(OPEN)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP|Intent.FLAG_ACTIVITY_SINGLE_TOP);
        if(event!=null){
            open.putExtra("uid",prefs(this).getString("uid",""));
            open.putExtra("chat",event.optString("chat"));
            open.putExtra("call",event.optString("call"));
        }
        return new Notification.Builder(this,channel).setSmallIcon(R.drawable.notify)
            .setContentTitle(title).setContentText(body).setVisibility(Notification.VISIBILITY_PRIVATE)
            .setContentIntent(PendingIntent.getActivity(this,request,open,FLAGS)).setAutoCancel(true);
    }
    @Override public int onStartCommand(Intent intent,int flags,int startId) {
        if(intent!=null && STOP.equals(intent.getAction())){
            disable(this);
            return START_NOT_STICKY;
        }
        if(!enabled(this)){stopSelf();return START_NOT_STICKY;}
        if(worker!=null)return START_STICKY;
        PendingIntent stop=PendingIntent.getService(this,0,new Intent(this,Alerts.class).setAction(STOP),FLAGS);
        startForeground(RUNNING,basic("connection","Vortex","Ожидание сообщений и звонков",RUNNING,null)
            .setOngoing(true).setShowWhen(false).setAutoCancel(false)
            .addAction(new Notification.Action.Builder((android.graphics.drawable.Icon)null,"Отключить",stop).build()).build());
        String key=prefs(this).getString("key","");
        worker=new Thread(()->listen(key),"Vortex notifications");
        worker.start();
        return START_STICKY;
    }
    private boolean current(String key){
        return !finished && key.equals(prefs(this).getString("key",null));
    }
    private void listen(String key){
        int retry=1500;
        while(current(key)){
            try{
                SharedPreferences p=prefs(this);
                long after=p.getLong("after",0),test=p.getLong("test",0);
                String query="?after="+after+"&ring="+URLEncoder.encode(ring,"UTF-8")+"&test="+test;
                HttpsURLConnection c=(HttpsURLConnection)new URL(MainActivity.ORIGIN+"/api/android/wait"+query).openConnection();
                connection=c;
                c.setInstanceFollowRedirects(false);
                c.setUseCaches(false);
                c.setConnectTimeout(9000);c.setReadTimeout(36000);
                c.setRequestProperty("Authorization","Bearer "+key);
                int status=c.getResponseCode();
                if(status==401 || status==403){
                    new Handler(Looper.getMainLooper()).post(()->{if(current(key))disable(this);});
                    return;
                }
                if(status!=200)throw new IOException();
                ByteArrayOutputStream data=new ByteArrayOutputStream();
                try(InputStream in=c.getInputStream()){
                    byte[] buf=new byte[2048];
                    for(int n;(n=in.read(buf))!=-1;){
                        if(data.size()+n>65536)throw new IOException();
                        data.write(buf,0,n);
                    }
                }
                JSONObject item=new JSONObject(new String(data.toByteArray(),StandardCharsets.UTF_8));
                if(!current(key))return;
                if(!allowed(this)){stopSelf();return;}
                apply(item,p);
                retry=1500;
            }catch(Exception e){
                try {Thread.sleep(retry);}catch(InterruptedException ex){return;}
                retry=Math.min(retry*2,30000);
            }finally{
                HttpsURLConnection c=connection;connection=null;
                if(c!=null)c.disconnect();
            }
        }
    }
    private void apply(JSONObject data,SharedPreferences p) throws JSONException {
        JSONObject call=data.optJSONObject("incoming");
        String next=call==null?"":call.getString("call");
        if(!next.equals(ring)){
            manager.cancel(RING);
            if(call!=null && call.optLong("left")>0){
                manager.notify(RING,basic("calls",call.optBoolean("video")?"Входящий видеозвонок":"Входящий звонок",
                    "Нажми, чтобы открыть Vortex и ответить",RING,call).setCategory(Notification.CATEGORY_CALL)
                    .setTimeoutAfter(Math.min(45000,call.getLong("left"))).build());
            }
            ring=next;
        }
        JSONArray messages=data.getJSONArray("messages");
        for(int i=0;i<messages.length();i++){
            JSONObject m=messages.getJSONObject(i);
            String chat=m.getString("chat");
            int code=100+(chat.hashCode()&0x3fffffff);
            manager.notify(chat,code,basic("messages","Vortex","Новое сообщение",code,m)
                .setCategory(Notification.CATEGORY_MESSAGE).build());
        }
        if(data.getLong("test")>p.getLong("test",0))
            manager.notify(TEST,basic("messages","Vortex","Проверочное уведомление",TEST,null).build());
        p.edit().putLong("after",data.getLong("after")).putLong("test",data.getLong("test")).apply();
    }
    @Override public void onDestroy(){
        finished=true;
        if(worker!=null)worker.interrupt();
        HttpsURLConnection c=connection;
        if(c!=null)new Thread(c::disconnect).start();
        manager.cancel(RING);
        super.onDestroy();
    }
}
