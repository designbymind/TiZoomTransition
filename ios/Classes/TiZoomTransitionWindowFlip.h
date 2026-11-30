#import <UIKit/UIKit.h>

@class TiWindowProxy;

@interface TiZoomTransitionWindowFlip : NSObject
- (instancetype)initWithWindow:(TiWindowProxy *)window controller:(UIViewController *)controller;
- (void)detach;
@property (nonatomic, weak) UIView *sourceView;
@property (nonatomic, weak) UIScrollView *scrollView;
@property (nonatomic) BOOL interactiveDismiss;
@property (nonatomic) BOOL onlyWhenScrollAtTop;
@property (nonatomic) CGFloat scrollTopTolerance;
@property (nonatomic) CGFloat dimmingOpacity;
@property (nonatomic, strong) UIBlurEffect *blurEffect;
@property (nonatomic, readonly) BOOL isPresenting;
@end
