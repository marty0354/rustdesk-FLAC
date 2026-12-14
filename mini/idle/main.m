#import <string.h>
#import <stdio.h>
#import <stdlib.h>
#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>
#import <stdatomic.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>

typedef void (*Frame)(const uint8_t *,size_t,uint32_t,uint32_t,uint32_t);
typedef void (*Event)(const char *,const char *);
static int32_t (*mini_connect)(const char *,const char *,Frame,Event);
static void (*mini_close)(void),(*mini_reject_insecure)(void),(*mini_login)(const char *),
    (*mini_2fa)(const char *),(*mini_fps)(int32_t),(*mini_audio)(int32_t),(*mini_video)(int32_t),
    (*mini_mouse)(int32_t,int32_t,int32_t,int32_t,uint32_t),(*mini_key)(const char *,int32_t,uint32_t);
static void *core;
static BOOL loadCore(void) {
    if(core) return YES;
    NSString *path = [NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:@"librustdesk.dylib"];
    void *h = dlopen(path.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL);
    if(!h) return NO;
#define LOAD(f) do { f = (__typeof__(f))dlsym(h,#f); if(!f){dlclose(h);return NO;} } while(0)
    LOAD(mini_connect); LOAD(mini_close); LOAD(mini_reject_insecure); LOAD(mini_login);
    LOAD(mini_2fa); LOAD(mini_fps); LOAD(mini_audio); LOAD(mini_video); LOAD(mini_mouse); LOAD(mini_key);
#undef LOAD
    core=h;
    return YES;
}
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
-(void)updateTrackingAreas{[super updateTrackingAreas];for(NSTrackingArea *a in self.trackingAreas)[self removeTrackingArea:a];if(self.live)[self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect options:NSTrackingMouseMoved|NSTrackingActiveInKeyWindow|NSTrackingInVisibleRect owner:self userInfo:nil]];}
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
@end
static Screen *screen;
static Screen *screen;
static NSWindow *window;
static BOOL busy, stopping;
static NSString * const idleTitle = @"Mini  ·  ⌘K Koble til";
static void clearImage(void) {
    screen.fw=screen.fh=0;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    screen.layer.contents=nil;
    [CATransaction commit];
}
static void frame(const uint8_t *p,size_t n,uint32_t w,uint32_t h,uint32_t display){
    if(!p || !atomic_load(&showVideo) || !w || !h || w>16384 || h>16384 || n!=(size_t)w*h*4) return;
    if(atomic_exchange(&pending,true)) return;
    CFDataRef data=CFDataCreate(kCFAllocatorDefault,p,n);
    if(!data){atomic_store(&pending,false);return;}
    dispatch_async(dispatch_get_main_queue(), ^{ @autoreleasepool {
        if(screen.live && atomic_load(&showVideo)){
            CGDataProviderRef provider=CGDataProviderCreateWithCFData(data);
            CGColorSpaceRef cs=CGColorSpaceCreateDeviceRGB();
            CGImageRef image=(cs && provider)? CGImageCreate(w,h,8,32,w*4,cs,
                kCGBitmapByteOrder32Little|kCGImageAlphaNoneSkipFirst,provider,NULL,false,kCGRenderingIntentDefault):NULL;
            if(image){
                [CATransaction begin];
                [CATransaction setDisableActions:YES];
                screen.wantsLayer=YES;
                screen.layer.contentsGravity=kCAGravityResizeAspect;
                screen.layer.backgroundColor=NSColor.blackColor.CGColor;
                screen.fw=w;screen.fh=h;
                screen.layer.contents=(__bridge id)image;
                [CATransaction commit];
                CGImageRelease(image);
            }
            if(cs) CGColorSpaceRelease(cs);
            if(provider) CGDataProviderRelease(provider);
        }
        CFRelease(data);
        atomic_store(&pending,false);
    }});
}
static void resetWindow(void) {
    screen.live=NO;
    clearImage();
    window.contentView=[[NSView alloc] initWithFrame:window.contentView.bounds];
    screen=nil;
    window.title=idleTitle;
}
static void disconnectSession(void) {
    if(!busy || stopping) return;
    stopping=YES;
    resetWindow();
    window.title=@"Kobler fra…";
    mini_close();
}
static NSAlert *prompt(NSString *label,NSTextField *field) {
    NSAlert *a=[NSAlert new];
    a.messageText=label;
    a.accessoryView=field;
    [a addButtonWithTitle:@"OK"];
    [a addButtonWithTitle:@"Avbryt"];
    a.window.initialFirstResponder=field;
    return a;
}
static NSAlert *loginPrompt;
static void event(const char *k,const char *t){
    @autoreleasepool {
        NSString *kind=[NSString stringWithUTF8String:k]?:@"";
        NSString *text=[NSString stringWithUTF8String:t]?:@"";
        dispatch_async(dispatch_get_main_queue(), ^{
            if([kind isEqualToString:@"disconnected"]){
                if(loginPrompt && NSApp.modalWindow==loginPrompt.window) [NSApp abortModal];
                BOOL failed=!stopping && !screen.live;
                NSString *last=window.title;
                busy=stopping=NO;
                resetWindow();
                if(failed) window.title=[@"Frakoblet · ⌘K  " stringByAppendingString:last];
                return;
            }
            if(stopping || !busy) return;
            if([kind hasPrefix:@"insecure-connection"]){
                mini_reject_insecure();
                window.title=@"Ukryptert forbindelse avvist";
                return;
            }
            if([kind isEqualToString:@"connected"]){
                screen=[[Screen alloc] initWithFrame:window.contentView.bounds];
                screen.live=YES;
                window.contentView=screen;
                [window makeFirstResponder:screen];
                [screen updateTrackingAreas];
                window.title=@"Tilkoblet  ·  ⌘D Koble fra";
                mini_fps(selectedFPS);mini_audio(audioEnabled);mini_video(atomic_load(&showVideo));
                return;
            }
            BOOL two=[kind isEqualToString:@"input-2fa"];
            if([kind containsString:@"input-password"] || two){
                if(loginPrompt) return;
                NSSecureTextField *f=[[NSSecureTextField alloc] initWithFrame:NSMakeRect(0,0,290,26)];
                loginPrompt=prompt(two?@"Engangskode":@"RustDesk-passord",f);
                NSModalResponse response=[loginPrompt runModal];
                loginPrompt=nil;
                if(busy && !stopping){
                    if(response!=NSAlertFirstButtonReturn) disconnectSession();
                    else if(two) mini_2fa(f.stringValue.UTF8String);
                    else mini_login(f.stringValue.UTF8String);
                }
                f.stringValue=@"";
                return;
            }
            if(!screen.live && text.length) window.title=text;
        });
    }
}
@interface Delegate : NSObject<NSApplicationDelegate>
@end
@implementation Delegate
-(void)connect:(id)sender {
    if(busy || NSApp.modalWindow) return;
    NSTextField *idField=[[NSTextField alloc] initWithFrame:NSMakeRect(0,0,290,26)];
    NSAlert *a=prompt(@"RustDesk-ID",idField);
    if([a runModal]!=NSAlertFirstButtonReturn) return;
    NSString *peer=[idField.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if(!peer.length) return;
    if(!loadCore()){window.title=@"Kan ikke laste RustDesk-biblioteket";return;}
    busy=YES;
    window.title=@"Kobler til…";
    if(!mini_connect(peer.UTF8String,"",frame,event)){
        busy=NO;
        window.title=@"Tilkobling feilet  ·  ⌘K";
    }
}
-(void)disconnect:(id)sender { disconnectSession(); }
-(void)audio:(NSMenuItem *)item {
    audioEnabled=!audioEnabled;
    item.state=audioEnabled?NSControlStateValueOn:NSControlStateValueOff;
    if(screen.live) mini_audio(audioEnabled);
}
-(void)video:(NSMenuItem *)item {
    BOOL value=!atomic_load(&showVideo);
    atomic_store(&showVideo,value);
    item.state=value?NSControlStateValueOn:NSControlStateValueOff;
    if(screen.live) mini_video(value);
    if(!value && screen) clearImage();
}
-(void)fps:(NSMenuItem *)item {
    selectedFPS=(int)item.tag;
    for(NSMenuItem *other in item.menu.itemArray)
        if(other.tag>0) other.state=(other==item)?NSControlStateValueOn:NSControlStateValueOff;
    if(screen.live) mini_fps(selectedFPS);
}
-(void)applicationDidFinishLaunching:(NSNotification *)note {
    NSMenu *bar=[NSMenu new];
    NSMenu *appMenu=[[NSMenu alloc] initWithTitle:@"Mini"];
    [bar addItemWithTitle:@"Mini" action:NULL keyEquivalent:@""].submenu=appMenu;
    [appMenu addItemWithTitle:@"Avslutt Mini" action:@selector(terminate:) keyEquivalent:@"q"];
    NSMenu *session=[[NSMenu alloc] initWithTitle:@"Økt"];
    [bar addItemWithTitle:@"Økt" action:NULL keyEquivalent:@""].submenu=session;
    [session addItemWithTitle:@"Koble til…" action:@selector(connect:) keyEquivalent:@"k"];
    [session addItemWithTitle:@"Koble fra" action:@selector(disconnect:) keyEquivalent:@"d"];
    [session addItem:NSMenuItem.separatorItem];
    [session addItemWithTitle:@"Lyd" action:@selector(audio:) keyEquivalent:@""].state=NSControlStateValueOn;
    [session addItemWithTitle:@"Video" action:@selector(video:) keyEquivalent:@""].state=NSControlStateValueOn;
    [session addItem:NSMenuItem.separatorItem];
    for(NSNumber *fps in @[@5,@10,@15,@30,@60]){
        NSString *label=[NSString stringWithFormat:@"%@ FPS",fps];
        NSMenuItem *item=[session addItemWithTitle:label action:@selector(fps:) keyEquivalent:@""];
        item.tag=fps.integerValue;
        if(item.tag==selectedFPS) item.state=NSControlStateValueOn;
    }
    for(NSMenuItem *item in session.itemArray) if(!item.isSeparatorItem) item.target=self;
    NSApp.mainMenu=bar;
    window=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,1000,650)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable
        backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed=NO;
    window.title=idleTitle;
    window.backgroundColor=NSColor.blackColor;
    window.animationBehavior=NSWindowAnimationBehaviorNone;
    [window center];
    [window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    if([NSProcessInfo.processInfo.arguments containsObject:@"--smoke-test"]){
        dispatch_async(dispatch_get_main_queue(), ^{
            if(!window.isVisible || screen || busy || core || window.contentView.subviews.count) exit(2);
            for(uint32_t i=0;i<_dyld_image_count();i++)
                if(strstr(_dyld_get_image_name(i),"/librustdesk.dylib")) exit(3);
            if(!loadCore()) exit(4);
            fprintf(stderr,"Idle window and deferred bridge OK\n");
            [NSApp terminate:nil];
        });
    }
}
-(BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app {return YES;}
-(void)applicationWillTerminate:(NSNotification *)note { if(busy && !stopping) mini_close(); }
@end
int main(void) {
    @autoreleasepool {
        NSApplication *app=[NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        __attribute__((objc_precise_lifetime)) Delegate *delegate=[Delegate new];
        app.delegate=delegate;
        [app run];
    }
    return 0;
}
