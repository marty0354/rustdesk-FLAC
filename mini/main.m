#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>
#import <stdatomic.h>
#import <stdint.h>
#import <string.h>
#import <stdio.h>
#import <stdlib.h>
extern int32_t mini_connect(const char*,const char*,void(*)(const uint8_t*,size_t,uint32_t,uint32_t,uint32_t),void(*)(const char*,const char*));
extern void mini_close(void),mini_reject_insecure(void),mini_login(const char*),mini_2fa(const char*),mini_fps(int32_t),mini_audio(int32_t),mini_video(int32_t),mini_mouse(int32_t,int32_t,int32_t,int32_t,uint32_t),mini_key(const char*,int32_t,uint32_t);
static int selectedFPS = 15;
static BOOL audioEnabled = YES;
static atomic_bool pending = false;
static atomic_bool showVideo = true;
static uint32_t mods(NSEvent *e){ NSEventModifierFlags f=e.modifierFlags; return ((f&NSEventModifierFlagOption)?1:0)|((f&NSEventModifierFlagControl)?2:0)|((f&NSEventModifierFlagShift)?4:0)|((f&NSEventModifierFlagCommand)?8:0); }
@interface Screen : NSView
@property NSUInteger fw,fh;
@property BOOL live;
@end
@implementation Screen
-(BOOL)acceptsFirstResponder{return YES;}
-(BOOL)isFlipped{return YES;}
-(void)updateTrackingAreas{[super updateTrackingAreas];for(NSTrackingArea *a in self.trackingAreas)[self removeTrackingArea:a];[self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseMoved|NSTrackingActiveInKeyWindow|NSTrackingInVisibleRect owner:self userInfo:nil]];}
-(void)mouse:(NSEvent*)e kind:(int)k button:(int)b{if(!self.live||!self.fw||!self.fh)return;NSPoint p=[self convertPoint:e.locationInWindow fromView:nil];double s=MIN(self.bounds.size.width/self.fw,self.bounds.size.height/self.fh);if(s<=0)return;double x=(p.x-(self.bounds.size.width-self.fw*s)/2)/s,y=(p.y-(self.bounds.size.height-self.fh*s)/2)/s;if(k!=2&&(x<0||y<0||x>=self.fw||y>=self.fh))return;int xx=(int)MAX(0,MIN((double)self.fw-1,x)),yy=(int)MAX(0,MIN((double)self.fh-1,y));if(k==1)mini_mouse(0,0,xx,yy,mods(e));mini_mouse(k,b,xx,yy,mods(e));}
-(void)mouseMoved:(NSEvent*)e{[self mouse:e kind:0 button:0];}
-(void)mouseDragged:(NSEvent*)e{[self mouseMoved:e];}
-(void)rightMouseDragged:(NSEvent*)e{[self mouseMoved:e];}
-(void)mouseDown:(NSEvent*)e{[self.window makeFirstResponder:self];[self mouse:e kind:1 button:1];}
-(void)mouseUp:(NSEvent*)e{[self mouse:e kind:2 button:1];}
-(void)rightMouseDown:(NSEvent*)e{[self mouse:e kind:1 button:2];}
-(void)rightMouseUp:(NSEvent*)e{[self mouse:e kind:2 button:2];}
-(void)scrollWheel:(NSEvent*)e{if(self.live)mini_mouse(3,0,(int)e.scrollingDeltaX,(int)e.scrollingDeltaY,mods(e));}
-(void)key:(NSEvent*)e down:(BOOL)d{if(!self.live)return;NSString *key=@{@36:@"VK_RETURN",@48:@"VK_TAB",@49:@"VK_SPACE",@51:@"VK_BACK",@53:@"VK_ESCAPE",@123:@"VK_LEFT",@124:@"VK_RIGHT",@125:@"VK_DOWN",@126:@"VK_UP",@115:@"VK_HOME",@119:@"VK_END",@116:@"VK_PRIOR",@121:@"VK_NEXT",@117:@"VK_DELETE"}[@(e.keyCode)];if(!key)key=e.charactersIgnoringModifiers.lowercaseString;if(key.length)mini_key(key.UTF8String,d,mods(e));}
-(void)keyDown:(NSEvent*)e{[self key:e down:YES];}
-(void)keyUp:(NSEvent*)e{[self key:e down:NO];}
@end
static Screen *screen;
static NSTextField *status;
static NSButton *connectButton;
static void frame(const uint8_t *p,size_t n,uint32_t w,uint32_t h,uint32_t display){
 if(!atomic_load(&showVideo)||!w||!h||w>16384||h>16384||n!=(size_t)w*h*4)return;
 if(atomic_exchange(&pending,true))return;
 // libyuv ARGB is BGRA byte order on little-endian ARM64.
 CFDataRef data=CFDataCreate(kCFAllocatorDefault,p,n);
 if(!data){atomic_store(&pending,false);return;}
 dispatch_async(dispatch_get_main_queue(), ^{ @autoreleasepool {
 if(atomic_load(&showVideo)&&screen.live){CGDataProviderRef provider=CGDataProviderCreateWithCFData(data);CGColorSpaceRef cs=CGColorSpaceCreateDeviceRGB();CGImageRef image=CGImageCreate(w,h,8,32,w*4,cs,kCGBitmapByteOrder32Little|kCGImageAlphaNoneSkipFirst,provider,NULL,false,kCGRenderingIntentDefault);if(image){screen.fw=w;screen.fh=h;screen.layer.contents=(__bridge id)image;CGImageRelease(image);}CGColorSpaceRelease(cs);CGDataProviderRelease(provider);}
 CFRelease(data);atomic_store(&pending,false);
 }});
}
static void event(const char*k,const char*t){@autoreleasepool{NSString *kind=[NSString stringWithUTF8String:k]?:@"";NSString *text=[NSString stringWithUTF8String:t]?:@"";dispatch_async(dispatch_get_main_queue(),^{status.stringValue=text;if([kind isEqualToString:@"disconnected"]){screen.live=NO;screen.layer.contents=nil;screen.fw=screen.fh=0;connectButton.enabled=YES;}if([kind hasPrefix:@"insecure-connection"]){mini_reject_insecure();status.stringValue=@"Uten kryptering – avvist";}if([kind isEqualToString:@"connected"]){screen.live=YES;mini_fps(selectedFPS);mini_audio(audioEnabled);mini_video(atomic_load(&showVideo));[screen.window makeFirstResponder:screen];}if([kind containsString:@"input-password"]||[kind isEqualToString:@"input-2fa"]){BOOL two=[kind isEqualToString:@"input-2fa"];NSAlert *a=[NSAlert new];a.messageText=two?@"2FA":@"Passord";NSSecureTextField *f=[[NSSecureTextField alloc]initWithFrame:NSMakeRect(0,0,240,24)];a.accessoryView=f;[a addButtonWithTitle:@"OK"];[a addButtonWithTitle:@"Avbryt"];if([a runModal]==NSAlertFirstButtonReturn){if(two)mini_2fa(f.stringValue.UTF8String);else mini_login(f.stringValue.UTF8String);}else mini_close();}});}}
@interface Delegate : NSObject <NSApplicationDelegate>
@property BOOL smokeTest;
@property NSWindow *window;
@property NSTextField *peer;
@property NSSecureTextField *password;
@end
@implementation Delegate
-(void)applicationDidFinishLaunching:(NSNotification*)n{
 self.window=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,1000,650) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];self.window.title=@"RustDesk Mini – prototype";
 NSView *root=self.window.contentView;NSStackView *bar=[NSStackView new];bar.orientation=NSUserInterfaceLayoutOrientationHorizontal;bar.spacing=8;
 self.peer=[NSTextField textFieldWithString:@""];self.peer.placeholderString=@"RustDesk ID";[self.peer.widthAnchor constraintEqualToConstant:140].active=YES;
 self.password=[NSSecureTextField new];self.password.placeholderString=@"Passord";[self.password.widthAnchor constraintEqualToConstant:110].active=YES;
 connectButton=[NSButton buttonWithTitle:@"Koble til" target:self action:@selector(connect:)];
 NSButton *close=[NSButton buttonWithTitle:@"Koble fra" target:self action:@selector(disconnect:)];
 NSPopUpButton *fps=[NSPopUpButton new];[fps addItemsWithTitles:@[@"5 FPS",@"10 FPS",@"15 FPS",@"30 FPS",@"60 FPS"]];[fps selectItemAtIndex:2];fps.target=self;fps.action=@selector(fps:);
 NSButton *audio=[NSButton checkboxWithTitle:@"Lyd" target:self action:@selector(audio:)];audio.state=NSControlStateValueOn;
 NSButton *video=[NSButton checkboxWithTitle:@"Video" target:self action:@selector(video:)];video.state=NSControlStateValueOn;
 for(NSView *v in @[self.peer,self.password,connectButton,close,fps,audio,video])[bar addArrangedSubview:v];
 status=[NSTextField labelWithString:@"Klar"];status.lineBreakMode=NSLineBreakByTruncatingTail;
 screen=[Screen new];screen.wantsLayer=YES;screen.layer.backgroundColor=NSColor.blackColor.CGColor;screen.layer.contentsGravity=kCAGravityResizeAspect;
 for(NSView*v in @[bar,status,screen]){v.translatesAutoresizingMaskIntoConstraints=NO;[root addSubview:v];}
 [NSLayoutConstraint activateConstraints:@[[bar.topAnchor constraintEqualToAnchor:root.topAnchor constant:10],[bar.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:10],[bar.trailingAnchor constraintLessThanOrEqualToAnchor:root.trailingAnchor constant:-10],[status.topAnchor constraintEqualToAnchor:bar.bottomAnchor constant:5],[status.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor],[status.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-10],[screen.topAnchor constraintEqualToAnchor:status.bottomAnchor constant:5],[screen.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],[screen.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],[screen.bottomAnchor constraintEqualToAnchor:root.bottomAnchor]]];
 [self.window center];[self.window makeKeyAndOrderFront:nil];[NSApp activateIgnoringOtherApps:YES];
 if (self.smokeTest) {
   dispatch_async(dispatch_get_main_queue(), ^{
     BOOL visible = self.window.isVisible;
     BOOL attached = screen && screen.window == self.window;
     BOOL ready = connectButton && connectButton.enabled;
     fprintf(stderr, "Mini launch: visible=%d attached=%d ready=%d live=%d\n",
             visible, attached, ready, screen.live);
     if (!visible || !attached || !ready || screen.live) exit(2);
     [NSApp terminate:nil];
   });
 }
}
-(void)connect:(id)sender{if(mini_connect(self.peer.stringValue.UTF8String,self.password.stringValue.UTF8String,frame,event)){connectButton.enabled=NO;self.password.stringValue=@"";status.stringValue=@"Kobler til…";}else status.stringValue=@"Kunne ikke starte økten";}
-(void)disconnect:(id)sender{mini_close();screen.live=NO;screen.layer.contents=nil;status.stringValue=@"Kobler fra…";}
-(void)fps:(NSPopUpButton*)sender{int f[]={5,10,15,30,60};selectedFPS=f[sender.indexOfSelectedItem];if(screen.live)mini_fps(selectedFPS);}
-(void)audio:(NSButton*)sender{audioEnabled=sender.state==NSControlStateValueOn;if(screen.live)mini_audio(audioEnabled);}
-(void)video:(NSButton*)sender{atomic_store(&showVideo,sender.state==NSControlStateValueOn);mini_video(atomic_load(&showVideo));if(!atomic_load(&showVideo)){screen.layer.contents=nil;screen.fw=screen.fh=0;}}
-(BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication*)a{return YES;}
-(void)applicationWillTerminate:(NSNotification*)n{mini_close();}
@end
int main(int argc,const char **argv){@autoreleasepool{NSApplication *app=[NSApplication sharedApplication];[app setActivationPolicy:NSApplicationActivationPolicyRegular];__attribute__((objc_precise_lifetime)) Delegate *delegate=[Delegate new];app.delegate=delegate;
 delegate.smokeTest = argc == 2 && strcmp(argv[1],"--smoke-test")==0;
 if (delegate.smokeTest) {
   fprintf(stderr, "Starting Mini via AppKit run loop\n");
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
     fprintf(stderr, "Mini launch timed out\n");
     exit(3);
   });
 }
 [app run];}return 0;}
