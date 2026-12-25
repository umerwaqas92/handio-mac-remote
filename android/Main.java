package local.palm.remote;
import android.app.*;
import android.content.*;
import android.content.pm.ActivityInfo;
import android.content.res.*;
import android.os.*;
import android.view.*;
import android.view.inputmethod.EditorInfo;
import android.widget.*;
import android.graphics.*;
import android.graphics.drawable.*;
import android.hardware.Camera;
import com.google.zxing.*;
import com.google.zxing.common.HybridBinarizer;
import com.google.zxing.qrcode.QRCodeReader;
import java.io.*;
import java.net.*;
import java.util.concurrent.*;
import java.security.*;
import java.security.cert.X509Certificate;
import javax.net.ssl.*;
import org.json.JSONObject;

public class Main extends Activity {
 static final int BG=0xff0b151f,CARD=0xff152433,KEY=0xff223446,ACCENT=0xff19b394,TEXT=0xffeef6fb,MUTED=0xff9bb6c7,WARN=0xffffc56b;
 static final String CODE="PALM2[|][0-9.]+:[0-9]+[|][a-f0-9]{64}[|][a-f0-9]{48}";

 LinearLayout page,pads,top,type; TextView notice,pad; FrameLayout picture; Screen screen; Button preview,drag;
 Camera camera; boolean held,scroll,typing,auto=true; float x,y,travel,restX,restY,span,startSpan; int fingers,mode,atX=-1,atY=-1;
 volatile boolean viewing; volatile Socket socket; volatile int generation;
 final BlockingQueue<String> q=new ArrayBlockingQueue<>(256);

 // ---- Small view helpers

 int dp(float n){return Math.round(n*getResources().getDisplayMetrics().density);}
 SharedPreferences saved(){return getSharedPreferences("palm",MODE_PRIVATE);}
 Drawable box(int color,int radius){GradientDrawable g=new GradientDrawable();g.setColor(color);g.setCornerRadius(dp(radius));return g;}
 TextView label(String s,int size,int color){TextView t=new TextView(this);t.setText(s);t.setTextSize(size);t.setTextColor(color);t.setLineSpacing(0,1.15f);return t;}
 void add(View v,int height,int top){LinearLayout.LayoutParams l=new LinearLayout.LayoutParams(-1,height);l.topMargin=dp(top);page.addView(v,l);}
 Button button(String name,int color,View.OnClickListener action){
  Button b=new Button(this);b.setText(name);b.setAllCaps(false);b.setTextSize(15);b.setPadding(dp(4),0,dp(4),0);b.setMinWidth(0);b.setMinimumWidth(0);b.setMaxLines(1);
  b.setTextColor(TEXT);b.setStateListAnimator(null);
  b.setBackground(new RippleDrawable(ColorStateList.valueOf(0x40ffffff),box(color,12),null));
  b.setOnClickListener(v->{v.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY);action.onClick(v);});return b;
 }
 LinearLayout row(ViewGroup to,View... items){
  LinearLayout r=new LinearLayout(this);
  for(View v:items){LinearLayout.LayoutParams l=new LinearLayout.LayoutParams(0,-1,1);l.setMargins(dp(3),0,dp(3),0);r.addView(v,l);}
  LinearLayout.LayoutParams l=new LinearLayout.LayoutParams(-1,dp(48));l.topMargin=dp(6);to.addView(r,l);return r;
 }
 Button key(String name,String say,String event){Button b=button(name,KEY,v->send(event));b.setContentDescription(say);return b;}
 ImageButton iconKey(String icon,String say,String event){
  ImageButton b=new ImageButton(this);b.setImageResource(getResources().getIdentifier("key_"+icon,"drawable",getPackageName()));b.setContentDescription(say);b.setStateListAnimator(null);
  b.setBackground(new RippleDrawable(ColorStateList.valueOf(0x40ffffff),box(KEY,12),null));
  b.setOnClickListener(v->{v.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY);send(event);});return b;
 }
 void base(){
  setRequestedOrientation(ActivityInfo.SCREEN_ORIENTATION_PORTRAIT);
  getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
  getWindow().setStatusBarColor(BG);getWindow().setNavigationBarColor(BG);
  page=new LinearLayout(this);page.setOrientation(LinearLayout.VERTICAL);page.setBackgroundColor(BG);page.setPadding(dp(14),dp(10),dp(14),dp(12));setContentView(page);
 }

 // ---- Home

 public void onCreate(Bundle b){super.onCreate(b);home(null);}
 public void onStart(){super.onStart();if(auto&&socket==null&&camera==null&&saved().contains("code"))open(saved().getString("code",""));}
 void home(String problem){
  base();boolean paired=saved().contains("code");
  ScrollView sv=new ScrollView(this);sv.setFillViewport(true);
  LinearLayout outer=page,body=new LinearLayout(this);body.setOrientation(LinearLayout.VERTICAL);body.setGravity(Gravity.CENTER_VERTICAL);body.setPadding(dp(8),0,dp(8),0);
  sv.addView(body,-1,-1);outer.addView(sv,new LinearLayout.LayoutParams(-1,0,1));page=body;
  ImageView logo=new ImageView(this);logo.setImageResource(getResources().getIdentifier("icon","mipmap",getPackageName()));
  LinearLayout.LayoutParams l=new LinearLayout.LayoutParams(dp(84),dp(84));l.gravity=Gravity.CENTER_HORIZONTAL;body.addView(logo,l);
  TextView t=label(paired?"Welcome back":"Handio",26,TEXT);t.setTypeface(Typeface.DEFAULT_BOLD);t.setGravity(17);add(t,-2,14);
  t=label(paired?"Your phone is paired with your Mac.":"Mac Remote & Trackpad",16,MUTED);t.setGravity(17);add(t,-2,4);
  if(problem!=null){t=label(problem,15,WARN);t.setBackground(box(0xff33291a,14));t.setPadding(dp(16),dp(12),dp(16),dp(12));add(t,-2,20);}
  if(!paired){
   String[] steps={"Put your phone and Mac on the same Wi-Fi","Open Handio on your Mac to show its code","Scan the code. You only do this once"};
   for(int i=0;i<steps.length;i++){
    LinearLayout s=new LinearLayout(this);s.setGravity(Gravity.CENTER_VERTICAL);s.setBackground(box(CARD,14));s.setPadding(dp(14),dp(12),dp(14),dp(12));
    TextView n=label(""+(i+1),15,TEXT);n.setTypeface(Typeface.DEFAULT_BOLD);n.setGravity(17);n.setBackground(box(ACCENT,15));s.addView(n,dp(30),dp(30));
    TextView d=label(steps[i],16,TEXT);d.setPadding(dp(14),0,0,0);s.addView(d,new LinearLayout.LayoutParams(0,-2,1));
    add(s,-2,i==0?26:10);
   }
  }
  page=outer;
  if(paired)add(button("Connect",ACCENT,v->open(saved().getString("code",""))),dp(56),10);
  add(button(paired?"Scan a new code":"Scan Mac code",paired?KEY:ACCENT,v->askCamera()),dp(56),10);
  if(paired)add(button("Forget this Mac",BG,v->{saved().edit().clear().apply();home(null);}),dp(48),4);
 }
 void askCamera(){if(checkSelfPermission("android.permission.CAMERA")!=0)requestPermissions(new String[]{"android.permission.CAMERA"},1);else scan();}
 public void onRequestPermissionsResult(int n,String[] p,int[] a){
  if(a.length==0)return;
  if(a[0]==0){scan();return;}
  home("Handio needs the camera to scan the code on your Mac. It is used for nothing else.");
  if(!shouldShowRequestPermissionRationale("android.permission.CAMERA"))
   add(button("Open settings to allow camera",KEY,v->startActivity(new Intent("android.settings.APPLICATION_DETAILS_SETTINGS",android.net.Uri.parse("package:"+getPackageName())))),dp(52),10);
 }

 // ---- Scanner

 void stopCamera(){if(camera!=null){camera.setPreviewCallback(null);camera.stopPreview();camera.release();camera=null;}}
 void scan(){
  base();
  TextView t=label("Point at the code on your Mac",20,TEXT);t.setTypeface(Typeface.DEFAULT_BOLD);t.setGravity(17);add(t,-2,10);
  TextView hint=label("No code? Open Handio on your Mac, or click its hand icon in the menu bar, then Open Handio.",15,MUTED);hint.setGravity(17);add(hint,-2,6);
  FrameLayout f=new FrameLayout(this);f.setBackground(box(CARD,20));f.setClipToOutline(true);
  TextureView tv=new TextureView(this);f.addView(tv,-1,-1);
  View frame=new View(this);GradientDrawable g=(GradientDrawable)box(0,24);g.setStroke(dp(4),ACCENT);frame.setBackground(g);f.addView(frame,new FrameLayout.LayoutParams(dp(250),dp(250),17));
  LinearLayout.LayoutParams l=new LinearLayout.LayoutParams(-1,0,1);l.topMargin=dp(16);page.addView(f,l);
  add(button("Cancel",KEY,v->{stopCamera();home(null);}),dp(56),14);
  tv.setSurfaceTextureListener(new TextureView.SurfaceTextureListener(){
   public void onSurfaceTextureAvailable(SurfaceTexture st,int w,int h){
    try{
     camera=Camera.open(0);Camera.Parameters p=camera.getParameters();
     if(p.getSupportedFocusModes().contains("continuous-picture"))p.setFocusMode("continuous-picture");
     // Sharp enough to read the code from a distance, small enough to decode quickly.
     Camera.Size best=null;for(Camera.Size s:p.getSupportedPreviewSizes())if(s.width<=1280&&(best==null||s.width*s.height>best.width*best.height))best=s;
     if(best!=null)p.setPreviewSize(best.width,best.height);
     camera.setParameters(p);
     Camera.CameraInfo info=new Camera.CameraInfo();Camera.getCameraInfo(0,info);
     camera.setDisplayOrientation(info.facing==1?(360-info.orientation)%360:info.orientation);
     Camera.Size size=camera.getParameters().getPreviewSize();
     // Fill the box without stretching the picture.
     float have=(float)w/h,want=info.orientation%180==0?(float)size.width/size.height:(float)size.height/size.width;
     Matrix m=new Matrix();m.setScale(Math.max(1,want/have),Math.max(1,have/want),w/2f,h/2f);tv.setTransform(m);
     camera.setPreviewTexture(st);
     camera.setPreviewCallback(new Camera.PreviewCallback(){
      long last;
      public void onPreviewFrame(byte[] data,Camera c){
       if(camera!=c||SystemClock.elapsedRealtime()-last<200)return;last=SystemClock.elapsedRealtime();
       try{
        String code=new QRCodeReader().decode(new BinaryBitmap(new HybridBinarizer(new PlanarYUVLuminanceSource(data,size.width,size.height,0,0,size.width,size.height,false)))).getText();
        if(code.matches(CODE)){stopCamera();open(code);}
        else{hint.setTextColor(WARN);hint.setText(code.startsWith("PALM")?"This Mac has a different version of Handio. Update Handio on both.":"That is not a Handio code. Scan the one in the Handio window on your Mac.");}
       }catch(Exception ignored){}
      }});
     camera.startPreview();
    }catch(Exception e){stopCamera();home("The camera could not start. Close other camera apps and try again.");}
   }
   public boolean onSurfaceTextureDestroyed(SurfaceTexture s){stopCamera();return true;}
   public void onSurfaceTextureUpdated(SurfaceTexture s){}
   public void onSurfaceTextureSizeChanged(SurfaceTexture s,int w,int h){}
  });
 }

 // ---- Connection

 void disconnect(String problem){
  generation++;viewing=false;stopCamera();Socket s=socket;socket=null;if(s!=null)new Thread(()->{try{s.close();}catch(Exception ignored){}}).start();
  home(problem);
 }
 public void onStop(){super.onStop();disconnect(null);}
 public void onBackPressed(){if(page.getTag()!=null){auto=false;disconnect(null);}else if(camera!=null){stopCamera();home(null);}else finish();}
 void open(String code){
  auto=true;base();page.setTag("busy");page.setGravity(17);
  page.addView(new ProgressBar(this),dp(48),dp(48));
  TextView t=label("Connecting to your Mac…",18,TEXT);t.setGravity(17);add(t,-2,18);
  LinearLayout.LayoutParams l=new LinearLayout.LayoutParams(dp(160),dp(52));l.topMargin=dp(28);
  page.addView(button("Cancel",KEY,v->{auto=false;disconnect(null);}),l);
  int id=++generation;new Thread(()->connect(code,id)).start();
 }
 void connect(String code,int id){
  String problem="Can’t reach your Mac. Check that:\n•  Handio is open on the Mac and the Mac is awake\n•  Both are on the same Wi-Fi (not a guest network)\n\nIf the Mac’s network changed, scan its code again.";
  try{
   String[] a=code.split("[|]"),hp=a[1].split(":");
   InetAddress ip=InetAddress.getByName(hp[0]);if(!ip.isSiteLocalAddress())throw new IOException();
   SSLContext ctx=SSLContext.getInstance("TLSv1.3");
   ctx.init(null,new TrustManager[]{new X509TrustManager(){
    public X509Certificate[] getAcceptedIssuers(){return new X509Certificate[0];}
    public void checkClientTrusted(X509Certificate[] c,String t)throws java.security.cert.CertificateException{throw new java.security.cert.CertificateException();}
    public void checkServerTrusted(X509Certificate[] c,String t)throws java.security.cert.CertificateException{
     try{StringBuilder h=new StringBuilder();for(byte b:MessageDigest.getInstance("SHA-256").digest(c[0].getEncoded()))h.append(String.format("%02x",b&255));
     if(h.toString().equals(a[2]))return;}catch(Exception ignored){}
     throw new java.security.cert.CertificateException("Wrong Mac");}
   }},null);
   try(SSLSocket s=(SSLSocket)ctx.getSocketFactory().createSocket()){
    if(id!=generation)return;socket=s;s.connect(new InetSocketAddress(ip,Integer.parseInt(hp[1])),5000);s.setSoTimeout(7000);s.setTcpNoDelay(true);
    DataInputStream in=new DataInputStream(new BufferedInputStream(s.getInputStream(),65536));OutputStream out=s.getOutputStream();
    problem="This phone is no longer paired with that Mac. Scan its code again.";
    try{s.startHandshake();out.write((a[3]+"\n").getBytes("UTF-8"));if(in.readUnsignedShort()!=0x4f4b)throw new IOException();}
    catch(SocketTimeoutException e){problem="Your Mac did not answer. Try again.";throw e;}
    problem="Connection to your Mac was lost.";
    saved().edit().putString("code",code).apply();
    // The Mac answers a ping every 3 seconds, so silence means the link is gone.
    s.setSoTimeout(12000);q.clear();runOnUiThread(()->{if(generation==id)controls();});
    new Thread(()->{try{while(id==generation){
     int n=in.readInt();
     if(n<=-1000){atX=(-1000-n)/1001;atY=(-1000-n)%1001;continue;}
     if(n<0){runOnUiThread(()->{if(id==generation)warn(n==-1?null:"Your Mac is blocking control. In the Handio window on your Mac, click Allow… and turn Handio on.");});continue;}
     if(n>8000000)throw new IOException();
     byte[] data=new byte[n];in.readFully(data);Bitmap b=BitmapFactory.decodeByteArray(data,0,n);
     runOnUiThread(()->{if(id==generation&&viewing)show(b,id);});
    }}catch(Exception e){try{s.close();}catch(Exception ignored){}}}).start();
    long ping=0;
    while(id==generation){
     String line=q.poll(1,TimeUnit.SECONDS);
     if(line!=null)out.write((line+"\n").getBytes("UTF-8"));
     if(SystemClock.elapsedRealtime()-ping>3000){ping=SystemClock.elapsedRealtime();out.write("{\"K\":\"ping\"}\n".getBytes("UTF-8"));}
    }
   }
  }catch(Exception e){}
  finally{String why=problem;runOnUiThread(()->{if(id==generation)disconnect(why);});}
 }
 void send(String k){event(k,0,0,"");}
 void event(String k,int dx,int dy,String text){
  try{
   String line=new JSONObject().put("K",k).put("X",dx).put("Y",dy).put("T",text).toString();
   // On slow Wi-Fi skip pointer steps, but never lose a click or typed text.
   if(!q.offer(line)&&!k.equals("move")&&!k.equals("scroll"))disconnect("The Wi-Fi is too slow. Move closer and connect again.");
  }catch(org.json.JSONException ignored){}
 }

 // ---- Remote

 void warn(String s){if(s!=null)notice.setText(s);notice.setVisibility(s==null?View.GONE:View.VISIBLE);}
 void show(Bitmap b,int id){
  if(b==null){toggle();Toast.makeText(this,"On your Mac, open the Handio window, allow the screen, then restart Handio.",Toast.LENGTH_LONG).show();return;}
  screen.show(b,atX,atY);picture.postDelayed(()->{if(id==generation&&viewing)send("view");},40);
 }
 void toggle(){
  viewing=!viewing;preview.setText(viewing?"Hide screen":"Show screen");
  if(viewing)send("view");else screen.show(null,-1,-1);
  // Turning the phone sideways gives the Mac screen the whole display.
  setRequestedOrientation(viewing?ActivityInfo.SCREEN_ORIENTATION_FULL_USER:ActivityInfo.SCREEN_ORIENTATION_PORTRAIT);
  arrange();
 }
 public void onConfigurationChanged(Configuration c){super.onConfigurationChanged(c);if(socket!=null&&pads!=null)arrange();}
 void arrange(){
  boolean wide=viewing&&getResources().getConfiguration().orientation==Configuration.ORIENTATION_LANDSCAPE;
  picture.setVisibility(viewing?View.VISIBLE:View.GONE);
  LinearLayout.LayoutParams l=wide?new LinearLayout.LayoutParams(-1,0,1):new LinearLayout.LayoutParams(-1,0,2.3f);
  // Edge to edge, for the largest picture.
  if(!wide){l.topMargin=dp(10);l.leftMargin=l.rightMargin=-dp(14);}picture.setLayoutParams(l);
  // Sideways is just the Mac screen. Turn the phone upright for the other controls.
  top.setVisibility(wide?View.GONE:View.VISIBLE);type.setVisibility(wide?View.GONE:View.VISIBLE);
  int full=View.SYSTEM_UI_FLAG_FULLSCREEN|View.SYSTEM_UI_FLAG_HIDE_NAVIGATION|View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY;
  page.setSystemUiVisibility(wide?full:0);page.setPadding(wide?0:dp(14),wide?0:dp(10),wide?0:dp(14),wide?0:dp(12));
  pad.setVisibility(wide?View.GONE:View.VISIBLE);
  pads.setVisibility(wide||typing?View.GONE:View.VISIBLE);
 }
 void controls(){
  base();page.setTag("remote");page.setClipToPadding(false);held=false;viewing=false;typing=false;
  getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
  top=new LinearLayout(this);top.setGravity(Gravity.CENTER_VERTICAL);
  TextView on=label("●  Connected",15,ACCENT);top.addView(on,new LinearLayout.LayoutParams(0,-2,1));
  preview=button("Show screen",ACCENT,v->toggle());top.addView(preview,dp(118),dp(42));
  LinearLayout.LayoutParams l=new LinearLayout.LayoutParams(dp(104),dp(42));l.leftMargin=dp(8);top.addView(button("Disconnect",KEY,v->{auto=false;disconnect(null);}),l);
  page.addView(top,-1,-2);
  notice=label("",14,WARN);notice.setBackground(box(0xff33291a,12));notice.setPadding(dp(14),dp(10),dp(14),dp(10));notice.setVisibility(View.GONE);add(notice,-2,8);

  picture=new FrameLayout(this);page.addView(picture);
  screen=new Screen(this);screen.setContentDescription("Mac screen");screen.setOnTouchListener((v,e)->touchScreen(e));picture.addView(screen,-1,-1);
  LinearLayout zoom=new LinearLayout(this);
  for(boolean in:new boolean[]{false,true}){
   Button b=button(in?"+":"−",0xcc223446,v->screen.zoom(in?1.5f:1/1.5f,screen.getWidth()/2f,screen.getHeight()/2f));
   b.setTextSize(22);b.setContentDescription(in?"Zoom in":"Zoom out");LinearLayout.LayoutParams z=new LinearLayout.LayoutParams(dp(46),dp(44));z.leftMargin=dp(6);zoom.addView(b,z);
  }
  FrameLayout.LayoutParams corner=new FrameLayout.LayoutParams(-2,-2,Gravity.BOTTOM|Gravity.RIGHT);corner.setMargins(0,0,dp(10),dp(10));picture.addView(zoom,corner);
  pad=label("Slide to move   •   Tap to click\nTwo fingers: slide to scroll, tap to right-click",14,MUTED);pad.setGravity(17);pad.setBackground(box(CARD,20));
  l=new LinearLayout.LayoutParams(-1,0,1);l.topMargin=dp(10);l.bottomMargin=dp(4);page.addView(pad,l);
  pad.setOnTouchListener((v,e)->touch(e));

  pads=new LinearLayout(this);pads.setOrientation(LinearLayout.VERTICAL);page.addView(pads,-1,-2);
  drag=button("Drag",KEY,v->{held=!held;send(held?"down":"up");drag.setText(held?"Let go":"Drag");drag.setTextColor(held?WARN:TEXT);});
  row(pads,key("Click","Click","click"),drag,key("Right-click","Right-click","menu"));
  row(pads,key("Esc","Escape","esc"),key("Tab","Tab","tab"),key("Space","Space","space"),iconKey("back","Delete","back"),iconKey("enter","Return","enter"));
  row(pads,iconKey("left","Left","left"),iconKey("up","Up","up_arrow"),iconKey("down","Down","down_arrow"),iconKey("right","Right","right"));
  row(pads,key("Copy","Copy","copy"),key("Paste","Paste","paste"),key("Undo","Undo","undo"),key("Select all","Select all","all"));

  EditText edit=new EditText(this);edit.setHint("Type here, then Send");edit.setHintTextColor(MUTED);edit.setTextColor(TEXT);edit.setTextSize(16);edit.setSingleLine();edit.setBackground(box(CARD,12));edit.setPadding(dp(14),0,dp(14),0);
  edit.setFilters(new android.text.InputFilter[]{new android.text.InputFilter.LengthFilter(512)});edit.setImeOptions(EditorInfo.IME_ACTION_SEND|EditorInfo.IME_FLAG_NO_EXTRACT_UI);
  Runnable go=()->{String s=edit.getText().toString();if(s.isEmpty())send("enter");else event("text",0,0,s);edit.setText("");};
  edit.setOnEditorActionListener((v,a,e)->{if(e==null||e.getAction()==KeyEvent.ACTION_DOWN)go.run();return true;});
  type=row(page,edit,button("Send",ACCENT,v->go.run()));((LinearLayout.LayoutParams)edit.getLayoutParams()).weight=3;

  // Make room while the phone keyboard is open.
  View root=getWindow().getDecorView();
  page.addOnLayoutChangeListener((v,a,b,c,d,e,f,g,h)->{
   Rect r=new Rect();root.getWindowVisibleDisplayFrame(r);boolean open=root.getHeight()-r.bottom>dp(150);
   if(open!=typing){typing=open;v.post(this::arrange);}
  });
  toggle(); // the Mac screen shows by default
 }
 // Trackpad: one finger moves, two scroll.
 boolean touch(MotionEvent e){
  int a=e.getActionMasked();float u=e.getX(),w=e.getY();
  if(a==MotionEvent.ACTION_DOWN){scroll=false;travel=restX=restY=0;}
  if(a==MotionEvent.ACTION_POINTER_DOWN)scroll=true;
  if(a==MotionEvent.ACTION_MOVE&&(!scroll||e.getPointerCount()>1)){
   slide(u-x,w-y,scroll);
  }
  if(a==MotionEvent.ACTION_UP&&travel<6&&!held){send(scroll?"menu":"click");pad.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY);}
  x=u;y=w;return true;
 }
 void slide(float px,float py,boolean scrolling){
  float one=getResources().getDisplayMetrics().density,dx=px/one,dy=py/one,step=(float)Math.hypot(dx,dy);travel+=step;
  // Slow is precise, fast crosses the screen. Leftover fractions carry over.
  float speed=scrolling?2.5f:1.2f+Math.min(2.6f,step*.18f);
  restX+=dx*speed;restY+=dy*speed;int mx=(int)restX,my=(int)restY;restX-=mx;restY-=my;
  if(travel>=6&&(mx!=0||my!=0))event(scrolling?"scroll":"move",mx,my,"");
 }
 // Mac screen: tap clicks that spot, drag looks around, pinch zooms, two fingers scroll.
 boolean touchScreen(MotionEvent e){
  int a=e.getActionMasked(),n=0,up=a==MotionEvent.ACTION_POINTER_UP?e.getActionIndex():-1;float u=0,w=0;
  for(int i=0;i<e.getPointerCount();i++)if(i!=up){u+=e.getX(i);w+=e.getY(i);n++;}
  u/=n;w/=n;float wide=e.getPointerCount()>1?(float)Math.hypot(e.getX(0)-e.getX(1),e.getY(0)-e.getY(1)):0;
  if(a==MotionEvent.ACTION_DOWN){travel=restX=restY=0;fingers=1;mode=0;}
  if(a==MotionEvent.ACTION_POINTER_DOWN){fingers=2;mode=0;startSpan=wide;}
  if(a==MotionEvent.ACTION_MOVE){
   if(n>1){
    if(mode==0&&Math.abs(wide-startSpan)>dp(14)){mode=1;span=wide;}
    if(mode==1){screen.zoom(wide/Math.max(1,span),u,w);screen.pan(u-x,w-y);}
    else{slide(u-x,w-y,true);if(travel>dp(8))mode=2;}
   }else if(fingers==1){
    if(!held&&screen.cropped()){travel+=Math.hypot(u-x,w-y)/getResources().getDisplayMetrics().density;if(travel>=6)screen.pan(u-x,w-y);}
    else slide(u-x,w-y,false);
   }
  }
  if(a==MotionEvent.ACTION_UP&&travel<6&&mode==0&&!held){
   if(fingers>1)send("menu");else{int[] p=screen.spot(u,w);if(p!=null)event("tap",p[0],p[1],"");}
   screen.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY);
  }
  x=u;y=w;span=wide;return true;
 }

 // The Mac picture. Upright it fills the space and crops the sides; sideways it shows everything.
 static class Screen extends View{
  final Paint smooth=new Paint(Paint.FILTER_BITMAP_FLAG);final Matrix m=new Matrix();
  Bitmap b;float size,left,top;boolean chosen;int lastX=-1,lastY=-1;
  Screen(Context c){super(c);}
  float whole(){return Math.min((float)getWidth()/b.getWidth(),(float)getHeight()/b.getHeight());}
  boolean ready(){return b!=null&&getWidth()>0&&getHeight()>0;}
  boolean cropped(){return ready()&&(b.getWidth()*size>getWidth()+1||b.getHeight()*size>getHeight()+1);}
  void start(){
   chosen=false;if(!ready())return;
   size=getWidth()>getHeight()*1.5f?whole():Math.max((float)getWidth()/b.getWidth(),(float)getHeight()/b.getHeight());
   left=(getWidth()-b.getWidth()*size)/2;top=(getHeight()-b.getHeight()*size)/2;keep();
  }
  float hold(float at,float picture,float room){return picture<=room?(room-picture)/2:Math.max(room-picture,Math.min(0,at));}
  void keep(){size=Math.max(whole(),size);left=hold(left,b.getWidth()*size,getWidth());top=hold(top,b.getHeight()*size,getHeight());invalidate();}
  void pan(float dx,float dy){if(!ready())return;left+=dx;top+=dy;keep();}
  void zoom(float by,float x,float y){
   if(!ready())return;float next=Math.max(whole(),Math.min(whole()*6,size*by));
   left=x-(x-left)*next/size;top=y-(y-top)*next/size;size=next;chosen=true;keep();
  }
  protected void onSizeChanged(int w,int h,int ow,int oh){if(!ready())return;if(chosen&&(w>h)==(ow>oh))keep();else start();}
  void show(Bitmap next,int cx,int cy){
   boolean fresh=b==null||next==null||b.getWidth()!=next.getWidth()||b.getHeight()!=next.getHeight();
   b=next;if(fresh)start();
   // Follow the pointer when it moves out of view.
   if(ready()&&cx>=0&&lastX>=0&&(cx!=lastX||cy!=lastY)){
    float edge=Math.min(getWidth(),getHeight())*.15f,x=left+cx*b.getWidth()*size/1000,y=top+cy*b.getHeight()*size/1000;
    left+=Math.max(0,edge-x)-Math.max(0,x-getWidth()+edge);top+=Math.max(0,edge-y)-Math.max(0,y-getHeight()+edge);keep();
   }
   lastX=cx;lastY=cy;invalidate();
  }
  int[] spot(float x,float y){
   if(!ready())return null;float px=(x-left)/(b.getWidth()*size),py=(y-top)/(b.getHeight()*size);
   return px<0||py<0||px>=1||py>=1?null:new int[]{(int)(px*10000),(int)(py*10000)};
  }
  protected void onDraw(Canvas c){if(!ready())return;m.setScale(size,size);m.postTranslate(left,top);c.clipRect(0,0,getWidth(),getHeight());c.drawBitmap(b,m,smooth);}
 }
}
