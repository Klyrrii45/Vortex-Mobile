package chat.vortex.mobile;

import android.Manifest;
import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.PictureInPictureParams;
import android.content.Intent;
import android.content.ComponentName;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.util.Base64;
import android.util.Rational;
import android.view.Gravity;
import android.view.View;
import android.view.WindowInsets;
import android.webkit.*;
import android.widget.*;
import java.io.OutputStream;
import java.util.Arrays;
import org.json.JSONObject;

public final class MainActivity extends Activity {
    static final String ORIGIN = "https://95.170.96.49";
    private static final int CHOOSE = 1, AUDIO = 2, SAVE = 3;
    private WebView chat;
    private LinearLayout offline;
    private ProgressBar progress;
    private ValueCallback<Uri[]> chooser;
    private PermissionRequest capture;
    private boolean asking;
    private byte[] download;
    private WebMessagePort iconPort;
    private WebMessagePort callPort;
    private boolean videoConnected;
    private boolean miniWindow;
    private WebMessagePort alerts;
    private String pendingAlert;

    private static boolean trusted(Uri uri) {
        return uri != null && "https".equals(uri.getScheme())
                && "95.170.96.49".equals(uri.getHost()) && uri.getUserInfo() == null
                && (uri.getPort() == -1 || uri.getPort() == 443);
    }

    @Override @SuppressLint("SetJavaScriptEnabled")
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        if (state==null) readAlert(getIntent());
        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.BLACK);
        if (Build.VERSION.SDK_INT >= 30) {
            getWindow().setDecorFitsSystemWindows(false);
            root.setOnApplyWindowInsetsListener((v, w) -> {
                var i = w.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
                v.setPadding(i.left, i.top, i.right, i.bottom);
                return WindowInsets.CONSUMED;
            });
        }
        chat = new WebView(this);
        chat.setBackgroundColor(Color.BLACK);
        root.addView(chat);
        progress = new ProgressBar(this);
        root.addView(progress, new FrameLayout.LayoutParams(-2,-2,Gravity.CENTER));
        offline = new LinearLayout(this);
        offline.setOrientation(LinearLayout.VERTICAL);
        offline.setGravity(Gravity.CENTER);
        offline.setBackgroundColor(Color.BLACK);
        TextView title = new TextView(this);
        title.setText("Vortex\nНе удалось подключиться");
        title.setTextColor(Color.WHITE);
        title.setTextSize(20);
        title.setGravity(Gravity.CENTER);
        title.setPadding(20,20,20,40);
        offline.addView(title);
        Button retry = new Button(this);
        retry.setText("Повторить");
        retry.setBackgroundTintList(android.content.res.ColorStateList.valueOf(Color.WHITE));
        retry.setTextColor(Color.BLACK);
        retry.setOnClickListener(v -> load());
        offline.addView(retry);
        root.addView(offline);
        setContentView(root);
        WebSettings settings = chat.getSettings();
        try {
            String version=getPackageManager().getPackageInfo(getPackageName(),0).versionName;
            settings.setUserAgentString(settings.getUserAgentString()+" VortexAndroid/"+version);
        } catch (PackageManager.NameNotFoundException ignored) {}
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setMediaPlaybackRequiresUserGesture(false);
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);
        settings.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        settings.setSupportMultipleWindows(false);
        CookieManager.getInstance().setAcceptThirdPartyCookies(chat, false);
        chat.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView w, WebResourceRequest r) {
                if (!r.isForMainFrame()) return true;
                Uri target = r.getUrl();
                if (trusted(target)) return false;
                if (r.hasGesture() && "https".equals(target.getScheme())) {
                    try { startActivity(new Intent(Intent.ACTION_VIEW,target).addCategory(Intent.CATEGORY_BROWSABLE)); }
                    catch (android.content.ActivityNotFoundException e) { notice("Не найден браузер"); }
                }
                return true;
            }
            @Override public void onPageStarted(WebView w,String url,android.graphics.Bitmap icon) {
                disconnectPort();
            }
            @Override public void onPageFinished(WebView w,String url) {
                progress.setVisibility(View.GONE);
                if (onServer() && trusted(Uri.parse(url)) && callPort==null) connectPort();
                if (onServer() && trusted(Uri.parse(url)) && alerts==null) connectAlerts();
                if (onServer() && trusted(Uri.parse(url)) && iconPort==null) connectIcons();
            }
            @Override public void onReceivedError(WebView w,WebResourceRequest r,WebResourceError e) {
                if (r.isForMainFrame()) showError();
            }
            @Override public void onReceivedHttpError(WebView w,WebResourceRequest r,WebResourceResponse e) {
                if (r.isForMainFrame()) showError();
            }
        });
        chat.setWebChromeClient(new WebChromeClient() {
            @Override public boolean onShowFileChooser(WebView w,ValueCallback<Uri[]> cb,FileChooserParams params) {
                if (chooser != null || !onServer()) return false;
                chooser = cb;
                Intent pick = new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE);
                String[] types = params.getAcceptTypes();
                pick.setType(types.length == 1 && types[0].startsWith("image/") ? "image/*" : "*/*");
                try { startActivityForResult(pick,CHOOSE); }
                catch (android.content.ActivityNotFoundException e) { chooser = null; cb.onReceiveValue(null); }
                return true;
            }
            @Override public void onPermissionRequest(PermissionRequest r) {
                if (!trusted(r.getOrigin()) || !onServer() || capture != null || asking) {
                    r.deny(); return;
                }
                var needed = new java.util.ArrayList<String>();
                for (String resource : r.getResources()) {
                    String permission;
                    if (resource.equals(PermissionRequest.RESOURCE_AUDIO_CAPTURE)) permission=Manifest.permission.RECORD_AUDIO;
                    else if (resource.equals(PermissionRequest.RESOURCE_VIDEO_CAPTURE)) permission=Manifest.permission.CAMERA;
                    else { r.deny(); return; }
                    if (checkSelfPermission(permission)!=PackageManager.PERMISSION_GRANTED) needed.add(permission);
                }
                capture=r;
                if (needed.isEmpty()) answerCapture(true);
                else {
                    asking=true;
                    requestPermissions(needed.toArray(new String[0]), AUDIO);
                }
            }
            @Override public void onPermissionRequestCanceled(PermissionRequest r) {
                if (capture == r) capture = null;
            }
        });
        chat.setDownloadListener((url,ua,disposition,mime,size) -> saveBlob(url,disposition,mime));
        if (Build.VERSION.SDK_INT >= 33)
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(0,this::back);
        load();
    }

    private boolean onServer() { return chat.getUrl()!=null && trusted(Uri.parse(chat.getUrl())); }
    // Only the top-level Vortex page receives this single-purpose message port.
    private void connectPort() {
        if (!getPackageManager().hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)) return;
        WebMessagePort[] pair=chat.createWebMessageChannel();
        callPort=pair[0];
        callPort.setWebMessageCallback(new WebMessagePort.WebMessageCallback(){
            @Override public void onMessage(WebMessagePort port,WebMessage message) {
                if (port!=callPort || isFinishing() || !onServer()) return;
                String event=message.getData();
                if ("ready".equals(event)) setVideoConnected(true);
                else if ("idle".equals(event)) setVideoConnected(false);
                else if ("enter".equals(event)) enterCallWindow();
            }
        });
        chat.postWebMessage(new WebMessage("vortex-pip",new WebMessagePort[]{pair[1]}),Uri.parse(ORIGIN));
    }
    private void disconnectPort(){
        if (iconPort!=null) {iconPort.close();iconPort=null;}
        if (alerts!=null) {alerts.close();alerts=null;}
        if (callPort!=null) {callPort.close();callPort=null;}
        if (videoConnected) setVideoConnected(false);
    }
    private void readAlert(Intent intent) {
        if (!Alerts.OPEN.equals(intent.getAction())) return;
        try {
            JSONObject item=new JSONObject().put("action","open");
            for (String k:new String[]{"uid","chat","call"}) {
                String v=intent.getStringExtra(k);
                if (v!=null && v.matches("[a-f0-9-]{36}")) item.put(k,v);
            }
            if (item.has("uid") && item.has("chat")) pendingAlert=item.toString();
        } catch(org.json.JSONException ignored){}
    }
    @Override protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        readAlert(intent);
        alertStatus();
    }
    private void alertStatus(){
        if (alerts==null || !onServer())return;
        var prefs=Alerts.prefs(this);
        try {
            alerts.postMessage(new WebMessage(new JSONObject().put("action","status")
                .put("enabled",Alerts.enabled(this)).put("uid",prefs.getString("uid","")).toString()));
            if(pendingAlert!=null){alerts.postMessage(new WebMessage(pendingAlert));pendingAlert=null;}
        }catch(IllegalStateException|org.json.JSONException ignored){}
    }
    private static final String[] ICONS={"classic","night","lake","mint","aurora","gold","prism"};
    private ComponentName launcher(String name){
        return new ComponentName(this,getPackageName()+".VX"+name);
    }
    private void connectIcons(){
        WebMessagePort[] pair=chat.createWebMessageChannel();
        iconPort=pair[0];
        iconPort.setWebMessageCallback(new WebMessagePort.WebMessageCallback(){
            @Override public void onMessage(WebMessagePort port,WebMessage message){
                if(port!=iconPort || isFinishing() || !onServer())return;
                String name=message.getData();
                if(!Arrays.asList(ICONS).contains(name))return;
                PackageManager pm=getPackageManager();
                try{
                    // Always enable the chosen launcher before hiding the previous one.
                    pm.setComponentEnabledSetting(launcher(name),PackageManager.COMPONENT_ENABLED_STATE_ENABLED,PackageManager.DONT_KILL_APP);
                    for(String key:ICONS)if(!key.equals(name)){
                        pm.setComponentEnabledSetting(launcher(key),PackageManager.COMPONENT_ENABLED_STATE_DISABLED,PackageManager.DONT_KILL_APP);
                    }
                    port.postMessage(new WebMessage(name));
                }catch(RuntimeException e){
                    if(port==iconPort)port.postMessage(new WebMessage("error"));
                }
            }
        });
        chat.postWebMessage(new WebMessage("vortex-icons",new WebMessagePort[]{pair[1]}),Uri.parse(ORIGIN));
    }
    private void connectAlerts(){
        WebMessagePort[] pair=chat.createWebMessageChannel();
        alerts=pair[0];
        alerts.setWebMessageCallback(new WebMessagePort.WebMessageCallback(){
            @Override public void onMessage(WebMessagePort port,WebMessage msg){
                if(port!=alerts || !onServer() || isFinishing())return;
                try {
                    JSONObject data=new JSONObject(msg.getData());
                    switch(data.getString("action")){
                        case "request":
                            if(Build.VERSION.SDK_INT>=33 && !Alerts.allowed(MainActivity.this)){
                                requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, 4);
                                return;
                            }
                            permissionAnswer();
                            return;
                        case "enable":
                            String key=data.getString("key"),uid=data.getString("uid");
                            if(!key.matches("[A-Za-z0-9_-]{43}") || !uid.matches("[a-f0-9-]{36}") ||
                               !Alerts.allowed(MainActivity.this))return;
                            Alerts.disable(MainActivity.this);
                            Alerts.prefs(MainActivity.this).edit().putString("key",key).putString("uid",uid)
                                .putLong("after",data.getLong("after")).apply();
                            Alerts.start(MainActivity.this);
                            break;
                        case "disable":Alerts.disable(MainActivity.this);break;
                    }
                    alertStatus();
                } catch (org.json.JSONException | RuntimeException e) {alertStatus();}
            }
        });
        chat.postWebMessage(new WebMessage("vortex-alerts",new WebMessagePort[]{pair[1]}),Uri.parse(ORIGIN));
    }
    private void permissionAnswer(){
        if(alerts!=null && onServer()) alerts.postMessage(new WebMessage(Alerts.allowed(this)?
            "{\"action\":\"granted\"}":"{\"action\":\"blocked\"}"));
    }
    private void tellPage(String event) {
        if (callPort==null || !onServer()) return;
        try { callPort.postMessage(new WebMessage(event)); }
        catch (IllegalStateException ignored) {}
    }
    private PictureInPictureParams params() {
        PictureInPictureParams.Builder builder=new PictureInPictureParams.Builder()
                .setAspectRatio(new Rational(3,4));
        if (Build.VERSION.SDK_INT>=31) builder.setAutoEnterEnabled(videoConnected);
        return builder.build();
    }
    private void setVideoConnected(boolean ready) {
        videoConnected=ready;
        if (isFinishing() || isDestroyed()) return;
        try { setPictureInPictureParams(params()); }
        catch (IllegalStateException | IllegalArgumentException ignored) {}
        if (!ready && (miniWindow || isInPictureInPictureMode())) {
            chat.setVisibility(View.INVISIBLE);
            finish();
        }
    }
    private void enterCallWindow() {
        if (!videoConnected || !onServer() || isFinishing() || isInPictureInPictureMode()) return;
        try {
            if (enterPictureInPictureMode(params())) return;
        } catch (IllegalStateException | IllegalArgumentException ignored) {}
        tellPage("unavailable");
    }
    @Override protected void onUserLeaveHint() {
        super.onUserLeaveHint();
        if (Build.VERSION.SDK_INT<31 && videoConnected) enterCallWindow();
    }
    @Override public void onPictureInPictureModeChanged(boolean active, Configuration config) {
        super.onPictureInPictureModeChanged(active,config);
        miniWindow=active;
        if (active && !videoConnected) { chat.setVisibility(View.INVISIBLE);finish();return; }
        tellPage(active ? "system-on" : "system-off");
    }
    private void answerCapture(boolean ok) {
        PermissionRequest r=capture;
        capture=null;
        if (r==null) return;
        if (ok && onServer() && trusted(r.getOrigin())) r.grant(r.getResources());
        else r.deny();
    }
    @Override public void onRequestPermissionsResult(int code,String[] names,int[] results) {
        super.onRequestPermissionsResult(code,names,results);
        if (code==4)permissionAnswer();
        if (code==AUDIO) {
            asking=false;
            answerCapture(results.length>0 && Arrays.stream(results).allMatch(p -> p==PackageManager.PERMISSION_GRANTED));
        }
    }
    private void saveBlob(String url,String disposition,String mime) {
        if (!onServer() || download!=null || !url.startsWith("blob:"+ORIGIN+"/")) return;
        WebMessagePort[] ports=chat.createWebMessageChannel();
        ports[0].setWebMessageCallback(new WebMessagePort.WebMessageCallback() {
            @Override public void onMessage(WebMessagePort port,WebMessage message) {
                port.close();
                String s=message.getData();
                if(!onServer() || s==null || s.isEmpty() || s.length()>7100000 || download!=null) {
                    notice("Не удалось сохранить файл"); return;
                }
                try {
                    download=Base64.decode(s,Base64.DEFAULT);
                    String name=URLUtil.guessFileName(url,disposition,mime);
                    Intent save=new Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                            .setType("application/octet-stream").putExtra(Intent.EXTRA_TITLE,name);
                    startActivityForResult(save,SAVE);
                } catch(RuntimeException e) { download=null; notice("Не удалось сохранить файл"); }
            }
        });
        chat.evaluateJavascript("window.addEventListener('message',async e=>{const p=e.ports[0];if(!p)return;"
            +"try{const blob=await (await fetch("+JSONObject.quote(url)+")).blob();"
            +"if(blob.size>5242880)throw Error();const reader=new FileReader();"
            +"reader.onload=()=>p.postMessage(reader.result.split(',')[1]);reader.onerror=()=>p.postMessage('');"
            +"reader.readAsDataURL(blob)}catch{p.postMessage('')}},{once:true})",
            v -> chat.postWebMessage(new WebMessage("save",new WebMessagePort[]{ports[1]}),Uri.parse(ORIGIN)));
    }
    @Override protected void onActivityResult(int code,int result,Intent intent) {
        super.onActivityResult(code,result,intent);
        Uri uri=result==RESULT_OK && intent!=null ? intent.getData() : null;
        if (uri!=null && !"content".equals(uri.getScheme())) uri=null;
        if (code==CHOOSE && chooser!=null) {
            var callback=chooser;
            chooser=null;
            callback.onReceiveValue(uri!=null && onServer()? new Uri[]{uri} : null);
        } else if (code==SAVE && download!=null) {
            byte[] data=download;
            download=null;
            if(uri==null) return;
            final Uri dest=uri;
            new Thread(()->{
                try(OutputStream stream=getContentResolver().openOutputStream(dest,"w")){
                    if(stream==null)throw new java.io.IOException();
                    stream.write(data);
                }catch(Exception e){runOnUiThread(()->notice("Ошибка сохранения"));}
            }).start();
        }
    }
    private void notice(String text){Toast.makeText(this,text,Toast.LENGTH_SHORT).show();}
    private void showError(){disconnectPort();progress.setVisibility(View.GONE);offline.setVisibility(View.VISIBLE);}
    private void load(){
        offline.setVisibility(View.GONE);
        progress.setVisibility(View.VISIBLE);
        chat.loadUrl(ORIGIN+"/");
    }
    @Override public void onBackPressed(){back();}
    private void back(){
        chat.evaluateJavascript("(()=>{const m=document.querySelector('#vxCall[open]:not(.vc-mini) [data-ctl=mini]:not([hidden])');"
            +"if(m){m.click();return true;}const d=document.querySelector('dialog[open]:not(.vc-mini)');if(d){d.close();return true;}"
            +"const b=document.querySelector('#app.open [data-do=back]');"
            +"if(b&&b.getClientRects().length){b.click();return true;}return false})()",value->{
                if(!"true".equals(value)) { if(chat.canGoBack())chat.goBack();else moveTaskToBack(true); }
            });
    }
    // PiP pauses the Activity while WebRTC still needs a visible, running WebView.
    @Override protected void onStart(){
        super.onStart();chat.onResume();
        if(Alerts.enabled(this))Alerts.start(this);
        alertStatus();
    }
    @Override protected void onStop(){
        if (miniWindow && videoConnected && !isChangingConfigurations()) {
            tellPage("dismiss");
            finish();
        }
        chat.onPause();
        super.onStop();
    }
    @Override protected void onDestroy(){
        disconnectPort();
        if(chooser!=null)chooser.onReceiveValue(null);
        answerCapture(false);
        ((FrameLayout)chat.getParent()).removeView(chat);
        chat.destroy();
        super.onDestroy();
    }
}
