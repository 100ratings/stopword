#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <CommonCrypto/CommonDigest.h>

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
static NSString *BlobHash(NSData *data){
 NSMutableData *blob=[NSMutableData dataWithData:[[NSString stringWithFormat:@"blob %lu",(unsigned long)data.length] dataUsingEncoding:NSUTF8StringEncoding]];
 unsigned char z=0;[blob appendBytes:&z length:1];[blob appendData:data];
 unsigned char h[CC_SHA1_DIGEST_LENGTH];CC_SHA1(blob.bytes,(CC_LONG)blob.length,h);NSMutableString *out=[NSMutableString string];for(int i=0;i<CC_SHA1_DIGEST_LENGTH;i++)[out appendFormat:@"%02x",h[i]];return out;
}
@interface StopwordController:UIViewController<WKNavigationDelegate,WKUIDelegate,WKScriptMessageHandlerWithReply>
@property(nonatomic,strong)WKWebView *web;
@property(nonatomic,strong)NSURL *root;
@property(nonatomic,strong)NSURL *bundle;
@property(nonatomic,strong)dispatch_queue_t queue;
@property(nonatomic)BOOL updating;
@property(nonatomic)BOOL loaded;
@end
@implementation StopwordController
-(UIStatusBarStyle)preferredStatusBarStyle{return UIStatusBarStyleLightContent;}
-(void)viewDidLoad{
 [super viewDidLoad];self.view.backgroundColor=UIColor.blackColor;
 self.queue=dispatch_queue_create("com.demianmax.stopword.update",DISPATCH_QUEUE_SERIAL);
 self.bundle=[NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"web" isDirectory:YES];
 NSURL *support=[NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
 self.root=[support URLByAppendingPathComponent:@"StopwordWeb/current" isDirectory:YES];
 NSFileManager *fm=NSFileManager.defaultManager;
 [fm createDirectoryAtURL:self.root.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
 NSURL *last=[self.root.URLByDeletingLastPathComponent URLByAppendingPathComponent:@"previous" isDirectory:YES];
 if(![fm fileExistsAtPath:[self.root URLByAppendingPathComponent:@"index.html"].path]){
  [fm removeItemAtURL:self.root error:nil];
  if([fm fileExistsAtPath:[last URLByAppendingPathComponent:@"index.html"].path])[fm moveItemAtURL:last toURL:self.root error:nil];
  else [fm copyItemAtURL:self.bundle toURL:self.root error:nil];
 }
 if(![fm fileExistsAtPath:[self.root URLByAppendingPathComponent:@"index.html"].path])self.root=self.bundle;
 WKWebViewConfiguration *cfg=[WKWebViewConfiguration new];cfg.allowsInlineMediaPlayback=YES;cfg.mediaTypesRequiringUserActionForPlayback=WKAudiovisualMediaTypeNone;
 [cfg.userContentController addScriptMessageHandlerWithReply:self contentWorld:WKContentWorld.pageWorld name:@"stopword"];
 self.web=[[WKWebView alloc]initWithFrame:self.view.bounds configuration:cfg];self.web.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
 self.web.navigationDelegate=self;self.web.UIDelegate=self;self.web.opaque=NO;self.web.backgroundColor=UIColor.blackColor;self.web.scrollView.backgroundColor=UIColor.blackColor;
 self.web.scrollView.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;
 self.web.scrollView.contentInset=UIEdgeInsetsZero;self.web.scrollView.scrollIndicatorInsets=UIEdgeInsetsZero;self.web.scrollView.bounces=NO;
 self.web.scrollView.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;
 [self.view addSubview:self.web];self.web.alpha=0;
 UIApplication.sharedApplication.idleTimerDisabled=YES;
}
-(void)viewDidLayoutSubviews{[super viewDidLayoutSubviews];if(!self.loaded){self.loaded=YES;[self loadLocal];}}
-(void)webView:(WKWebView*)web didFinishNavigation:(WKNavigation*)nav{self.web.alpha=1;}
-(void)loadLocal{
 WKUserContentController *c=self.web.configuration.userContentController;
 [c removeAllUserScripts];
 NSDictionary *saved=[NSUserDefaults.standardUserDefaults dictionaryForKey:StoreKey]?:@{};
 NSString *bridge=[NSString stringWithContentsOfURL:[NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"NativeBridge.js"] encoding:NSUTF8StringEncoding error:nil];
 NSString *source=[NSString stringWithFormat:@"window.__stopwordSaved=%@;\n%@",String(JSONData(saved)),bridge?:@""];
 [c addUserScript:[[WKUserScript alloc]initWithSource:source injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];
 NSURL *url=[self.root URLByAppendingPathComponent:@"index.html"];
 [self.web loadFileURL:url allowingReadAccessToURL:self.root];
}
-(void)userContentController:(WKUserContentController*)controller didReceiveScriptMessage:(WKScriptMessage*)message replyHandler:(void(^)(id,NSString*))reply{
 if(!message.frameInfo.isMainFrame||![message.body isKindOfClass:NSDictionary.class]){reply(nil,@"Invalid request");return;}
 NSDictionary *p=message.body;NSString *op=p[@"op"];
 if([op isEqual:@"save"]){if([p[@"state"] isKindOfClass:NSDictionary.class]){[NSUserDefaults.standardUserDefaults setObject:p[@"state"] forKey:StoreKey];}reply(@{},nil);return;}
 if([op isEqual:@"read"]){NSString *path=p[@"path"];if(!SafePath(path)){reply(nil,@"Invalid path");return;}
  NSData *data=[NSData dataWithContentsOfURL:[self.root URLByAppendingPathComponent:path]];if(!data){reply(nil,@"Not found");return;}
  reply(@{@"base64":[data base64EncodedStringWithOptions:0],@"mime":Mime(path)},nil);return;}
 if([op isEqual:@"version"]||[op isEqual:@"inject"]){
  NSString *url=[op isEqual:@"version"]?[NSString stringWithFormat:@"%@version.json?check=%lld",Remote,(long long)(NSDate.date.timeIntervalSince1970*1000)]:p[@"url"];
  NSURL *u=[NSURL URLWithString:url];if(![op isEqual:@"version"]&&(![u.scheme isEqual:@"https"]||![u.host isEqual:@"11z.co"]||![u.path hasPrefix:@"/_w/"]||![u.path hasSuffix:@"/selection"])){reply(nil,@"Invalid URL");return;}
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
 self.updating=YES;NSURL *current=self.root;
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
   if(all&&[v[@"version"] isEqual:version]&&[html containsString:version]&&[html containsString:@"</html>"]&&![current isEqual:self.bundle]){
    [fm removeItemAtURL:previous error:nil];
    if([fm moveItemAtURL:current toURL:previous error:nil]){
     ok=[fm moveItemAtURL:stage toURL:current error:nil];if(!ok)[fm moveItemAtURL:previous toURL:current error:nil];
    }
   }
  }
  [fm removeItemAtURL:stage error:nil];dispatch_async(dispatch_get_main_queue(),^{self.updating=NO;if(ok)[self loadLocal];else [self.web evaluateJavaScript:@"try{updateReloading=false;updateStatusKey='u_error';updateVersionUI()}catch(_){}" completionHandler:nil];});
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
