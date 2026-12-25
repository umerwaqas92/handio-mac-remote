#import <QuartzCore/QuartzCore.h>
#import <ApplicationServices/ApplicationServices.h>
#import <Cocoa/Cocoa.h>
#import <CoreWLAN/CoreWLAN.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <CoreImage/CoreImage.h>
#include <ifaddrs.h>
#include <arpa/inet.h>

// Address on the named interface, or on any en* (Wi-Fi or Ethernet) when name is NULL.
static char *privateAddress(const char *name){
 struct ifaddrs *list;
 if(getifaddrs(&list))return NULL;
 char *result=NULL;
 for(struct ifaddrs *i=list;i;i=i->ifa_next){
  if(!i->ifa_addr || i->ifa_addr->sa_family!=AF_INET)continue;
  if(name?strcmp(i->ifa_name,name):strncmp(i->ifa_name,"en",2))continue;
  struct in_addr a=((struct sockaddr_in *)i->ifa_addr)->sin_addr;
  uint32_t ip=ntohl(a.s_addr);
  if((ip>>24)==10 || (ip>>20)==0xac1 || (ip>>16)==0xc0a8){result=strdup(inet_ntoa(a));break;}
 }
 freeifaddrs(list);return result;
}
char *wifi(void){
 @autoreleasepool{
  NSString *name=[[[CWWiFiClient sharedWiFiClient] interface] interfaceName];
  char *result=name?privateAddress(name.UTF8String):NULL;
  return result?result:privateAddress(NULL);
 }
}
int controlsAllowed(void){return AXIsProcessTrusted();}
static volatile int phone=0;
void setConnected(int on){phone=on;}
static volatile int web=0;
void setWeb(int on){web=on;}
extern void goRemoteOn(char *);
extern void goRemoteOff(void);
void relaunchApp(void){
 dispatch_async(dispatch_get_main_queue(),^{
  // Wait for this copy to exit so the port is free again.
  NSTask *t=[[NSTask new]autorelease];
  t.launchPath=@"/bin/sh";
  t.arguments=@[@"-c",@"while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; open \"$0\"",NSBundle.mainBundle.bundlePath,[NSString stringWithFormat:@"%d",getpid()]];
  [t launch];[NSApp terminate:nil];
 });
}
static void settings(NSString *pane){
 [[NSWorkspace sharedWorkspace]openURL:[NSURL URLWithString:[@"x-apple.systempreferences:com.apple.preference.security?" stringByAppendingString:pane]]];
}
// One window for everything: permissions, then one way to connect at a time.
@interface Panel:NSObject
@property(retain) NSWindow *window;
@property(retain) NSView *area;
@property(retain) NSTextField *status,*controls,*screen,*address;
@property(retain) NSButton *controlsButton,*screenButton;
@property(retain) NSSegmentedControl *tabs;
@property(retain) NSStatusItem *bar;
@property(retain) NSMenuItem *offItem;
@property(copy) NSString *pairing,*link,*message;
@property BOOL asked;
@end
static Panel *shared;
static NSTextField *text(NSView *in,NSString *s,NSRect r,CGFloat size,BOOL bold){
 NSTextField *t=[NSTextField wrappingLabelWithString:s];
 t.frame=r;t.font=bold?[NSFont boldSystemFontOfSize:size]:[NSFont systemFontOfSize:size];
 [in addSubview:t];return t;
}
static NSTextField *note(NSView *in,NSString *s,NSRect r){NSTextField *t=text(in,s,r,12,NO);t.textColor=NSColor.secondaryLabelColor;return t;}
static NSButton *button(NSView *in,NSString *title,SEL action,NSRect r){
 NSButton *b=[NSButton buttonWithTitle:title target:shared action:action];b.frame=r;[in addSubview:b];return b;
}
static NSBox *line(NSView *in,CGFloat y){NSBox *b=[[[NSBox alloc]initWithFrame:NSMakeRect(24,y,392,1)]autorelease];b.boxType=NSBoxSeparator;[in addSubview:b];return b;}
static void qrCard(NSView *in,NSString *payload,CGFloat x,CGFloat y){
 CIFilter *f=[CIFilter filterWithName:@"CIQRCodeGenerator"];
 [f setValue:[payload dataUsingEncoding:NSUTF8StringEncoding] forKey:@"inputMessage"];
 NSCIImageRep *rep=[NSCIImageRep imageRepWithCIImage:[f.outputImage imageByApplyingTransform:CGAffineTransformMakeScale(12,12)]];
 NSImage *img=[[[NSImage alloc]initWithSize:rep.size]autorelease];[img addRepresentation:rep];
 NSView *card=[[[NSView alloc]initWithFrame:NSMakeRect(x,y,260,260)]autorelease];
 card.wantsLayer=YES;card.layer.backgroundColor=NSColor.whiteColor.CGColor;card.layer.cornerRadius=14;
 NSImageView *iv=[[[NSImageView alloc]initWithFrame:NSMakeRect(12,12,236,236)]autorelease];
 iv.image=img;iv.imageScaling=NSImageScaleProportionallyUpOrDown;[card addSubview:iv];[in addSubview:card];
}
// macOS shows its own prompt once per build. After that, go to the right page in Settings.
static BOOL firstAsk(NSString *what){
 NSDate *built=[[NSFileManager defaultManager]attributesOfItemAtPath:NSBundle.mainBundle.executablePath error:nil].fileModificationDate;
 NSString *key=[NSString stringWithFormat:@"asked %@",what];NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
 double now=built.timeIntervalSince1970;BOOL first=[d doubleForKey:key]!=now;[d setDouble:now forKey:key];return first;
}
@implementation Panel
-(void)show:(id)sender{[NSApp activateIgnoringOtherApps:YES];[self.window makeKeyAndOrderFront:nil];}
-(void)permit:(id)sender{
 if(firstAsk(@"controls"))AXIsProcessTrustedWithOptions((CFDictionaryRef)@{(NSString*)kAXTrustedCheckOptionPrompt:@YES});
 else settings(@"Privacy_Accessibility");
}
-(void)permitScreen:(id)sender{
 if(self.asked){relaunchApp();return;}
 self.asked=YES;[self refresh:nil];
 if(firstAsk(@"screen"))CGRequestScreenCaptureAccess();else settings(@"Privacy_ScreenCapture");
}
-(void)restart:(id)sender{relaunchApp();}
-(void)unpair:(id)sender{
 NSAlert *a=[[NSAlert new]autorelease];
 a.messageText=@"Make new pairing codes?";
 a.informativeText=@"Every phone paired before will stop working until it scans a new code.";
 [a addButtonWithTitle:@"Make new codes"];[a addButtonWithTitle:@"Cancel"];
 [self show:nil];
 [a beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse r){
 if(r!=NSAlertFirstButtonReturn)return;
 NSString *dir=NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,NSUserDomainMask,YES).firstObject;
 [[NSFileManager defaultManager]removeItemAtPath:[dir stringByAppendingPathComponent:@"Palm/pairing.json"] error:nil];
 relaunchApp();
 }];
}
-(void)remoteQuick:(id)sender{goRemoteOn("");}
-(void)remoteOwn:(id)sender{
 NSString *host=[self.address.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
 if(!host.length){[self.window makeFirstResponder:self.address];return;}
 [NSUserDefaults.standardUserDefaults setObject:host forKey:@"host"];goRemoteOn((char*)host.UTF8String);
}
-(void)remoteStop:(id)sender{goRemoteOff();}
-(void)download:(id)sender{[[NSWorkspace sharedWorkspace]openURL:[NSURL URLWithString:@"https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/downloads/"]];}
-(void)copyLink:(id)sender{NSPasteboard *p=NSPasteboard.generalPasteboard;[p clearContents];[p setString:self.link forType:NSPasteboardTypeString];}
-(void)draw:(id)sender{
 NSString *typed=self.address?self.address.stringValue:[NSUserDefaults.standardUserDefaults stringForKey:@"host"]?:@"";
 self.address=nil;
 for(NSView *old in [[self.area.subviews copy]autorelease])[old removeFromSuperview];
 NSView *v=self.area; // 440 x 366
 if(self.tabs.selectedSegment==0){
 note(v,@"Open Handio on your phone and scan this. Use the same Wi-Fi as this Mac.",NSMakeRect(24,322,392,34)).alignment=NSTextAlignmentCenter;
 qrCard(v,self.pairing,90,52);
 note(v,@"Keep this code private. You only scan it once.",NSMakeRect(24,16,392,18)).alignment=NSTextAlignmentCenter;
 return;
 }
 if(self.link.length){
 note(v,@"Scan with the phone's camera. Anyone with this code can control this Mac, so keep it private.",NSMakeRect(24,322,392,34)).alignment=NSTextAlignmentCenter;
 qrCard(v,self.link,90,52);
 button(v,@"Copy link",@selector(copyLink:),NSMakeRect(84,8,132,32));
 button(v,@"Turn off",@selector(remoteStop:),NSMakeRect(224,8,132,32));
 return;
 }
 note(v,@"Opens as a web page, so there is nothing to install on the phone. It goes through Cloudflare, which could technically see your screen and typing. Off until you turn it on.",NSMakeRect(24,302,392,54));
 BOOL working=[self.message hasSuffix:@"…"];
 if(working){
 NSProgressIndicator *spin=[[[NSProgressIndicator alloc]initWithFrame:NSMakeRect(204,214,32,32)]autorelease];
 spin.style=NSProgressIndicatorStyleSpinning;[spin startAnimation:nil];[v addSubview:spin];
 text(v,self.message,NSMakeRect(24,160,392,40),13,NO).alignment=NSTextAlignmentCenter;
 button(v,@"Cancel",@selector(remoteStop:),NSMakeRect(154,116,132,32));
 return;
 }
 if(self.message.length){
 BOOL missing=[self.message containsString:@"Install cloudflared"];
 text(v,[@"⚠️  " stringByAppendingString:self.message],NSMakeRect(24,234,missing?270:392,58),12,NO);
 if(missing)button(v,@"Download…",@selector(download:),NSMakeRect(300,248,120,32));
 }
 text(v,@"Quick link",NSMakeRect(24,192,250,20),14,YES);
 note(v,@"No account needed. New link each time.",NSMakeRect(24,172,270,18));
 button(v,@"Turn on",@selector(remoteQuick:),NSMakeRect(300,176,120,32));
 line(v,152);
 text(v,@"My own address",NSMakeRect(24,118,250,20),14,YES);
 note(v,@"Never changes. Needs a Cloudflare account with a domain. Type an unused name on it. If needed, your browser opens to sign in.",NSMakeRect(24,68,392,48));
 NSTextField *t=[[[NSTextField alloc]initWithFrame:NSMakeRect(24,34,266,26)]autorelease];
 t.placeholderString=@"mac.example.com";t.stringValue=typed;t.font=[NSFont systemFontOfSize:13];t.target=self;
 [v addSubview:t];self.address=t;
 button(v,@"Turn on",@selector(remoteOwn:),NSMakeRect(300,30,120,32));
}
-(void)refresh:(id)timer{
 BOOL c=AXIsProcessTrusted(),s=CGPreflightScreenCaptureAccess(),on=phone||web;
 self.controls.stringValue=c?@"✅  Phone can control this Mac":@"⚠️  Let the phone control this Mac";
 self.controlsButton.hidden=c;
 self.screen.stringValue=s?@"✅  Phone can see this screen":self.asked?@"⚠️  Turned it on? Restart to finish":@"⚠️  Let the phone see this screen";
 self.screenButton.hidden=s;self.screenButton.title=self.asked?@"Restart":@"Allow…";
 self.status.stringValue=on?@"🟢  Phone connected":@"Waiting for a phone";
 self.offItem.hidden=!self.link.length;
 self.bar.button.image=[NSImage imageWithSystemSymbolName:on?@"hand.raised.fill":@"hand.raised" accessibilityDescription:@"Handio"];
}
@end
void setRemote(const char *link,const char *message){
 NSString *l=[[NSString alloc]initWithUTF8String:link],*m=[[NSString alloc]initWithUTF8String:message];
 dispatch_async(dispatch_get_main_queue(),^{
 shared.link=l;shared.message=m;[l release];[m release];
 [shared draw:nil];[shared refresh:nil];
 });
}
// Without an Edit menu, Command-V would not work in the address field.
static NSMenu *editMenu(void){
 NSMenu *bar=[[NSMenu new]autorelease],*edit=[[[NSMenu alloc]initWithTitle:@"Edit"]autorelease];
 [edit addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
 [edit addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
 [edit addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
 [edit addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
 [bar addItemWithTitle:@"" action:nil keyEquivalent:@""].submenu=[[NSMenu new]autorelease];
 [bar addItemWithTitle:@"Edit" action:nil keyEquivalent:@""].submenu=edit;return bar;
}
void runUI(const char *data){
 @autoreleasepool{
 [NSApplication sharedApplication];
 [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];NSApp.mainMenu=editMenu();
 Panel *panel=shared=[Panel new];
 NSString *payload=[NSString stringWithUTF8String:data];
 // Opened from the download, macOS runs a temporary copy that loses its permissions.
 NSString *here=NSBundle.mainBundle.bundlePath;
 if([here hasPrefix:@"/Volumes/"]||[here containsString:@"/AppTranslocation/"]||[here containsString:@"/Downloads/"])
 payload=@"Drag Handio into your Applications folder, then open it from there.\n\nYou can close this one with Quit Handio, under the hand icon in the menu bar.";
 BOOL ready=[payload hasPrefix:@"PALM2|"];
 NSWindow *w=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,440,ready?620:200) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
 w.sharingType=NSWindowSharingNone;w.title=@"Handio: Mac Remote & Trackpad";w.releasedWhenClosed=NO;panel.window=w;[w center];
 NSView *v=w.contentView;CGFloat top=v.bounds.size.height;
 NSImageView *logo=[[[NSImageView alloc]initWithFrame:NSMakeRect(20,top-72,56,56)]autorelease];
 logo.image=[NSImage imageNamed:@"Palm"]?:NSApp.applicationIconImage;[v addSubview:logo];
 text(v,@"Handio",NSMakeRect(86,top-44,300,26),19,YES);
 panel.status=note(v,@"",NSMakeRect(86,top-64,320,18));
 if(ready){
 panel.pairing=payload;
 panel.controls=text(v,@"",NSMakeRect(24,508,268,20),13,NO);
 panel.controlsButton=button(v,@"Allow…",@selector(permit:),NSMakeRect(300,502,120,32));
 panel.screen=text(v,@"",NSMakeRect(24,470,268,20),13,NO);
 panel.screenButton=button(v,@"Allow…",@selector(permitScreen:),NSMakeRect(300,464,120,32));
 line(v,448);
 panel.tabs=[NSSegmentedControl segmentedControlWithLabels:@[@"Android on Wi-Fi",@"iPhone or remote"] trackingMode:NSSegmentSwitchTrackingSelectOne target:panel action:@selector(draw:)];
 panel.tabs.frame=NSMakeRect(24,398,392,32);panel.tabs.segmentDistribution=NSSegmentDistributionFillEqually;panel.tabs.selectedSegment=0;[v addSubview:panel.tabs];
 panel.area=[[[NSView alloc]initWithFrame:NSMakeRect(0,16,440,366)]autorelease];[v addSubview:panel.area];
 [panel draw:nil];
 }else text(v,payload,NSMakeRect(24,30,392,76),14,NO);
 panel.bar=[[NSStatusBar systemStatusBar]statusItemWithLength:NSVariableStatusItemLength];
 NSMenu *menu=[NSMenu new];
 [menu addItemWithTitle:@"Open Handio" action:@selector(show:) keyEquivalent:@""].target=panel;
 panel.offItem=[menu addItemWithTitle:@"Turn off remote access" action:@selector(remoteStop:) keyEquivalent:@""];panel.offItem.target=panel;
 [menu addItemWithTitle:@"Restart Handio" action:@selector(restart:) keyEquivalent:@""].target=panel;
 if(ready)[menu addItemWithTitle:@"Unpair phones…" action:@selector(unpair:) keyEquivalent:@""].target=panel;
 [menu addItem:[NSMenuItem separatorItem]];
 [menu addItemWithTitle:@"Quit Handio" action:@selector(terminate:) keyEquivalent:@"q"];
 panel.bar.menu=menu;
 [panel refresh:nil];if(!ready)panel.status.stringValue=@"Not ready yet";
 else [NSTimer scheduledTimerWithTimeInterval:1 target:panel selector:@selector(refresh:) userInfo:nil repeats:YES];
 [NSApp finishLaunching];[panel show:nil];[NSApp run];
 }
}
static BOOL held=NO;
static void post(CGEventRef e){if(e){CGEventPost(kCGHIDEventTap,e);CFRelease(e);}}
// Without a click count macOS never sees a double-click.
static int clicks(CGPoint p,BOOL right){
 static CGPoint last;static double when;static int n;static BOOL side;
 double now=CACurrentMediaTime();
 n=(now-when<NSEvent.doubleClickInterval && side==right && fabs(p.x-last.x)<6 && fabs(p.y-last.y)<6)?n+1:1;
 when=now;last=p;side=right;return n;
}
static void mouse(CGEventType type,CGPoint p,BOOL right,int count){
 CGEventRef e=CGEventCreateMouseEvent(NULL,type,p,right?kCGMouseButtonRight:kCGMouseButtonLeft);
 if(e)CGEventSetIntegerValueField(e,kCGMouseEventClickState,count);
 post(e);
}
static void typeString(NSString *s){
 // macOS drops long strings sent in one event, so send short pieces.
 for(NSUInteger i=0;i<s.length;){
  NSUInteger n=MIN(16,s.length-i);
  if(i+n<s.length)n=NSMaxRange([s rangeOfComposedCharacterSequenceAtIndex:i+n-1])-i;
  UniChar chars[64];n=MIN(64,n);[s getCharacters:chars range:NSMakeRange(i,n)];
  for(int d=1;d>=0;d--){
   CGEventRef e=CGEventCreateKeyboardEvent(NULL,0,d);
   if(e){CGEventSetFlags(e,0);CGEventKeyboardSetUnicodeString(e,n,chars);}
   post(e);
  }
  i+=n;usleep(4000);
 }
}
void control(const char *k,int x,int y,const char *str){
 @autoreleasepool{
 NSString *key=[NSString stringWithUTF8String:k];
 if([key isEqual:@"text"]){typeString([NSString stringWithUTF8String:str]);return;}
 NSNumber *plain=@{@"enter":@36,@"back":@51,@"esc":@53,@"tab":@48,@"space":@49,@"left":@123,@"right":@124,@"down_arrow":@125,@"up_arrow":@126}[key];
 NSNumber *command=@{@"copy":@8,@"paste":@9,@"undo":@6,@"all":@0}[key];
 if(plain||command){
 for(int d=1;d>=0;d--){
 CGEventRef e=CGEventCreateKeyboardEvent(NULL,(plain?plain:command).unsignedShortValue,d);
 if(e&&command)CGEventSetFlags(e,kCGEventFlagMaskCommand);
 post(e);}
 return;
 }
 if(!strcmp(k,"scroll")){post(CGEventCreateScrollWheelEvent(NULL,kCGScrollEventUnitPixel,2,y,x));return;}
 CGEventRef current=CGEventCreate(NULL);CGPoint p=CGEventGetLocation(current);CFRelease(current);
 if(!strcmp(k,"move")){
 // Move freely across displays, but stop at the outer edges.
 CGPoint to=CGPointMake(p.x+x,p.y+y);CGDirectDisplayID d;uint32_t n=0;
 CGGetDisplaysWithPoint(to,1,&d,&n);
 if(!n){
 CGGetDisplaysWithPoint(p,1,&d,&n);CGRect r=CGDisplayBounds(n?d:CGMainDisplayID());
 to.x=MIN(CGRectGetMaxX(r)-1,MAX(r.origin.x,to.x));to.y=MIN(CGRectGetMaxY(r)-1,MAX(r.origin.y,to.y));
 }
 mouse(held?kCGEventLeftMouseDragged:kCGEventMouseMoved,to,NO,held?1:0);
 }else if(!strcmp(k,"down")||!strcmp(k,"up")){
 BOOL next=!strcmp(k,"down");if(next==held)return;held=next;
 mouse(held?kCGEventLeftMouseDown:kCGEventLeftMouseUp,p,NO,1);
 }else if(!strcmp(k,"click")||!strcmp(k,"menu")||!strcmp(k,"tap")){
 BOOL right=!strcmp(k,"menu");
 if(!strcmp(k,"tap")){
 // A tap on the preview: x and y are 0-10000 across the main display.
 CGRect r=CGDisplayBounds(CGMainDisplayID());
 p=CGPointMake(r.size.width*MIN(9999,MAX(0,x))/10000,r.size.height*MIN(9999,MAX(0,y))/10000);
 mouse(kCGEventMouseMoved,p,NO,0);
 }
 int n=clicks(p,right);
 mouse(right?kCGEventRightMouseDown:kCGEventLeftMouseDown,p,right,n);
 mouse(right?kCGEventRightMouseUp:kCGEventLeftMouseUp,p,right,n);
 }
 }
}
// Pointer position on the main display in thousandths, or -1 when it is on another display.
void cursor(int *x,int *y){
 CGEventRef e=CGEventCreate(NULL);CGPoint p=CGEventGetLocation(e);CFRelease(e);
 CGRect r=CGDisplayBounds(CGMainDisplayID());*x=*y=-1;
 if(CGRectContainsPoint(r,p)){*x=p.x*1000/r.size.width;*y=p.y*1000/r.size.height;}
}
void *capture(int *len,int width){
 @autoreleasepool{
 if(!CGPreflightScreenCaptureAccess())return NULL;
 dispatch_semaphore_t done=dispatch_semaphore_create(0);
 __block NSData *jpeg=nil;
 [SCShareableContent getShareableContentExcludingDesktopWindows:NO onScreenWindowsOnly:YES completionHandler:^(SCShareableContent *c,NSError *err){
 SCDisplay *display=nil;
 for(SCDisplay *d in c.displays)if(d.displayID==CGMainDisplayID())display=d;
 if(!display){dispatch_semaphore_signal(done);return;}
 SCContentFilter *filter=[[SCContentFilter alloc]initWithDisplay:display excludingWindows:@[]];
 SCStreamConfiguration *cfg=[SCStreamConfiguration new];cfg.width=MIN(width,display.width*2);cfg.height=cfg.width*display.height/display.width;cfg.captureResolution=SCCaptureResolutionBest;cfg.showsCursor=YES;
 [SCScreenshotManager captureImageWithFilter:filter configuration:cfg completionHandler:^(CGImageRef image,NSError *error){
 @autoreleasepool{
 if(image){NSBitmapImageRep *rep=[[NSBitmapImageRep alloc]initWithCGImage:image];
 jpeg=[[rep representationUsingType:NSBitmapImageFileTypeJPEG properties:@{NSImageCompressionFactor:@0.72}]retain];[rep release];}
 dispatch_semaphore_signal(done);}
 }];
 [filter release];[cfg release];
 }];
 dispatch_semaphore_wait(done,DISPATCH_TIME_FOREVER);dispatch_release(done);
 if(!jpeg)return NULL;
 *len=(int)jpeg.length;void *out=malloc(*len);if(out)memcpy(out,jpeg.bytes,*len);[jpeg release];return out;
 }
}
