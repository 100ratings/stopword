#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import <CoreHaptics/CoreHaptics.h>
#import <CommonCrypto/CommonDigest.h>
#import <math.h>

static NSString *const StoreKey=@"stopword.web.preferences";
static NSString *const Remote=@"https://100ratings.github.io/stopword/";
static NSString *const API=@"https://api.github.com/repos/100ratings/stopword/";
static NSString *const Raw=@"https://raw.githubusercontent.com/100ratings/stopword/";
static NSData *JSONData(id obj){return [NSJSONSerialization dataWithJSONObject:obj?:@{} options:0 error:nil];}
static id JSON(NSData *data){return data?[NSJSONSerialization JSONObjectWithData:data options:0 error:nil]:nil;}
static NSString *String(NSData *data){return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];}
static NSString *Mime(NSString *p){NSDictionary *m=@{@"mp3":@"audio/mpeg",@"png":@"image/png",@"ico":@"image/x-icon",@"json":@"application/json",@"html":@"text/html",@"css":@"text/css",@"js":@"text/javascript",@"webmanifest":@"application/manifest+json"};return m[p.pathExtension.lowercaseString]?:@"application/octet-stream";}
static BOOL SafePath(NSString *s){return [s isKindOfClass:NSString.class] && s.length>0 && ![s hasPrefix:@"/"] && ![s containsString:@"\\"] && ![[s pathComponents] containsObject:@".."];}
static BOOL Asset(NSString *p){return SafePath(p)&&(([p hasPrefix:@"images/"]||[p hasPrefix:@"sounds/"]||[p hasPrefix:@"relogio/"])||([p pathComponents].count==1&&[@[@"html",@"json",@"png",@"ico",@"webmanifest",@"css",@"js",@"mp3",@"woff2",@"svg"] containsObject:p.pathExtension.lowercaseString]));}
static NSData *Fetch(NSString *s,NSTimeInterval timeout){
 NSURL *u=[NSURL URLWithString:s]; if(!u)return nil;
 NSMutableURLRequest *req=[NSMutableURLRequest requestWithURL:u cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:timeout];
 [req setValue:@"Stopword-iOS/1.0" forHTTPHeaderField:@"User-Agent"];
 __block NSData *result=nil;dispatch_semaphore_t sem=dispatch_semaphore_create(0);
 NSURLSessionDataTask *task=[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data,NSURLResponse *response,NSError *error){
   if(!error&&[(NSHTTPURLResponse*)response statusCode]==200&&data.length<24*1024*1024)result=data;
   dispatch_semaphore_signal(sem);
 }];
 [task resume];if(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,(int64_t)((timeout+1)*NSEC_PER_SEC)))){[task cancel];return nil;}return result;
}
static NSString *ReadVersion(NSURL *root){return JSON([NSData dataWithContentsOfURL:[root URLByAppendingPathComponent:@"version.json"]])[@"version"];}
static NSString *OptimizeHTML(NSString *html){
 // iOS already disables the idle timer; the web-only hidden looping video is redundant.
 return [html stringByReplacingOccurrencesOfString:@"let done=false;\n  const go=()=>{ if(done) return; done=true; NoSleep.enable(); };" withString:@"if(window.__stopwordNative)return;\n  let done=false;\n  const go=()=>{ if(done) return; done=true; NoSleep.enable(); };"];
}
static NSString *BlobHash(NSData *data){
 NSMutableData *blob=[NSMutableData dataWithData:[[NSString stringWithFormat:@"blob %lu",(unsigned long)data.length] dataUsingEncoding:NSUTF8StringEncoding]];
 unsigned char z=0;[blob appendBytes:&z length:1];[blob appendData:data];
 unsigned char h[CC_SHA1_DIGEST_LENGTH];CC_SHA1(blob.bytes,(CC_LONG)blob.length,h);NSMutableString *out=[NSMutableString string];for(int i=0;i<CC_SHA1_DIGEST_LENGTH;i++)[out appendFormat:@"%02x",h[i]];return out;
}
@interface StopwordController:UIViewController<WKNavigationDelegate,WKUIDelegate,WKScriptMessageHandlerWithReply>
@property(nonatomic,strong)WKWebView *web;
@property(nonatomic,strong)MPVolumeView *volumeView;
@property(nonatomic,strong)UIView *cover;
@property(nonatomic,strong)NSURL *root;
@property(nonatomic,strong)NSURL *bundle;
@property(nonatomic,strong)NSURL *storageRoot;
@property(nonatomic,strong)dispatch_group_t prefetchGroup;
@property(nonatomic,copy)NSString *prefetchPath;
@property(nonatomic,strong)NSData *prefetchData;
@property(nonatomic)NSTimeInterval prefetchTime;
@property(nonatomic,strong)dispatch_queue_t queue;
// Haptic work runs independently of rendering and Web Audio on one serial queue.
@property(nonatomic,strong)dispatch_queue_t hapticQueue;
@property(nonatomic,strong)CHHapticEngine *hapticEngine;
@property(nonatomic,strong)id<CHHapticPatternPlayer> hapticPlayer;
@property(nonatomic)BOOL supportsRevealHaptics;
@property(nonatomic)BOOL updating;
@property(nonatomic)BOOL ready;
@end
@implementation StopwordController
-(UIStatusBarStyle)preferredStatusBarStyle{return UIStatusBarStyleLightContent;}
-(void)viewDidLoad{
 [super viewDidLoad];self.view.backgroundColor=UIColor.blackColor;
 [self startInjectPrefetch];
 self.queue=dispatch_queue_create("com.demianmax.stopword.update",DISPATCH_QUEUE_SERIAL);
 self.hapticQueue=dispatch_queue_create("com.demianmax.stopword.haptics",DISPATCH_QUEUE_SERIAL);
 self.supportsRevealHaptics=[CHHapticEngine capabilitiesForHardware].supportsHaptics;
 if(self.supportsRevealHaptics) [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(revealAppResigning:) name:UIApplicationWillResignActiveNotification object:nil];
 self.bundle=[NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"web" isDirectory:YES];
 NSURL *support=[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
 self.storageRoot=[support URLByAppendingPathComponent:@"StopwordWeb/current" isDirectory:YES];
 self.root=self.storageRoot;
 NSFileManager *fm=NSFileManager.defaultManager;
 [fm createDirectoryAtURL:self.root.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
 NSURL *last=[self.root.URLByDeletingLastPathComponent URLByAppendingPathComponent:@"previous" isDirectory:YES];
 if(![fm fileExistsAtPath:[self.root URLByAppendingPathComponent:@"index.html"].path]){
  [fm removeItemAtURL:self.root error:nil];
  if([fm fileExistsAtPath:[last URLByAppendingPathComponent:@"index.html"].path])[fm moveItemAtURL:last toURL:self.root error:nil];
  // First launch uses the signed bundle directly, avoiding a synchronous copy of every asset.
 }
 NSString *installed=ReadVersion(self.root), *bundled=ReadVersion(self.bundle);
 if(![fm fileExistsAtPath:[self.root URLByAppendingPathComponent:@"index.html"].path]||!installed.length||!bundled.length||[installed compare:bundled options:NSNumericSearch]!=NSOrderedDescending)self.root=self.bundle;
 WKWebViewConfiguration *cfg=[WKWebViewConfiguration new];cfg.allowsInlineMediaPlayback=YES;cfg.mediaTypesRequiringUserActionForPlayback=WKAudiovisualMediaTypeNone;
 [cfg.userContentController addScriptMessageHandlerWithReply:self contentWorld:WKContentWorld.pageWorld name:@"stopword"];
 self.web=[[WKWebView alloc]initWithFrame:self.view.bounds configuration:cfg];self.web.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
 self.web.navigationDelegate=self;self.web.UIDelegate=self;self.web.opaque=NO;self.web.backgroundColor=UIColor.blackColor;self.web.scrollView.backgroundColor=UIColor.blackColor;
 self.web.scrollView.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;
 self.web.scrollView.contentInset=UIEdgeInsetsZero;self.web.scrollView.scrollIndicatorInsets=UIEdgeInsetsZero;self.web.scrollView.bounces=NO;
 self.web.scrollView.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;
 // Keep a system volume control in the native view hierarchy behind the web UI.
 // This can suppress the volume HUD on supported iOS versions; do not set system volume
 // or change the audio session. The web view covers the control, keeping the layout intact.
 self.volumeView=[[MPVolumeView alloc]initWithFrame:CGRectMake(12,12,180,40)];
 self.volumeView.showsVolumeSlider=YES;
 self.volumeView.showsRouteButton=NO;
 self.volumeView.userInteractionEnabled=NO;
 self.volumeView.accessibilityElementsHidden=YES;
 self.volumeView.backgroundColor=UIColor.clearColor;
 [self.view addSubview:self.volumeView];
 [self.view addSubview:self.web];
 self.cover=[[UIView alloc]initWithFrame:self.view.bounds];self.cover.backgroundColor=UIColor.blackColor;self.cover.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
 [self.view addSubview:self.cover];
 UIApplication.sharedApplication.idleTimerDisabled=YES;
 [self loadLocal];
}
// All methods touching the engine or player below run on hapticQueue.
-(BOOL)prepareRevealHapticEngine{
 if(!self.supportsRevealHaptics)return NO;
 NSError *error=nil;
 if(!self.hapticEngine){
  CHHapticEngine *engine=[[CHHapticEngine alloc] initAndReturnError:&error];
  if(!engine)return NO;
  engine.playsHapticsOnly=YES;
  engine.autoShutdownEnabled=YES;
  __weak typeof(self) weakSelf=self;
  __weak CHHapticEngine *weakEngine=engine;
  void (^invalidate)(void)=^{
   StopwordController *strongSelf=weakSelf;
   CHHapticEngine *oldEngine=weakEngine;
   if(!strongSelf||!oldEngine)return;
   dispatch_async(strongSelf.hapticQueue,^{
    if(strongSelf.hapticEngine==oldEngine){strongSelf.hapticPlayer=nil;strongSelf.hapticEngine=nil;}
   });
  };
  engine.stoppedHandler=^(CHHapticEngineStoppedReason reason){invalidate();};
  engine.resetHandler=^{invalidate();};
  self.hapticEngine=engine;
 }
 if(![self.hapticEngine startAndReturnError:&error]){
  self.hapticPlayer=nil;self.hapticEngine=nil;return NO;
 }
 return YES;
}
-(void)stopRevealHapticPlayer{
 if(self.hapticPlayer){[self.hapticPlayer stopAtTime:CHHapticTimeImmediate error:nil];self.hapticPlayer=nil;}
}
-(void)playRevealHapticUntil:(NSTimeInterval)deadline{
 [self stopRevealHapticPlayer];
 if(deadline<=NSProcessInfo.processInfo.systemUptime||![self prepareRevealHapticEngine])return;
 // Never extend the effect if the haptic engine took time to start.
 NSTimeInterval duration=MIN(30.0,deadline-NSProcessInfo.processInfo.systemUptime);
 if(duration<0.015)return;
 NSError *error=nil;
 CHHapticEventParameter *intensity=[[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticIntensity value:0.75f];
 CHHapticEventParameter *sharpness=[[CHHapticEventParameter alloc] initWithParameterID:CHHapticEventParameterIDHapticSharpness value:0.5f];
 CHHapticEvent *event=[[CHHapticEvent alloc] initWithEventType:CHHapticEventTypeHapticContinuous parameters:@[intensity,sharpness] relativeTime:0 duration:duration];
 CHHapticPattern *pattern=[[CHHapticPattern alloc] initWithEvents:@[event] parameters:@[] error:&error];
 if(!pattern)return;
 id<CHHapticPatternPlayer> player=[self.hapticEngine createPlayerWithPattern:pattern error:&error];
 if(player && [player startAtTime:CHHapticTimeImmediate error:&error])self.hapticPlayer=player;
}
-(void)cancelRevealHaptics{
 if(!self.hapticQueue)return;
 dispatch_async(self.hapticQueue,^{[self stopRevealHapticPlayer];});
}
-(void)revealAppResigning:(NSNotification*)notification{
 if(!self.hapticQueue)return;
 dispatch_async(self.hapticQueue,^{
  [self stopRevealHapticPlayer];
  CHHapticEngine *engine=self.hapticEngine;self.hapticEngine=nil;
  if(engine)[engine stopWithCompletionHandler:nil];
 });
}
-(void)dealloc{[[NSNotificationCenter defaultCenter] removeObserver:self];}
-(void)startInjectPrefetch{
 NSDictionary *saved=[NSUserDefaults.standardUserDefaults dictionaryForKey:StoreKey];
 NSString *raw=saved[@"stopword"]; if(![raw isKindOfClass:NSString.class])return;
 NSDictionary *settings=JSON([raw dataUsingEncoding:NSUTF8StringEncoding]);if(![settings isKindOfClass:NSDictionary.class]||![settings[@"usePreset"] boolValue])return;
 NSString *preset=[settings[@"presetWord"] isKindOfClass:NSString.class]?[settings[@"presetWord"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]:@"";
 NSString *inject=[settings[@"inject"] isKindOfClass:NSString.class]?[settings[@"inject"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]:@"";
 if(preset.length||!inject.length)return;
 NSMutableCharacterSet *allowed=[NSCharacterSet.alphanumericCharacterSet mutableCopy];[allowed addCharactersInString:@"-_.~"];
 NSString *path=[NSString stringWithFormat:@"/_w/%@/selection",[inject stringByAddingPercentEncodingWithAllowedCharacters:allowed]];
 self.prefetchPath=path;self.prefetchGroup=dispatch_group_create();
 NSString *url=[NSString stringWithFormat:@"https://11z.co%@?_=%lld",path,(long long)(NSDate.date.timeIntervalSince1970*1000)];
 dispatch_group_async(self.prefetchGroup,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
  self.prefetchData=Fetch(url,5);self.prefetchTime=NSDate.date.timeIntervalSince1970;
 });
}
-(NSDictionary*)layoutInsets{
 UIWindow *window=self.view.window;
 if(!window||self.view.bounds.size.width<=0||self.view.bounds.size.height<=0)return @{@"valid":@NO};
 UIEdgeInsets a=self.view.safeAreaInsets,b=window.safeAreaInsets;
 CGFloat top=MAX(a.top,b.top),right=MAX(a.right,b.right),bottom=MAX(a.bottom,b.bottom),left=MAX(a.left,b.left);
 // On a visible status bar the zero-inset layout is a transient pre-layout state.
 UIStatusBarManager *bar=window.windowScene.statusBarManager;
 if(top<=0&&(!bar||!bar.statusBarHidden))return @{@"valid":@NO};
 return @{@"valid":@YES,@"top":@(top),@"right":@(right),@"bottom":@(bottom),@"left":@(left)};
}
-(void)viewSafeAreaInsetsDidChange{
 [super viewSafeAreaInsetsDidChange];
 if(!self.web)return;
 NSDictionary *i=[self layoutInsets];
 if([i[@"valid"] boolValue]){
  NSString *json=String(JSONData(i));
  [self.web evaluateJavaScript:[NSString stringWithFormat:@"if(window.__stopwordSetInsets)window.__stopwordSetInsets(%@)",json] completionHandler:nil];
 }
}
-(void)webView:(WKWebView*)web didFinishNavigation:(WKNavigation*)nav{
 if(!self.ready)[web evaluateJavaScript:@"if(window.__stopwordSignalReady)window.__stopwordSignalReady();" completionHandler:nil];
}
-(void)loadLocal{
 [self cancelRevealHaptics];
 self.ready=NO;self.cover.hidden=NO;
 WKUserContentController *c=self.web.configuration.userContentController;
 [c removeAllUserScripts];
 NSDictionary *saved=[NSUserDefaults.standardUserDefaults dictionaryForKey:StoreKey]?:@{};
 NSString *bridge=[NSString stringWithContentsOfURL:[NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"NativeBridge.js"] encoding:NSUTF8StringEncoding error:nil];
 NSString *source=[NSString stringWithFormat:@"window.__stopwordSaved=%@;window.__stopwordSupportsHaptics=%@;\n%@",String(JSONData(saved)),self.supportsRevealHaptics?@"true":@"false",bridge?:@""];
 [c addUserScript:[[WKUserScript alloc]initWithSource:source injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];
 NSURL *url=[self.root URLByAppendingPathComponent:@"index.html"];
 [self.web loadFileURL:url allowingReadAccessToURL:self.root];
}
-(void)userContentController:(WKUserContentController*)controller didReceiveScriptMessage:(WKScriptMessage*)message replyHandler:(void(^)(id,NSString*))reply{
 if(!message.frameInfo.isMainFrame||![message.body isKindOfClass:NSDictionary.class]){reply(nil,@"Invalid request");return;}
 NSDictionary *p=message.body;NSString *op=p[@"op"];
 if([op isEqual:@"hapticStop"]){[self cancelRevealHaptics];reply(@{},nil);return;}
 if([op isEqual:@"hapticPrepare"]||[op isEqual:@"hapticPlay"]){
  // The remote web release may update later; only the bounded native operations are exposed.
  if(!self.supportsRevealHaptics||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive){reply(@{},nil);return;}
  if([op isEqual:@"hapticPrepare"]){dispatch_async(self.hapticQueue,^{[self prepareRevealHapticEngine];});reply(@{},nil);return;}
  NSNumber *ms=p[@"durationMs"];
  if(![ms isKindOfClass:NSNumber.class]||!isfinite(ms.doubleValue)||ms.doubleValue<=0){reply(nil,@"Invalid haptic duration");return;}
  NSTimeInterval deadline=NSProcessInfo.processInfo.systemUptime+MIN(30000.0,ms.doubleValue)/1000.0;
  dispatch_async(self.hapticQueue,^{[self playRevealHapticUntil:deadline];});
  reply(@{},nil);return;
 }
 if([op isEqual:@"insets"]){reply([self layoutInsets],nil);return;}
 if([op isEqual:@"ready"]){
  NSDictionary *actual=[self layoutInsets], *reported=p[@"insets"];
  BOOL valid=[actual[@"valid"] boolValue]&&[reported isKindOfClass:NSDictionary.class];
  if(valid)for(NSString *key in @[@"top",@"right",@"bottom",@"left"]){
   if(![reported[key] isKindOfClass:NSNumber.class]||fabs([reported[key] doubleValue]-[actual[key] doubleValue])>.25){valid=NO;break;}
  }
  if(valid){self.ready=YES;self.cover.hidden=YES;reply(@{@"accepted":@YES},nil);}
  else reply(@{@"accepted":@NO,@"insets":actual},nil);
  return;
 }
 if([op isEqual:@"save"]){if([p[@"state"] isKindOfClass:NSDictionary.class]){[NSUserDefaults.standardUserDefaults setObject:p[@"state"] forKey:StoreKey];}reply(@{},nil);return;}
 if([op isEqual:@"read"]){NSString *path=p[@"path"];if(!SafePath(path)){reply(nil,@"Invalid path");return;}
  NSURL *file=[self.root URLByAppendingPathComponent:path];
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{NSData *data=[NSData dataWithContentsOfURL:file];NSString *encoded=[data base64EncodedStringWithOptions:0];dispatch_async(dispatch_get_main_queue(),^{if(encoded)reply(@{@"base64":encoded,@"mime":Mime(path)},nil);else reply(nil,@"Not found");});});return;}
 if([op isEqual:@"version"]||[op isEqual:@"inject"]){
  NSString *url=[op isEqual:@"version"]?[NSString stringWithFormat:@"%@version.json?check=%lld",Remote,(long long)(NSDate.date.timeIntervalSince1970*1000)]:p[@"url"];
  NSURL *u=[NSURL URLWithString:url];if(![op isEqual:@"version"]&&(![u.scheme isEqual:@"https"]||![u.host isEqual:@"11z.co"]||![u.path hasPrefix:@"/_w/"]||![u.path hasSuffix:@"/selection"])){reply(nil,@"Invalid URL");return;}
  if([op isEqual:@"inject"]&&self.prefetchGroup&&[u.path isEqual:[self.prefetchPath stringByRemovingPercentEncoding]]){
   dispatch_group_t group=self.prefetchGroup;self.prefetchGroup=nil;
   dispatch_group_notify(group,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
    NSData *data=self.prefetchData; NSTimeInterval age=NSDate.date.timeIntervalSince1970-self.prefetchTime;
    if(age>1.0)data=Fetch(url,5); // never return an older persisted selection
    dispatch_async(dispatch_get_main_queue(),^{if(data&&String(data))reply(@{@"text":String(data)},nil);else reply(nil,@"Offline");});
   });return;
  }
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{NSData *data=Fetch(url,5);dispatch_async(dispatch_get_main_queue(),^{if(data&&String(data))reply(@{@"text":String(data)},nil);else reply(nil,@"Offline");});});return;
 }
 reply(nil,@"Unknown operation");
}
-(void)webView:(WKWebView*)view decidePolicyForNavigationAction:(WKNavigationAction*)action decisionHandler:(void(^)(WKNavigationActionPolicy))decision{
 NSURL *u=action.request.URL;
 if(u.isFileURL){
  NSURLComponents *parts=[NSURLComponents componentsWithURL:u resolvingAgainstBaseURL:NO];NSString *v=nil;for(NSURLQueryItem *item in parts.queryItems)if([item.name isEqual:@"v"])v=item.value;
  if(v.length && [u.path.stringByStandardizingPath isEqual:self.root.path.stringByStandardizingPath]){decision(WKNavigationActionPolicyCancel);[self stage:v];return;}
  if([u.path hasPrefix:[self.root.path stringByAppendingString:@"/"]]){decision(WKNavigationActionPolicyAllow);return;}
 }
 if([u.scheme isEqual:@"https"]||[u.scheme isEqual:@"mailto"]){if(action.navigationType==WKNavigationTypeLinkActivated||!action.targetFrame)[UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];}
 decision(WKNavigationActionPolicyCancel);
}
-(WKWebView*)webView:(WKWebView*)view createWebViewWithConfiguration:(WKWebViewConfiguration*)config forNavigationAction:(WKNavigationAction*)action windowFeatures:(WKWindowFeatures*)features{
 NSURL *u=action.request.URL;if([u.scheme isEqual:@"https"]||[u.scheme isEqual:@"mailto"])[UIApplication.sharedApplication openURL:u options:@{} completionHandler:nil];return nil;
}
-(void)stage:(NSString*)version{
 if(self.updating||![version isKindOfClass:NSString.class]||![version rangeOfString:@"^[0-9]+\\.[0-9]+\\.[0-9]+$" options:NSRegularExpressionSearch].length)return;
 self.updating=YES;NSURL *current=self.storageRoot;
 dispatch_async(self.queue,^{
  BOOL ok=NO;NSFileManager *fm=NSFileManager.defaultManager;
  NSURL *parent=current.URLByDeletingLastPathComponent;NSURL *stage=[parent URLByAppendingPathComponent:@"staging" isDirectory:YES];NSURL *previous=[parent URLByAppendingPathComponent:@"previous" isDirectory:YES];
  [fm removeItemAtURL:stage error:nil];[fm createDirectoryAtURL:stage withIntermediateDirectories:YES attributes:nil error:nil];
  NSDictionary *branch=JSON(Fetch([API stringByAppendingString:@"branches/main"],10));
  NSString *sha=branch[@"commit"][@"sha"];
  NSDictionary *tree=sha.length?JSON(Fetch([NSString stringWithFormat:@"%@git/trees/%@?recursive=1",API,sha],10)):nil;
  NSArray *entries=tree[@"tree"];
  if(sha.length&&[entries isKindOfClass:NSArray.class]&&![tree[@"truncated"] boolValue]){
   BOOL all=YES;NSUInteger total=0;
   for(NSDictionary *entry in entries){
    NSString *path=entry[@"path"];if(![entry[@"type"] isEqual:@"blob"]||!Asset(path))continue;
    NSURL *out=[stage URLByAppendingPathComponent:path];NSData *data=Fetch([NSString stringWithFormat:@"%@%@/%@",Raw,sha,[path stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet]],12);
    if(!data||data.length!=[entry[@"size"] unsignedIntegerValue]||![BlobHash(data) isEqual:entry[@"sha"]]){all=NO;break;}
    total+=data.length;if(total>40*1024*1024){all=NO;break;}
    [fm createDirectoryAtURL:out.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    if(![data writeToURL:out options:NSDataWritingAtomic error:nil]){all=NO;break;}
   }
   NSDictionary *v=JSON([NSData dataWithContentsOfURL:[stage URLByAppendingPathComponent:@"version.json"]]);
   NSString *html=String([NSData dataWithContentsOfURL:[stage URLByAppendingPathComponent:@"index.html"]]);
   if(all&&[v[@"version"] isEqual:version]&&[html containsString:version]&&[html containsString:@"</html>"]){
    // Validate the exact release before applying the native-only startup optimization.
    NSString *optimized=OptimizeHTML(html);
    if([optimized writeToURL:[stage URLByAppendingPathComponent:@"index.html"] atomically:YES encoding:NSUTF8StringEncoding error:nil]){
     [fm removeItemAtURL:previous error:nil];
     BOOL existed=[fm fileExistsAtPath:current.path];
     if(!existed||[fm moveItemAtURL:current toURL:previous error:nil]){
      ok=[fm moveItemAtURL:stage toURL:current error:nil];if(!ok&&existed)[fm moveItemAtURL:previous toURL:current error:nil];
     }
    }
   }
  }
  [fm removeItemAtURL:stage error:nil];dispatch_async(dispatch_get_main_queue(),^{self.updating=NO;if(ok){self.root=current;[self loadLocal];}else [self.web evaluateJavaScript:@"try{updateReloading=false;updateStatusKey='u_error';updateVersionUI()}catch(_){}" completionHandler:nil];});
 });
}
@end

@interface AppDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@end
@implementation AppDelegate
-(BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)opts{
 self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];self.window.backgroundColor=UIColor.blackColor;
 self.window.rootViewController=[StopwordController new];[self.window makeKeyAndVisible];return YES;
}
@end
int main(int argc,char *argv[]){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(AppDelegate.class));}}
