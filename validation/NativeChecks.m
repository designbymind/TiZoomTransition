#import <UIKit/UIKit.h>
#import "TiZoomTransitionAppearanceObserver.h"
@interface CheckScene : UIResponder <UIWindowSceneDelegate> @end
@interface CheckApp : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) NSMutableArray *results;
@end
@implementation CheckApp
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options { return YES; }
- (UISceneConfiguration *)application:(UIApplication *)app configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
  UISceneConfiguration *configuration = [[UISceneConfiguration alloc] initWithName:@"Checks" sessionRole:session.role];
  configuration.delegateClass = CheckScene.class; return configuration;
}
- (void)check:(BOOL)passed label:(NSString *)label {
  [self.results addObject:@{@"passed":@(passed), @"label":label}];
  NSLog(@"ZOOM %@: %@", passed ? @"PASS" : @"FAIL", label);
}
- (void)later:(void (^)(void))work { dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25*NSEC_PER_SEC)), dispatch_get_main_queue(), work); }
- (void)finish {
  NSString *path = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"checks.json"];
  [[NSJSONSerialization dataWithJSONObject:self.results options:NSJSONWritingPrettyPrinted error:nil] writeToFile:path atomically:YES];
}
- (void)runChecks {
  self.results = [NSMutableArray array];
  UIViewController *root = self.window.rootViewController;
  UIView *source = [[UIView alloc] initWithFrame:CGRectMake(40,100,120,120)];
  source.backgroundColor = UIColor.systemBlueColor; [root.view addSubview:source];
  UIViewController *content = [UIViewController new];
  UINavigationController *destination = [[UINavigationController alloc] initWithRootViewController:content];
  destination.modalPresentationStyle = UIModalPresentationFullScreen;
  destination.preferredTransition = [UIViewControllerTransition zoomWithOptions:[UIZoomTransitionOptions new] sourceViewProvider:^UIView *(UIZoomTransitionSourceViewProviderContext *context) { return source; }];
  NSMutableArray *events = [NSMutableArray array];
  TiZoomTransitionAppearanceObserver *observer = [[TiZoomTransitionAppearanceObserver alloc] initWithHandler:^(UIUserInterfaceStyle style) { [events addObject:@(style)]; }];
  [destination.view addSubview:observer];
  [self check:events.count == 0 label:@"No callback before window attachment"];
  [self check:!observer.userInteractionEnabled && observer.accessibilityElementsHidden && CGRectIsEmpty(observer.frame) label:@"Observer has no touch, accessibility, or layout footprint"];
  [root presentViewController:destination animated:YES completion:^{
    [self later:^{
      [self check:root.view.window == nil label:@"Full-screen Zoom removes presenting root view"];
      [self check:events.count == 1 && [events.lastObject integerValue] == UIUserInterfaceStyleLight label:@"Initial destination light appearance delivered"];
      [observer didMoveToWindow];
      [self check:events.count == 1 label:@"Duplicate attachment samples suppressed"];
      self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
      [self later:^{
        [self check:events.count == 2 && [events.lastObject integerValue] == UIUserInterfaceStyleDark label:@"Dark appearance arrives while full-screen Zoom remains presented"];
        [self check:root.presentedViewController == destination label:@"Theme delivery requires no dismissal"];
        self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
        [self later:^{
          [self check:events.count == 3 && [events.lastObject integerValue] == UIUserInterfaceStyleLight label:@"Switch back to light arrives while presented"];
          [observer invalidate]; [observer invalidate];
          [self check:observer.superview == nil label:@"Invalidate is idempotent and removes observer"];
          NSMutableArray *replacementEvents = [NSMutableArray array];
          TiZoomTransitionAppearanceObserver *replacement = [[TiZoomTransitionAppearanceObserver alloc] initWithHandler:^(UIUserInterfaceStyle style) { [replacementEvents addObject:@(style)]; }];
          [destination.view addSubview:replacement];
          [self check:replacementEvents.count == 1 label:@"Replacement observer reports initial appearance"];
          self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
          [self later:^{
            [self check:events.count == 3 label:@"Invalidated observer cannot deliver late changes"];
            [self check:replacementEvents.count == 2 && [replacementEvents.lastObject integerValue] == UIUserInterfaceStyleDark label:@"Replacement receives next effective appearance"];
            [destination dismissViewControllerAnimated:NO completion:^{
              NSUInteger detachedCount = replacementEvents.count;
              self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
              [self later:^{
                [self check:replacementEvents.count == detachedCount label:@"Detached destination emits no events"];
                [root presentViewController:destination animated:NO completion:^{
                  [self later:^{
                    [self check:replacementEvents.count == detachedCount+1 && [replacementEvents.lastObject integerValue] == UIUserInterfaceStyleLight label:@"Reattachment catches up to current appearance"];
                    [replacement invalidate];
                    [self check:destination.modalPresentationStyle == UIModalPresentationFullScreen && destination.preferredTransition != nil label:@"Observation preserves full-screen Zoom configuration"];
                    [self finish];
                  }];
                }];
              }];
            }];
          }];
        }];
      }];
    }];
  }];
}
@end
@implementation CheckScene
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
  CheckApp *app = (CheckApp *)UIApplication.sharedApplication.delegate;
  app.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
  app.window.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
  app.window.rootViewController = [UIViewController new];
  [app.window makeKeyAndVisible];
  dispatch_async(dispatch_get_main_queue(), ^{ [app runChecks]; });
}
@end
int main(int argc, char *argv[]) { @autoreleasepool {return UIApplicationMain(argc, argv, nil, NSStringFromClass(CheckApp.class));} }
