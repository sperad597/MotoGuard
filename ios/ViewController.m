/*
 MotoGuard iPhone inference benchmark • experimental, unbuilt
 Create an iOS UIKit Objective-C storyboard app named MotoBench in Xcode.
 Replace ViewController.m with this file. Podfile in the project directory:
 platform :ios, '16.0'
 target 'MotoBench' do
   pod 'onnxruntime-objc', '1.22.0'
 end
 Run pod install, then open MotoBench.xcworkspace.
 Download https://huggingface.co/onnx-community/yolov10n/resolve/main/onnx/model.onnx
 and optionally https://huggingface.co/onnx-community/yolov10s/resolve/main/onnx/model.onnx
 Rename to yolov10n.onnx and yolov10s.onnx and add to Copy Bundle Resources.
 Use Release on a stationary device. Run twice after cooling down.
 No recording or network requests. Synthetic input, excludes camera and postprocessing.
 Core ML can delegate some nodes to CPU. This does not verify ANE usage or accuracy.
*/
#import "ViewController.h"
#if __has_include(<onnxruntime/onnxruntime.h>)
#import <onnxruntime/onnxruntime.h>
#else
#import "onnxruntime.h"
#endif
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static NSString *measureModel(NSString *name, BOOL core) {
    NSString *path = [NSBundle.mainBundle pathForResource:name ofType:@"onnx"];
    if (!path) return @"未加入模型";
    NSError *err = nil;
    ORTEnv *env = [[ORTEnv alloc] initWithLoggingLevel:ORTLoggingLevelWarning error:&err];
    if (!env) return err.localizedDescription;
    ORTSessionOptions *opt = [[ORTSessionOptions alloc] initWithError:&err];
    if (!opt) return err.localizedDescription;
    if (core) {
        if (!ORTIsCoreMLExecutionProviderAvailable()) return @"未提供 Core ML";
        ORTCoreMLExecutionProviderOptions *cfg = [ORTCoreMLExecutionProviderOptions new];
        if (![opt appendCoreMLExecutionProviderWithOptions:cfg error:&err]) return err.localizedDescription;
    }
    double t = CACurrentMediaTime();
    ORTSession *session = [[ORTSession alloc] initWithEnv:env modelPath:path sessionOptions:opt error:&err];
    if (!session) return err.localizedDescription;
    double setup = CACurrentMediaTime()-t;
    NSMutableData *data = [NSMutableData dataWithLength:3*640*640*sizeof(float)];
    float *p = data.mutableBytes;
    for (int i=0;i<3*640*640;i++) p[i]=(i%256)/255.f;
    ORTValue *x = [[ORTValue alloc] initWithTensorData:data elementType:ORTTensorElementDataTypeFloat
        shape:@[@1,@3,@640,@640] error:&err];
    if (!x) return err.localizedDescription;
    NSMutableArray<NSNumber *> *times = [NSMutableArray array];
    double first=0;
    for (int i=0;i<33;i++) @autoreleasepool {
        t=CACurrentMediaTime();
        NSDictionary *result=[session runWithInputs:@{@"images":x} outputNames:[NSSet setWithObject:@"output0"] runOptions:nil error:&err];
        if (!result) return err.localizedDescription;
        ORTValue *out=result[@"output0"];
        NSData *bytes=[out tensorDataWithError:&err];
        double ms=1000*(CACurrentMediaTime()-t);
        if (bytes.length!=1800*sizeof(float)) return @"輸出大小異常";
        const float *v=bytes.bytes;
        for(int j=0;j<1800;j++) if (!isfinite(v[j])) return @"非有限輸出";
        if(i==0) first=ms;
        if(i>=3) [times addObject:@(ms)];
    }
    [times sortUsingSelector:@selector(compare:)];
    return [NSString stringWithFormat:@"建立 %.2fs · 首格 %.1fms\n中位 %.1fms · P95 %.1fms",setup,first,(times[14].doubleValue+times[15].doubleValue)/2,times[28].doubleValue];
}

@implementation ViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    UITextView *log=[[UITextView alloc] initWithFrame:CGRectInset(self.view.bounds,14,44)];
    log.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    log.editable=NO;
    log.font=[UIFont systemFontOfSize:17];
    log.text=@"MotoGuard 原生效能測試\n合成輸入 · 只測推論 · 無危險預警\n測試中…\n";
    [self.view addSubview:log];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        for(NSString *name in @[@"yolov10n",@"yolov10s"]) for(int i=0;i<2;i++) @autoreleasepool {
            NSString *r=measureModel(name,i!=0);
            NSString *line=[NSString stringWithFormat:@"\n%@ · %@\n%@\n",name,i?@"Core ML 請求":@"CPU",r?:@"失敗"];
            dispatch_async(dispatch_get_main_queue(),^{log.text=[log.text stringByAppendingString:line];});
        }
        dispatch_async(dispatch_get_main_queue(),^{log.text=[log.text stringByAppendingString:@"\n測試結束"];});
    });
}
@end