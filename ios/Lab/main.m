#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreImage/CoreImage.h>
#if __has_include(<onnxruntime/onnxruntime.h>)
#import <onnxruntime/onnxruntime.h>
#else
#import "onnxruntime.h"
#endif
#import <QuartzCore/QuartzCore.h>
#import <math.h>


@interface Lab : UIViewController <AVCaptureVideoDataOutputSampleBufferDelegate>
@end
@implementation Lab {
    AVCaptureSession *camera;
    AVCaptureVideoPreviewLayer *preview;
    UIView *surface;
    UILabel *report;
    UISegmentedControl *mode;
    UIButton *button;
    dispatch_queue_t queue;
    ORTEnv *env;
    ORTSession *net;
    CIContext *context;
    NSMutableData *rgba,*tensor;
    NSUInteger epoch;
    BOOL running;
    double samples[30];
    int count;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor=[UIColor colorWithRed:.03 green:.09 blue:.13 alpha:1];
    queue=dispatch_queue_create("mg.analysis",DISPATCH_QUEUE_SERIAL);
    surface=[UIView new];
    UILabel *title=[UILabel new];
    title.text=@"MotoGuard 16 · 停車測試 · 無危險預警";
    title.textColor=UIColor.systemOrangeColor;
    title.adjustsFontSizeToFitWidth=YES;
    report=[UILabel new]; report.numberOfLines=5;
    report.font=[UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightMedium];
    report.text=@"後置鏡頭 · 不錄影 · 不上傳";
    report.textColor=UIColor.whiteColor;
    mode=[[UISegmentedControl alloc] initWithItems:@[@"10n CPU",@"10n ML",@"10s CPU",@"10s ML"]];
    mode.selectedSegmentIndex=0;
    mode.backgroundColor=UIColor.lightGrayColor;
    button=[UIButton buttonWithType:UIButtonTypeSystem];
    button.tintColor=UIColor.systemMintColor;
    [button setTitle:@"開始測試" forState:UIControlStateNormal];
    [button addTarget:self action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *stack=[[UIStackView alloc] initWithArrangedSubviews:@[title,mode,surface,report,button]];
    stack.axis=UILayoutConstraintAxisVertical;stack.spacing=12;
    stack.translatesAutoresizingMaskIntoConstraints=NO;
    [self.view addSubview:stack];
    UILayoutGuide *guide=self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:guide.topAnchor constant:12],
        [stack.bottomAnchor constraintEqualToAnchor:guide.bottomAnchor constant:-12],
        [stack.leadingAnchor constraintEqualToAnchor:guide.leadingAnchor constant:14],
        [stack.trailingAnchor constraintEqualToAnchor:guide.trailingAnchor constant:-14],
        [report.heightAnchor constraintEqualToConstant:108],
        [button.heightAnchor constraintEqualToConstant:48]]];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(background:) name:UIApplicationDidEnterBackgroundNotification object:nil];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];preview.frame=surface.bounds;
}
- (void)background:(NSNotification *)note { if(running)[self stop:@"已停止"]; }
- (void)stop:(NSString *)reason {
    ++epoch;running=NO;mode.enabled=YES;
    [button setTitle:@"開始測試" forState:UIControlStateNormal];
    report.text=reason;
    [preview removeFromSuperlayer];preview=nil;
    AVCaptureSession *old=camera;camera=nil;
    dispatch_async(queue,^{[old stopRunning];self->net=nil;self->env=nil;});
}
- (void)toggle {
    if(running){[self stop:@"已停止"];return;}
    running=YES;mode.enabled=NO;
    NSUInteger idRun=++epoch;
    [button setTitle:@"停止" forState:UIControlStateNormal];
    report.text=@"等候鏡頭權限";
    [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted){
        dispatch_async(dispatch_get_main_queue(),^{
            if(idRun!=self->epoch)return;
            if(!granted){[self stop:@"請在設定允許相機"];return;}
            [self begin:idRun];
        });
    }];
}
- (NSString *)loadModel:(NSInteger)index {
    NSString *name=index<2?@"yolov10n":@"yolov10s";
    BOOL core=index%2;
    NSString *path = [NSBundle.mainBundle pathForResource:name ofType:@"onnx"];
    if (!path) return @"未加入模型";
    NSError *err = nil;
    env = [[ORTEnv alloc] initWithLoggingLevel:ORTLoggingLevelWarning error:&err];
    if (!env) return err.localizedDescription ?: @"引擎錯誤";
    ORTSessionOptions *opt = [[ORTSessionOptions alloc] initWithError:&err];
    if (!opt) return err.localizedDescription ?: @"引擎錯誤";
    if (core) {
        if (!ORTIsCoreMLExecutionProviderAvailable()) return @"未提供 Core ML";
        ORTCoreMLExecutionProviderOptions *cfg = [ORTCoreMLExecutionProviderOptions new];
        if (![opt appendCoreMLExecutionProviderWithOptions:cfg error:&err]) return err.localizedDescription ?: @"引擎錯誤";
    }

    net = [[ORTSession alloc] initWithEnv:env modelPath:path sessionOptions:opt error:&err];
    if (!net) return err.localizedDescription ?: @"引擎錯誤";

    context=[CIContext contextWithOptions:@{kCIContextCacheIntermediates:@NO}];
    rgba=[NSMutableData dataWithLength:640*640*4];
    tensor=[NSMutableData dataWithLength:640*640*3*sizeof(float)];
    count=0;return nil;
}
- (void)begin:(NSUInteger)idRun {
    NSInteger index=mode.selectedSegmentIndex;
    AVCaptureSession *session=[AVCaptureSession new];camera=session;
    report.text=@"載入模型及相機…";
    dispatch_async(queue,^{
        NSString *error=[self loadModel:index];
        if(!error)error=[self configure:session];
        dispatch_async(dispatch_get_main_queue(),^{
            if(idRun!=self->epoch)return;
            if(error){[self stop:error];return;}
            self->preview=[AVCaptureVideoPreviewLayer layerWithSession:session];
            self->preview.videoGravity=AVLayerVideoGravityResizeAspect;
            self->preview.frame=self->surface.bounds;
            [self->surface.layer addSublayer:self->preview];
            self->report.text=@"等候首格";
            dispatch_async(self->queue,^{[session startRunning];});
        });
    });
}
- (NSString *)configure:(AVCaptureSession *)session {
    AVCaptureDevice *dev=[AVCaptureDevice defaultDeviceWithDeviceType:AVCaptureDeviceTypeBuiltInWideAngleCamera mediaType:AVMediaTypeVideo position:AVCaptureDevicePositionBack];
    if(!dev)return @"未能使用後置鏡頭";
    NSError *e=nil;
    AVCaptureDeviceInput *inDev=[AVCaptureDeviceInput deviceInputWithDevice:dev error:&e];
    if(!inDev||![session canAddInput:inDev])return e.localizedDescription?:@"相機錯誤";
    [session addInput:inDev];
    if([session canSetSessionPreset:AVCaptureSessionPreset1280x720])session.sessionPreset=AVCaptureSessionPreset1280x720;
    AVCaptureVideoDataOutput *output=[AVCaptureVideoDataOutput new];
    output.alwaysDiscardsLateVideoFrames=YES;
    output.videoSettings=@{(__bridge NSString *)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA)};
    [output setSampleBufferDelegate:self queue:queue];
    if(![session canAddOutput:output])return @"無法讀取影像";
    [session addOutput:output];
    AVCaptureConnection *link=[output connectionWithMediaType:AVMediaTypeVideo];
    if(link.isVideoOrientationSupported)link.videoOrientation=AVCaptureVideoOrientationPortrait;
    return nil;
}
- (void)captureOutput:(AVCaptureOutput *)output didOutputSampleBuffer:(CMSampleBufferRef)buffer fromConnection:(AVCaptureConnection *)link {
    @autoreleasepool {
        if(!net)return;
        CVPixelBufferRef pb=CMSampleBufferGetImageBuffer(buffer);
        if(!pb)return;
        double start=CACurrentMediaTime();
        CIImage *img=[CIImage imageWithCVPixelBuffer:pb];
        CGFloat ratio=640/MAX(img.extent.size.width,img.extent.size.height);
        img=[img imageByApplyingTransform:CGAffineTransformMakeScale(ratio,ratio)];
        img=[img imageByApplyingTransform:CGAffineTransformMakeTranslation(floor((640-img.extent.size.width)/2),floor((640-img.extent.size.height)/2))];
        CIImage *pad=[CIImage imageWithColor:[CIColor colorWithRed:114./255 green:114./255 blue:114./255]];
        CGColorSpaceRef cs=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        [context render:[img imageByCompositingOverImage:pad] toBitmap:rgba.mutableBytes rowBytes:2560 bounds:CGRectMake(0,0,640,640) format:kCIFormatRGBA8 colorSpace:cs];
        CGColorSpaceRelease(cs);
        const unsigned char *p=rgba.bytes;float *v=tensor.mutableBytes;
        const int N=640*640;
        for(int i=0;i<N;i++){v[i]=p[i*4]/255.f;v[N+i]=p[i*4+1]/255.f;v[2*N+i]=p[i*4+2]/255.f;}
        NSError *err=nil;
        ORTValue *x=[[ORTValue alloc] initWithTensorData:tensor elementType:ORTTensorElementDataTypeFloat shape:@[@1,@3,@640,@640] error:&err];
        NSDictionary *result=x?[net runWithInputs:@{@"images":x} outputNames:[NSSet setWithObject:@"output0"] runOptions:nil error:&err]:nil;
        ORTValue *out=result[@"output0"];
        NSData *bytes=[out tensorDataWithError:&err];
        if(bytes.length!=1800*sizeof(float)){
            NSString *msg=err.localizedDescription?:@"輸出大小錯誤";
            dispatch_async(dispatch_get_main_queue(),^{if([self->camera.outputs containsObject:output])[self stop:msg];});return;
        }
        const float *d=bytes.bytes;int vehicles=0,motos=0,people=0;
        for(int i=0;i<1800;i+=6)if(d[i+4]>=.30f){
            int c=(int)d[i+5];vehicles+=c==2||c==3||c==5||c==7;motos+=c==3;people+=c==0;
        }
        double ms=(CACurrentMediaTime()-start)*1000;
        samples[count++%30]=ms;
        int n=MIN(count,30);double sum=0,peak=0;
        for(int i=0;i<n;i++){sum+=samples[i];peak=MAX(peak,samples[i]);}
        NSString *msg=[NSString stringWithFormat:@"處理 %.0f ms · 最近 %d 格\n平均 %.0f ms · 最慢 %.0f ms\n車輛 %d（含電單車 %d）· 人 %d\n30%% 門檻 · ML 可能只加速部分運算",ms,n,sum/n,peak,vehicles,motos,people];
        dispatch_async(dispatch_get_main_queue(),^{if([self->camera.outputs containsObject:output])self->report.text=msg;});
    }
}
@end
@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController=[Lab new];[self.window makeKeyAndVisible];return YES;
}
@end
int main(int argc,char *argv[]){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(AppDelegate.class));}}
