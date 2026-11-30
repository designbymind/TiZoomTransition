#import "TiZoomTransitionWindowFlip.h"
#import "TiZoomTransitionRendering.h"
#import "TiWindowProxy.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

@interface TiZoomFlipPresentation : UIPresentationController
@property (nonatomic, strong) UIView *dimmingView;
@property (nonatomic, strong) UIBlurEffect *blurEffect;
@property (nonatomic, strong) UIVisualEffectView *blurView;
@property (nonatomic, strong) UIViewPropertyAnimator *blurAnimator;
@property (nonatomic, strong) UIView *openingCover;
@property (nonatomic, copy) void (^didPresent)(void);
@property (nonatomic, copy) void (^didDismiss)(void);
@property (nonatomic) CGFloat dimmingOpacity;
- (void)clearCover;
- (void)updateBackdrop:(CGFloat)visibility;
- (void)setRestingBackdropVisible:(BOOL)visible;
@end

@implementation TiZoomFlipPresentation

- (BOOL)shouldRemovePresentersView { return NO; }
- (CGRect)frameOfPresentedViewInContainerView { return self.containerView.bounds; }

- (void)presentationTransitionWillBegin
{
  UIView *presenter = self.presentingViewController.viewIfLoaded;
  UIWindow *window = presenter.window;
  if (!UIAccessibilityIsReduceMotionEnabled() && window != nil) {
    UIView *cover = [window snapshotViewAfterScreenUpdates:NO];
    cover.frame = window.bounds;
    cover.userInteractionEnabled = NO;
    cover.accessibilityElementsHidden = YES;
    if (cover != nil) {
      [window addSubview:cover];
      self.openingCover = cover;
    }
  }

  UIView *backdrop = [[UIView alloc] initWithFrame:self.containerView.bounds];
  backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
  backdrop.backgroundColor = UIColor.blackColor;
  backdrop.alpha = 0;
  backdrop.userInteractionEnabled = NO;
  backdrop.accessibilityElementsHidden = YES;
  [self.containerView insertSubview:backdrop atIndex:0];
  self.dimmingView = backdrop;

  if (self.blurEffect != nil) {
    UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:nil];
    blur.frame = backdrop.frame;
    blur.autoresizingMask = backdrop.autoresizingMask;
    blur.userInteractionEnabled = NO;
    blur.accessibilityElementsHidden = YES;
    [self.containerView insertSubview:blur belowSubview:backdrop];
    self.blurView = blur;
  }
}

- (void)containerViewWillLayoutSubviews
{
  [super containerViewWillLayoutSubviews];
  self.presentedView.frame = self.frameOfPresentedViewInContainerView;
}

- (void)clearCover
{
  [self.openingCover removeFromSuperview];
  self.openingCover = nil;
}

- (void)updateBackdrop:(CGFloat)visibility
{
  self.dimmingView.alpha = visibility * self.dimmingOpacity;
  UIVisualEffectView *blur = self.blurView;
  UIBlurEffect *effect = self.blurEffect;
  if (blur == nil || effect == nil) return;

  if (self.blurAnimator == nil && visibility > 0 && visibility < 1) {
    // Scrub the material itself with the same progress as the card and dimming.
    blur.effect = nil;
    UIViewPropertyAnimator *animator = [[UIViewPropertyAnimator alloc] initWithDuration:1
        curve:UIViewAnimationCurveLinear animations:^{ blur.effect = effect; }];
    [animator startAnimation];
    [animator pauseAnimation];
    self.blurAnimator = animator;
  }
  self.blurAnimator.fractionComplete = visibility;
}

- (void)setRestingBackdropVisible:(BOOL)visible
{
  self.dimmingView.alpha = visible ? self.dimmingOpacity : 0;
  if (self.blurAnimator.state == UIViewAnimatingStateActive) {
    [self.blurAnimator stopAnimation:YES];
  }
  self.blurAnimator = nil;
  self.blurView.effect = visible ? self.blurEffect : nil;
}

- (void)removeBackdrop
{
  [self setRestingBackdropVisible:NO];
  [self.blurView removeFromSuperview];
  self.blurView = nil;
  [self.dimmingView removeFromSuperview];
}

- (void)presentationTransitionDidEnd:(BOOL)completed
{
  [self clearCover];
  if (completed) {
    [self setRestingBackdropVisible:YES];
    if (self.didPresent != nil) self.didPresent();
  } else {
    [self removeBackdrop];
  }
}

- (void)dismissalTransitionDidEnd:(BOOL)completed
{
  if (completed) {
    [self removeBackdrop];
    void (^didDismiss)(void) = self.didDismiss;
    self.didDismiss = nil;
    if (didDismiss != nil) didDismiss();
  } else {
    [self setRestingBackdropVisible:YES];
  }
}

@end

@class TiZoomFlipAnimator;

@interface TiZoomTransitionWindowFlip () <UIViewControllerTransitioningDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, weak) TiWindowProxy *window;
@property (nonatomic, weak) UIViewController *destination;
@property (nonatomic, weak) id<UIViewControllerTransitioningDelegate> formerDelegate;
@property (nonatomic) UIModalPresentationStyle formerStyle;
@property (nonatomic, weak) TiZoomFlipPresentation *presentation;
@property (nonatomic, strong) UIPanGestureRecognizer *pan;
@property (nonatomic, weak) UIScrollView *touchedScroller;
@property (nonatomic, weak) UIPanGestureRecognizer *suspendedPan;
@property (nonatomic, strong) UIView *stage;
@property (nonatomic, strong) UIImageView *detailFace;
@property (nonatomic, strong) UIImageView *sourceFace;
@property (nonatomic, weak) UIView *concealedSource;
@property (nonatomic, weak) UIView *liveDetail;
@property (nonatomic) CGFloat detailAlpha;
@property (nonatomic) CGRect detailRect;
@property (nonatomic) CGRect sourceRect;
@property (nonatomic) CGFloat progress;
@property (nonatomic) CGFloat dragOrigin;
@property (nonatomic) BOOL dragging;
@property (nonatomic) BOOL transitioning;
@property (nonatomic) BOOL presented;
@property (nonatomic) BOOL detachWhenClosed;
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic) CFTimeInterval started;
@property (nonatomic) NSTimeInterval duration;
@property (nonatomic) CGFloat fromProgress;
@property (nonatomic) CGFloat toProgress;
@property (nonatomic, copy) void (^animationCompletion)(void);
- (void)animateContext:(id<UIViewControllerContextTransitioning>)context opening:(BOOL)opening;
@end

@interface TiZoomFlipAnimator : NSObject <UIViewControllerAnimatedTransitioning>
@property (nonatomic, strong) TiZoomTransitionWindowFlip *flip;
@property (nonatomic) BOOL opening;
@end

@implementation TiZoomFlipAnimator
- (NSTimeInterval)transitionDuration:(id<UIViewControllerContextTransitioning>)context { return 0.46; }
- (void)animateTransition:(id<UIViewControllerContextTransitioning>)context
{
  [self.flip animateContext:context opening:self.opening];
}
@end

@implementation TiZoomTransitionWindowFlip

- (instancetype)initWithWindow:(TiWindowProxy *)window controller:(UIViewController *)controller
{
  if ((self = [super init])) {
    _window = window;
    _destination = controller;
    _formerDelegate = controller.transitioningDelegate;
    _formerStyle = controller.modalPresentationStyle;
    controller.modalPresentationStyle = UIModalPresentationCustom;
    controller.transitioningDelegate = self;
  }
  return self;
}

- (BOOL)isPresenting
{
  return self.transitioning || self.presented || self.destination.isBeingPresented;
}

- (void)detach
{
  if (self.isPresenting) {
    self.detachWhenClosed = YES;
    self.interactiveDismiss = NO;
    return;
  }
  [self restoreController];
}

- (void)restoreController
{
  [self removePan];
  if (self.destination.transitioningDelegate == self) {
    self.destination.transitioningDelegate = self.formerDelegate;
    self.destination.modalPresentationStyle = self.formerStyle;
  }
}

- (UIPresentationController *)presentationControllerForPresentedViewController:(UIViewController *)presented
    presentingViewController:(UIViewController *)presenting sourceViewController:(UIViewController *)source
{
  TiZoomFlipPresentation *presentation = [[TiZoomFlipPresentation alloc] initWithPresentedViewController:presented
                                                                            presentingViewController:presenting];
  presentation.dimmingOpacity = self.dimmingOpacity;
  presentation.blurEffect = self.blurEffect;
  __weak TiZoomTransitionWindowFlip *weakSelf = self;
  presentation.didPresent = ^{
    weakSelf.presented = YES;
    [weakSelf attachPan];
  };
  // A cleared but still visible window must retain its delegate until the reverse transition finishes.
  presentation.didDismiss = ^{
    [self.displayLink invalidate];
    self.displayLink = nil;
    self.animationCompletion = nil;
    [self removePan];
    [self releaseStage];
    self.transitioning = NO;
    self.presented = NO;
    if (self.detachWhenClosed) [self restoreController];
  };
  self.presentation = presentation;
  return presentation;
}

- (id<UIViewControllerAnimatedTransitioning>)animationControllerForPresentedController:(UIViewController *)presented
    presentingController:(UIViewController *)presenting sourceController:(UIViewController *)source
{
  TiZoomFlipAnimator *animator = [[TiZoomFlipAnimator alloc] init];
  animator.flip = self;
  animator.opening = YES;
  return animator;
}

- (id<UIViewControllerAnimatedTransitioning>)animationControllerForDismissedController:(UIViewController *)dismissed
{
  TiZoomFlipAnimator *animator = [[TiZoomFlipAnimator alloc] init];
  animator.flip = self;
  return animator;
}

- (void)animateContext:(id<UIViewControllerContextTransitioning>)context opening:(BOOL)opening
{
  self.transitioning = YES;
  UIView *view = [context viewForKey:opening ? UITransitionContextToViewKey : UITransitionContextFromViewKey];
  if (view == nil) {
    self.transitioning = NO;
    [context completeTransition:NO];
    return;
  }
  if (!opening) {
    [self runTransition:context view:view opening:NO];
    return;
  }

  view.frame = [context finalFrameForViewController:[context viewControllerForKey:UITransitionContextToViewControllerKey]];
  [context.containerView addSubview:view];
  UIView *cover = self.presentation.openingCover;
  [cover.superview bringSubviewToFront:cover];
  if (cover != nil) {
    // Settle the navigation bar, safe area and list layout before capturing the first face.
    dispatch_async(dispatch_get_main_queue(), ^{
      [context.containerView layoutIfNeeded];
      [self runTransition:context view:view opening:YES];
    });
  } else {
    [self runTransition:context view:view opening:YES];
  }
}

- (void)runTransition:(id<UIViewControllerContextTransitioning>)context view:(UIView *)view opening:(BOOL)opening
{
  [self releaseScrollPan];
  if (opening || self.liveDetail == nil) {
    [view layoutIfNeeded];
    [self prepareStageForView:view opening:opening];
    [self update:opening ? 1 : 0];
  }
  [self.presentation clearCover];
  CGFloat target = opening ? 0 : 1;
  NSTimeInterval fullDuration = self.stage != nil ? 0.46 : 0.22;
  [self animateTo:target duration:MAX(0.08, fullDuration * fabs(target - self.progress)) completion:^{
    BOOL completed = !context.transitionWasCancelled;
    if (!opening && completed) {
      [self removePan];
      [view removeFromSuperview];
    }
    [self releaseStage];
    [self.presentation setRestingBackdropVisible:(opening == completed)];
    self.transitioning = NO;
    [context completeTransition:completed];
  }];
}

- (CGRect)visibleSourceFrameInWindow:(UIWindow *)window
{
  UIView *source = self.sourceView;
  if (window == nil || source.window != window || CGRectIsEmpty(source.bounds)) return CGRectNull;
  CGRect frame = [source convertRect:source.bounds toView:window];
  CGRect visible = CGRectIntersection(frame, window.bounds);
  for (UIView *view = source; view != nil; view = view.superview) {
    if (view.hidden || view.alpha <= 0.01) return CGRectNull;
    if (view != source && view.clipsToBounds) {
      visible = CGRectIntersection(visible, [view convertRect:view.bounds toView:window]);
    }
  }
  return CGRectIsEmpty(visible) ? CGRectNull : frame;
}

- (void)prepareStageForView:(UIView *)view opening:(BOOL)opening
{
  self.liveDetail = view;
  self.detailAlpha = view.alpha;
  UIWindow *window = view.window;
  self.sourceRect = [self visibleSourceFrameInWindow:window];
  self.detailRect = [view convertRect:view.bounds toView:window];
  if (CGRectIsNull(self.sourceRect) || CGRectIsEmpty(self.detailRect) || UIAccessibilityIsReduceMotionEnabled()) return;

  UIImage *sourceImage = TiZoomTransitionSnapshot(self.sourceView, NO);
  UIImage *detailImage = TiZoomTransitionSnapshot(view, opening && self.presentation.openingCover != nil);
  if (sourceImage == nil || detailImage == nil) return;

  UIView *stage = [[UIView alloc] initWithFrame:window.bounds];
  stage.userInteractionEnabled = NO;
  stage.accessibilityElementsHidden = YES;
  stage.layer.zPosition = MAX(self.detailRect.size.width, self.sourceRect.size.width) / 2 + 1;
  self.detailFace = [[UIImageView alloc] initWithImage:detailImage];
  self.sourceFace = [[UIImageView alloc] initWithImage:sourceImage];
  [stage addSubview:self.detailFace];
  [stage addSubview:self.sourceFace];
  [window addSubview:stage];
  self.stage = stage;
  self.concealedSource = self.sourceView;
  self.concealedSource.hidden = YES;
}

- (void)update:(CGFloat)progress
{
  self.progress = progress;
  [self.presentation updateBackdrop:1 - progress];
  if (self.stage != nil) {
    self.liveDetail.alpha = 0;
    TiZoomTransitionRenderFaces(self.detailFace, self.sourceFace, self.detailRect, self.sourceRect, progress, YES);
  } else {
    self.liveDetail.alpha = self.detailAlpha * (1 - progress);
  }
}

- (void)releaseStage
{
  self.concealedSource.hidden = NO;
  self.concealedSource = nil;
  self.liveDetail.alpha = self.detailAlpha;
  self.liveDetail = nil;
  [self.stage removeFromSuperview];
  self.stage = nil;
  self.detailFace = nil;
  self.sourceFace = nil;
}

- (void)animateTo:(CGFloat)target duration:(NSTimeInterval)duration completion:(void (^)(void))completion
{
  [self.displayLink invalidate];
  self.fromProgress = self.progress;
  self.toProgress = target;
  self.started = CACurrentMediaTime();
  self.duration = duration;
  self.animationCompletion = completion;
  self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
  [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)tick:(CADisplayLink *)link
{
  CGFloat time = MIN(1, MAX(0, (link.targetTimestamp - self.started) / self.duration));
  CGFloat eased = time * time * (3 - 2 * time);
  [self update:self.fromProgress + eased * (self.toProgress - self.fromProgress)];
  if (time >= 1) {
    [self.displayLink invalidate];
    self.displayLink = nil;
    void (^completion)(void) = self.animationCompletion;
    self.animationCompletion = nil;
    if (completion != nil) completion();
  }
}

- (void)attachPan
{
  if (self.pan != nil) return;
  UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pull:)];
  pan.delegate = self;
  pan.maximumNumberOfTouches = 1;
  pan.enabled = self.interactiveDismiss;
  [self.destination.view addGestureRecognizer:pan];
  self.pan = pan;
}

- (void)setInteractiveDismiss:(BOOL)interactiveDismiss
{
  _interactiveDismiss = interactiveDismiss;
  self.pan.enabled = interactiveDismiss;
}

- (void)removePan
{
  [self.pan.view removeGestureRecognizer:self.pan];
  self.pan = nil;
  [self releaseScrollPan];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch
{
  if (self.transitioning || self.displayLink != nil || self.destination.presentedViewController != nil
      || self.destination.transitionCoordinator != nil || self.destination.modalInPresentation) return NO;
  self.touchedScroller = nil;
  for (UIView *view = touch.view; view != nil && view != gesture.view; view = view.superview) {
    if ([view isKindOfClass:UIScrollView.class] && ((UIScrollView *)view).scrollEnabled) {
      self.touchedScroller = (UIScrollView *)view;
      break;
    }
  }
  return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other
{
  return other == self.touchedScroller.panGestureRecognizer;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture
{
  CGPoint direction = [self.pan velocityInView:self.pan.view];
  return fabs(direction.y) > fabs(direction.x) && (direction.y > 0 || self.touchedScroller != nil);
}

- (void)pull:(UIPanGestureRecognizer *)pan
{
  if (self.transitioning || self.displayLink != nil) return;
  CGFloat y = [pan translationInView:pan.view.window].y;
  CGFloat velocity = [pan velocityInView:pan.view.window].y;
  CGFloat length = MAX(180, pan.view.bounds.size.height * 0.55);

  switch (pan.state) {
    case UIGestureRecognizerStateBegan:
    case UIGestureRecognizerStateChanged: {
      UIScrollView *scroll = self.touchedScroller;
      CGFloat top = -scroll.adjustedContentInset.top;
      BOOL checksTop = self.onlyWhenScrollAtTop || (scroll != nil && scroll != self.scrollView);
      if (!self.dragging && velocity > 0 && (scroll == nil ||
          (!scroll.refreshControl.refreshing && (!checksTop || scroll.contentOffset.y <= top + self.scrollTopTolerance)))) {
        self.dragging = YES;
        self.dragOrigin = pan.state == UIGestureRecognizerStateBegan ? 0 : y;
        self.suspendedPan = scroll.panGestureRecognizer;
        self.suspendedPan.enabled = NO;
        if (checksTop) [scroll setContentOffset:CGPointMake(scroll.contentOffset.x, top) animated:NO];
        [self prepareStageForView:pan.view opening:NO];
      }
      if (self.dragging) [self update:MIN(0.97, MAX(0, (y - self.dragOrigin) / length))];
      break;
    }
    case UIGestureRecognizerStateEnded: {
      if (!self.dragging) break;
      CGFloat distance = y - self.dragOrigin;
      [self releaseScrollPan];
      TiWindowProxy *window = self.window;
      if (window != nil && (distance >= length * 0.28 || (distance > 28 && velocity > 850))) {
        self.transitioning = YES;
        [window close:@[ @{ @"animated": @YES } ]];
      } else {
        [self cancelPull];
      }
      break;
    }
    case UIGestureRecognizerStateCancelled:
    case UIGestureRecognizerStateFailed:
      if (self.dragging) {
        [self releaseScrollPan];
        [self cancelPull];
      }
      break;
    default:
      break;
  }
}

- (void)cancelPull
{
  [self animateTo:0 duration:0.2 completion:^{
    [self.presentation setRestingBackdropVisible:YES];
    [self releaseStage];
  }];
}

- (void)releaseScrollPan
{
  self.dragging = NO;
  self.touchedScroller = nil;
  self.suspendedPan.enabled = YES;
  self.suspendedPan = nil;
}

@end
