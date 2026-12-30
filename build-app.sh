#!/usr/bin/env bash
# Net Pro APK build. Upload this file to the repository root; apk.yml runs it.
set -e

# 1. signing key: created once, kept in the repository only encrypted
if [ "${#PASS}" -lt 16 ]; then echo "::error::ضيف السر APK_KEY_PASS من 16 حرف او اكثر: Settings ثم Secrets and variables ثم Actions"; exit 1; fi
if [ -f repo/signing.enc ]; then
  openssl enc -d -aes-256-cbc -pbkdf2 -iter 600000 -in repo/signing.enc -out release.jks -pass env:PASS || { echo "::error::الباسورد APK_KEY_PASS مو نفس الاول"; exit 1; }
else
  keytool -genkeypair -keystore release.jks -storetype PKCS12 -storepass:env PASS -keypass:env PASS -alias netpro -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Net Pro"
  openssl enc -aes-256-cbc -pbkdf2 -iter 600000 -salt -in release.jks -out repo/signing.enc -pass env:PASS
  git -C repo config user.name github-actions
  git -C repo config user.email github-actions@users.noreply.github.com
  git -C repo add signing.enc
  git -C repo commit -m "Add encrypted APK signing key"
  git -C repo push
fi

# 2. build
sudo apt-get update && sudo apt-get install -y imagemagick
npm init -y
npm install @capacitor/core@7 @capacitor/cli@7 @capacitor/android@7 @capacitor/filesystem@7 @capacitor/share@7 @capacitor/app@7 @capacitor/local-notifications@7
mkdir www && echo "<p>Net Pro</p>" > www/index.html
cat > capacitor.config.json <<'CFG'
{"appId":"com.netpro.manager","appName":"نت برو","webDir":"www",
 "server":{"url":"https://netpro-iq.pages.dev/","cleartext":true},
 "plugins":{"CapacitorHttp":{"enabled":false},"CapacitorCookies":{"enabled":true},"LocalNotifications":{"smallIcon":"ic_stat_netpro","iconColor":"#0E9F8A"}}}
CFG
npx cap add android
sed -i 's/<application/<application android:usesCleartextTraffic="true"/' android/app/src/main/AndroidManifest.xml
# the saved panel passwords stay on this phone only: no copy in the phone's cloud backup
sed -i 's/android:allowBackup="true"/android:allowBackup="false"/' android/app/src/main/AndroidManifest.xml
grep -q 'android:allowBackup="false"' android/app/src/main/AndroidManifest.xml
cp repo/icon-512.png icon.png
R=android/app/src/main/res
rm -rf $R/mipmap-anydpi-v26
# white status-bar icon for the expiry notifications
mkdir -p $R/drawable
cat > $R/drawable/ic_stat_netpro.xml <<'XML'
<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="24dp" android:height="24dp" android:viewportWidth="24" android:viewportHeight="24">
  <path android:fillColor="#FFFFFFFF" android:pathData="M11,10.5L6,22L8.2,22L12,13.6L15.8,22L18,22L13,10.5Z M12,7m-2,0a2,2 0,1 0,4 0a2,2 0,1 0,-4 0 M7.1,2.6C4.4,5.2 4.4,9.8 7.1,12.4L8.5,11C6.600000000000001,9.1 6.600000000000001,5.9 8.5,4Z M16.9,2.6C19.6,5.2 19.6,9.8 16.9,12.4L15.5,11C17.4,9.1 17.4,5.9 15.5,4Z"/>
</vector>
XML
for p in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  for n in ic_launcher ic_launcher_round; do convert icon.png -resize ${p#*:}x${p#*:} $R/mipmap-${p%:*}/$n.png; done
done
cat > android/app/src/main/java/com/netpro/manager/MainActivity.java <<'JAVA'
package com.netpro.manager;
import android.os.Bundle;
import com.getcapacitor.BridgeActivity;
import java.net.Socket;
import java.security.KeyStore;
import java.security.cert.CertificateException;
import java.security.cert.X509Certificate;
import javax.net.ssl.*;
public class MainActivity extends BridgeActivity {
  static boolean lan(String h){return h!=null&&h.matches("(10\\.\\d+|192\\.168|172\\.(1[6-9]|2\\d|3[01])|100\\.(6[4-9]|[7-9]\\d|1[01]\\d|12[0-7]))\\.\\d+\\.\\d+");}
  @Override public void onCreate(Bundle b){registerPlugin(RouterOSPlugin.class);super.onCreate(b);try{
    TrustManagerFactory f=TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm());f.init((KeyStore)null);
    final X509ExtendedTrustManager d=(X509ExtendedTrustManager)f.getTrustManagers()[0];
    SSLContext c=SSLContext.getInstance("TLS");
    c.init(null,new TrustManager[]{new X509ExtendedTrustManager(){
      public void checkServerTrusted(X509Certificate[] x,String a,Socket s)throws CertificateException{
        if(s instanceof SSLSocket&&((SSLSocket)s).getHandshakeSession()!=null&&lan(((SSLSocket)s).getHandshakeSession().getPeerHost()))return;d.checkServerTrusted(x,a,s);}
      public void checkServerTrusted(X509Certificate[] x,String a,SSLEngine e)throws CertificateException{d.checkServerTrusted(x,a,e);}
      public void checkServerTrusted(X509Certificate[] x,String a)throws CertificateException{d.checkServerTrusted(x,a);}
      public void checkClientTrusted(X509Certificate[] x,String a,Socket s)throws CertificateException{d.checkClientTrusted(x,a,s);}
      public void checkClientTrusted(X509Certificate[] x,String a,SSLEngine e)throws CertificateException{d.checkClientTrusted(x,a,e);}
      public void checkClientTrusted(X509Certificate[] x,String a)throws CertificateException{d.checkClientTrusted(x,a);}
      public X509Certificate[] getAcceptedIssuers(){return d.getAcceptedIssuers();}
    }},null);
    HttpsURLConnection.setDefaultSSLSocketFactory(c.getSocketFactory());
    final HostnameVerifier v=HttpsURLConnection.getDefaultHostnameVerifier();
    HttpsURLConnection.setDefaultHostnameVerifier((h,s)->lan(h)||v.verify(h,s));
  }catch(Exception e){}}
}
JAVA
cat > android/app/src/main/java/com/netpro/manager/RosApi.java <<'JAVA'
package com.netpro.manager;
import java.io.*;
import java.net.*;
import java.security.MessageDigest;
import java.util.*;
// MikroTik RouterOS API (port 8728), works on RouterOS 6 and 7
class RosApi {
  static class Trap extends IOException{Trap(String m){super(m);}}
  static class Auth extends IOException{Auth(String m){super(m);}}
  static class Unreachable extends IOException{Unreachable(String m){super(m);}}
  private final Socket s=new Socket();
  private InputStream in;
  private OutputStream out;
  RosApi(String host,int port,String user,String pass)throws IOException{
    try{
      s.connect(new InetSocketAddress(host,port),5000);
      s.setSoTimeout(8000);
      in=new BufferedInputStream(s.getInputStream());
      out=s.getOutputStream();
    }catch(IOException e){close();throw new Unreachable(String.valueOf(e.getMessage()));}
    try{
      Map<String,String> done=new HashMap<>();
      talk(done,"/login","=name="+user,"=password="+pass);
      String ret=done.get("ret");
      if(ret!=null){
        MessageDigest md=MessageDigest.getInstance("MD5");
        md.update((byte)0);
        md.update(pass.getBytes("UTF-8"));
        for(int i=0;i+1<ret.length();i+=2)md.update((byte)Integer.parseInt(ret.substring(i,i+2),16));
        StringBuilder h=new StringBuilder("=response=00");
        for(byte b:md.digest())h.append(String.format(Locale.US,"%02x",b&255));
        talk(new HashMap<String,String>(),"/login","=name="+user,h.toString());
      }
    }catch(Trap e){close();throw new Auth(e.getMessage());}
    catch(IOException e){close();throw e;}
    catch(Exception e){close();throw new IOException(String.valueOf(e.getMessage()));}
  }
  void close(){try{s.close();}catch(IOException e){}}
  List<Map<String,String>> talk(Map<String,String> done,String... words)throws IOException{
    for(String w:words)write(w.getBytes("UTF-8"));
    out.write(0);
    out.flush();
    List<Map<String,String>> rows=new ArrayList<>();
    String trap=null;
    while(true){
      String type=read();
      if(type.isEmpty())continue;
      Map<String,String> a=new LinkedHashMap<>();
      for(String w=read();!w.isEmpty();w=read()){
        int i=w.indexOf('=',1);
        if(w.startsWith("=")&&i>0)a.put(w.substring(1,i),w.substring(i+1));
        else if(type.equals("!fatal"))a.put("message",w);
      }
      if(type.equals("!re"))rows.add(a);
      else if(type.equals("!trap"))trap=a.containsKey("message")?a.get("message"):"trap";
      else if(type.equals("!fatal"))throw new IOException(String.valueOf(a.get("message")));
      else if(type.equals("!done")){
        done.putAll(a);
        if(trap!=null)throw new Trap(trap);
        return rows;
      }
    }
  }
  private void write(byte[] w)throws IOException{
    int n=w.length;
    if(n<0x80)out.write(n);
    else if(n<0x4000){out.write((n>>8)|0x80);out.write(n);}
    else if(n<0x200000){out.write((n>>16)|0xC0);out.write(n>>8);out.write(n);}
    else{out.write((n>>24)|0xE0);out.write(n>>16);out.write(n>>8);out.write(n);}
    out.write(w);
  }
  private int next()throws IOException{
    int b=in.read();
    if(b<0)throw new EOFException("connection closed");
    return b;
  }
  private String read()throws IOException{
    int n=next(),more=0;
    if((n&0x80)==0)more=0;
    else if((n&0xC0)==0x80){n&=0x3F;more=1;}
    else if((n&0xE0)==0xC0){n&=0x1F;more=2;}
    else if((n&0xF0)==0xE0){n&=0x0F;more=3;}
    else{n=0;more=4;}
    while(more-->0)n=(n<<8)|next();
    if(n<0||n>1000000)throw new IOException("bad length");
    byte[] w=new byte[n];
    for(int i=0;i<n;){
      int r=in.read(w,i,n-i);
      if(r<0)throw new EOFException("connection closed");
      i+=r;
    }
    return new String(w,"UTF-8");
  }
}
JAVA
cat > android/app/src/main/java/com/netpro/manager/RouterOSPlugin.java <<'JAVA'
package com.netpro.manager;
import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import java.io.IOException;
import java.util.*;
import java.util.concurrent.*;
// reads a MikroTik on the local network only; the single write allowed is reboot
@CapacitorPlugin(name="RouterOS")
public class RouterOSPlugin extends Plugin {
  private static final class Slot{RosApi api;}
  private final Map<String,Slot> slots=new HashMap<>();
  private final ExecutorService pool=Executors.newCachedThreadPool();
  private synchronized Slot slot(String key){
    Slot s=slots.get(key);
    if(s==null){s=new Slot();slots.put(key,s);}
    return s;
  }
  @PluginMethod
  public void command(final PluginCall call){
    final String host=call.getString("host",""),user=call.getString("user","admin"),pass=call.getString("password",""),path=call.getString("path","");
    final JSObject params=call.getObject("params",new JSObject());
    final boolean reboot=path.equals("/system/reboot");
    if(!MainActivity.lan(host)){call.reject("not a local address","BLOCKED");return;}
    if(!(reboot||path.endsWith("/print")||path.endsWith("/monitor")||path.equals("/interface/monitor-traffic"))){call.reject("command not allowed","BLOCKED");return;}
    pool.execute(new Runnable(){public void run(){
      List<String> words=new ArrayList<>();
      words.add(path);
      for(Iterator<String> k=params.keys();k.hasNext();){String n=k.next();words.add("="+n+"="+params.optString(n));}
      Slot s=slot(host+"|"+user+"|"+pass);
      synchronized(s){
        for(int attempt=0;;attempt++){
          boolean reused=s.api!=null&&!reboot;
          try{
            if(!reused){if(s.api!=null)s.api.close();s.api=new RosApi(host,8728,user,pass);}
            JSArray rows=new JSArray();
            for(Map<String,String> m:s.api.talk(new HashMap<String,String>(),words.toArray(new String[0]))){
              JSObject o=new JSObject();
              for(Map.Entry<String,String> e:m.entrySet())o.put(e.getKey(),e.getValue());
              rows.put(o);
            }
            JSObject res=new JSObject();
            res.put("rows",rows);
            call.resolve(res);
            return;
          }catch(RosApi.Trap e){call.reject(e.getMessage(),"TRAP");return;}
          catch(IOException e){
            if(s.api!=null)s.api.close();
            s.api=null;
            if(reused&&attempt==0)continue;
            call.reject(String.valueOf(e.getMessage()),e instanceof RosApi.Auth?"AUTH":e instanceof RosApi.Unreachable?"CONNECT":"IO");
            return;
          }
        }
      }
    }});
  }
}
JAVA
sed -i "s/versionCode 1$/versionCode ${BUILD:-1}/" android/app/build.gradle
printf '\nandroid { lint { checkReleaseBuilds false } }\n' >> android/app/build.gradle
cd android && ./gradlew assembleRelease

# 3. sign
cd "$GITHUB_WORKSPACE"
BT=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
"$BT"/zipalign -f -p 4 android/app/build/outputs/apk/release/app-release-unsigned.apk aligned.apk
"$BT"/apksigner sign --ks release.jks --ks-pass env:PASS --ks-key-alias netpro --out netpro.apk aligned.apk
"$BT"/apksigner verify netpro.apk
