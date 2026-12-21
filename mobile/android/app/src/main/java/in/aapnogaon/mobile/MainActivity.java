package in.aapnogaon.mobile;

import android.app.Activity;
import android.content.Intent;
import android.graphics.*;
import android.net.Uri;
import android.speech.RecognizerIntent;
import android.os.Bundle;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.util.List;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends FlutterActivity {
    private MethodChannel.Result pending;
    private MethodChannel channel;
    private PreviewUpdate update;
    private String launchRoute;
    private byte[] png;
    private void exportImage(String method, byte[] bytes) throws Exception {
        if(method.equals("saveImage")){
            png=bytes;
            startActivityForResult(new Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                .setType("image/png").putExtra(Intent.EXTRA_TITLE,"sample-slip.png"),504);
            return;
        }
        if(method.equals("printImage")){
            Bitmap image=BitmapFactory.decodeByteArray(bytes,0,bytes.length);
            android.print.PrintManager manager=(android.print.PrintManager)getSystemService(PRINT_SERVICE);
            manager.print("Sample slip",new android.print.PrintDocumentAdapter(){
                @Override public void onLayout(android.print.PrintAttributes old,android.print.PrintAttributes next,android.os.CancellationSignal cancel,LayoutResultCallback cb,Bundle extras){
                    if(cancel.isCanceled()){cb.onLayoutCancelled();return;}
                    cb.onLayoutFinished(new android.print.PrintDocumentInfo.Builder("sample-slip.pdf").setPageCount(1).build(),true);
                }
                @Override public void onWrite(android.print.PageRange[] pages,android.os.ParcelFileDescriptor fd,android.os.CancellationSignal cancel,WriteResultCallback cb){
                    if(cancel.isCanceled()){cb.onWriteCancelled();return;}
                    android.graphics.pdf.PdfDocument pdf=new android.graphics.pdf.PdfDocument();
                    try(java.io.OutputStream out=new android.os.ParcelFileDescriptor.AutoCloseOutputStream(fd)){
                        android.graphics.pdf.PdfDocument.Page page=pdf.startPage(new android.graphics.pdf.PdfDocument.PageInfo.Builder(595,842,1).create());
                        float scale=Math.min(535f/image.getWidth(),782f/image.getHeight());
                        page.getCanvas().drawBitmap(image,null,new RectF(30,30,30+scale*image.getWidth(),30+scale*image.getHeight()),null);
                        pdf.finishPage(page);
                        pdf.writeTo(out);
                        cb.onWriteFinished(new android.print.PageRange[]{android.print.PageRange.ALL_PAGES});
                    }catch(Exception e){cb.onWriteFailed("Print unavailable");}finally{pdf.close();}
                }
            },null);
        }else{
            java.io.File dir=new java.io.File(getCacheDir(),"capture");
            dir.mkdirs();
            java.io.File file=new java.io.File(dir,"sample-slip.png");
            try(java.io.FileOutputStream out=new java.io.FileOutputStream(file)){out.write(bytes);}
            Uri uri=androidx.core.content.FileProvider.getUriForFile(this,getPackageName()+".camera",file);
            startActivity(Intent.createChooser(new Intent(Intent.ACTION_SEND).setType("image/png")
                .putExtra(Intent.EXTRA_STREAM,uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),null));
        }
        pending.success(null);pending=null;
    }
    private java.io.File captured;


    private String intentRoute(Intent intent) {
        String route = intent.getStringExtra("route");
        if (route != null && (route.equals("blood") || route.matches("AG-[0-9]{1,18}"))) return route;
        String shortcut=intent.getStringExtra("shortcut");
        if("report".equals(shortcut)||"register".equals(shortcut)||"contact".equals(shortcut))return shortcut;
        return null;
    }
    @Override public void onRequestPermissionsResult(int code, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(code, permissions, results);
        if (code == 712 && results.length > 0 && results[0] == 0)
            ((GaonApplication)getApplication()).subscribe();
    }
    @Override protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        String id = intentRoute(intent);
        if (id != null) channel.invokeMethod("launchRoute", id);
    }
    @Override public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        update = new PreviewUpdate(this);
        launchRoute = intentRoute(getIntent());
        try {
            android.content.pm.ShortcutManager manager=getSystemService(android.content.pm.ShortcutManager.class);
            if(manager!=null&&!manager.isRateLimitingActive()){
                java.util.ArrayList<android.content.pm.ShortcutInfo> links=new java.util.ArrayList<>();
                for(String[] pair:new String[][]{{"report","शिकायत दर्ज करें"},{"register","रजिस्टर"},{"contact","ज़रूरी नंबर"}}){
                    links.add(new android.content.pm.ShortcutInfo.Builder(this,pair[0])
                        .setShortLabel(pair[1])
                        .setIntent(new Intent(this,MainActivity.class).setAction(Intent.ACTION_VIEW).putExtra("shortcut",pair[0]))
                        .build());
                }
                manager.setDynamicShortcuts(links);
            }
        } catch(IllegalStateException ignored) { /* Locked device */ }
        channel = new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "gaon/device");
        channel.setMethodCallHandler((call, result) -> {
            if (call.method.equals("appVersion")) {
                try {
                    result.success(getPackageManager().getPackageInfo(getPackageName(),0).versionName);
                } catch (android.content.pm.PackageManager.NameNotFoundException e) {
                    result.success(null);
                }
                return;
            }
            if (call.method.equals("startPushTest")) {
                ((GaonApplication)getApplication()).startPushTest(result);
                return;
            }
            if (call.method.equals("finishPushTest")) {
                ((GaonApplication)getApplication()).finishPushTest();
                result.success(null);
                return;
            }
            if (call.method.equals("followIssues")) {
                ((GaonApplication)getApplication()).follow(call.arguments());
                result.success(null);
                return;
            }
            if (call.method.equals("bloodPush")) {
                GaonApplication app = (GaonApplication)getApplication();
                boolean ready = app.configure(call.argument("appId"), call.argument("apiKey"));
                if (ready) {
                    if (android.os.Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission("android.permission.POST_NOTIFICATIONS") != 0) {
                        var prefs = getSharedPreferences("bloodPush", MODE_PRIVATE);
                        if (!prefs.getBoolean("asked", false)) {
                            prefs.edit().putBoolean("asked", true).apply();
                            requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"},712);
                        }
                    } else app.subscribe();
                }
                result.success(ready);
                return;
            }
            if (call.method.equals("previewVersion") || call.method.equals("downloadPreview")) {
                if (!"in.aapnogaon.preview".equals(getPackageName())) { result.success(null); return; }
                try {
                    if (call.method.equals("previewVersion")) {
                        result.success(getPackageManager().getPackageInfo(getPackageName(),0).versionCode);
                    } else {
                        update.start(call.argument("version"), call.argument("versionCode"),
                            call.argument("sha256"), result);
                    }
                } catch (Exception e) { result.error("update","Update unavailable",null); }
                return;
            }
            if (call.method.equals("voterSearch")) {
                try {
                    startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("https://sec.rajasthan.gov.in/SE_Default.aspx")));
                    result.success(true);
                } catch (android.content.ActivityNotFoundException e) { result.success(false); }
                return;
            }
            if (call.method.equals("directory")) { result.success(getNoBackupFilesDir().getPath()); return; }
            if (call.method.equals("launchRoute")) { result.success(launchRoute); launchRoute=null; return; }
            if (pending != null) { result.error("busy","Try again",null); return; }
            pending=result;
            try {
                if(call.method.equals("saveImage")||call.method.equals("shareImage")||call.method.equals("printImage")){
                    exportImage(call.method,(byte[])call.arguments);
                }else if(call.method.equals("share") || call.method.equals("dial")){
                    String value=(String)call.arguments;
                    if(call.method.equals("share")){
                        startActivity(Intent.createChooser(new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT,value),null));
                    }else{
                        if(!value.matches("[+]?[0-9]{3,15}"))throw new IllegalArgumentException();
                        startActivity(new Intent(Intent.ACTION_DIAL,Uri.fromParts("tel",value,null)));
                    }
                    pending=null;result.success(null);
                }else if(call.method.equals("camera")){
                    java.io.File dir=new java.io.File(getCacheDir(),"capture");
                    dir.mkdirs();
                    captured=java.io.File.createTempFile("camera",".jpg",dir);
                    Uri uri=androidx.core.content.FileProvider.getUriForFile(this,getPackageName()+".camera",captured);
                    Intent camera=new Intent(android.provider.MediaStore.ACTION_IMAGE_CAPTURE);
                    camera.putExtra(android.provider.MediaStore.EXTRA_OUTPUT,uri);
                    camera.addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION|Intent.FLAG_GRANT_READ_URI_PERMISSION);
                    startActivityForResult(camera,503);
                }else if (call.method.equals("voice")) {
                    Intent i=new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
                    i.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
                    i.putExtra(RecognizerIntent.EXTRA_LANGUAGE,(String)call.arguments);
                    startActivityForResult(i, 501);
                } else if (call.method.equals("photo")) {
                    startActivityForResult(new Intent(Intent.ACTION_GET_CONTENT).setType("image/*").addCategory(Intent.CATEGORY_OPENABLE),502);
                } else { pending=null; result.notImplemented(); }
            } catch(Exception e){ pending=null; result.error("unavailable","Feature unavailable",null); }
        });
    }
    @Override protected void onActivityResult(int request, int code, Intent data) {
        super.onActivityResult(request,code,data);
        if(request==519){ update.install(false); return; }
        if(request==504 && pending!=null){
            MethodChannel.Result reply=pending;
            pending=null;
            byte[] bytes=png;png=null;
            if(code!=Activity.RESULT_OK || data==null){reply.success(null);return;}
            new Thread(()->{
                try(java.io.OutputStream out=getContentResolver().openOutputStream(data.getData())){
                    out.write(bytes);
                    runOnUiThread(()->reply.success(null));
                }catch(Exception e){runOnUiThread(()->reply.error("save","Cannot save",null));}
            }).start();
            return;
        }
        if (pending==null || (request!=501 && request!=502 && request!=503)) return;
        MethodChannel.Result result=pending;
        pending=null;
        java.io.File file=request==503?captured:null;
        if(code!=Activity.RESULT_OK || (file==null && data==null)){if(file!=null)file.delete();result.success(null);return;}
        if (request==501) {
            List<String> list=data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS);
            result.success(list==null || list.isEmpty()?null:list.get(0));
            return;
        }
        new Thread(() -> {
            try {
                ImageDecoder.Source src=file!=null?ImageDecoder.createSource(file):ImageDecoder.createSource(getContentResolver(),data.getData());
                Bitmap bitmap=ImageDecoder.decodeBitmap(src,(decoder,info,s) -> {
                    int w=info.getSize().getWidth(),h=info.getSize().getHeight();
                    float scale=Math.min(1f,960f/Math.max(w,h));
                    decoder.setTargetSize(Math.max(1,(int)(w*scale)),Math.max(1,(int)(h*scale)));
                    decoder.setAllocator(ImageDecoder.ALLOCATOR_SOFTWARE);
                });
                ByteArrayOutputStream bytes=new ByteArrayOutputStream();
                bitmap.compress(Bitmap.CompressFormat.JPEG,72,bytes);
                if(bytes.size()>360000){bytes.reset();bitmap.compress(Bitmap.CompressFormat.JPEG,45,bytes);}
                runOnUiThread(()->result.success(bytes.toByteArray()));
            } catch(Exception e){ runOnUiThread(()->result.error("image","Choose another image",null)); }
            finally{if(file!=null)file.delete();}
        }).start();
    }
}
