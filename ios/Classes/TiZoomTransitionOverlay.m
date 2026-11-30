#import "TiZoomTransitionOverlay.h"
#import "TiZoomTransitionRendering.h"
#import "TiUIView.h"
#import "TiViewProxy.h"
#import "TiUtils.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static CGFloat interpolate(CGFloat from, CGFloat to, CGFloat progress)
{
  return from + (to - from) * progress;
}

UIImage *TiZoomTransitionSnapshot(UIView *view, BOOL afterUpdates)
{
  if (CGRectIsEmpty(view.bounds)) {
    return nil;
  }
  [view layoutIfNeeded];
  UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:view.bounds.size];
  return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
    if (![view drawViewHierarchyInRect:(CGRect){ CGPointZero, view.bounds.size } afterScreenUpdates:afterUpdates]) {
      [view.layer renderInContext:context.CGContext];
    }
  }];
}

void TiZoomTransitionRenderFaces(UIImageView *detailFace, UIImageView *sourceFace,
    CGRect start, CGRect end, CGFloat progress, BOOL flip)
{
  CGSize size = CGSizeMake(interpolate(start.size.width, end.size.width, progress),
                           interpolate(start.size.height, end.size.height, progress));
  CGPoint center = CGPointMake(interpolate(CGRectGetMidX(start), CGRectGetMidX(end), progress),
                               interpolate(CGRectGetMidY(start), CGRectGetMidY(end), progress));

  CATransform3D rotation = CATransform3DIdentity;
  if (flip) {
    CGFloat angle = (progress < 0.5 ? -progress : 1 - progress) * M_PI;
    rotation.m34 = -1.0 / 900.0;
    rotation = CATransform3DRotate(rotation, angle, 0, 1, 0);
  }
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  for (UIImageView *face in @[ detailFace, sourceFace ]) {
    face.bounds = (CGRect){ CGPointZero, size };
    face.center = center;
    face.layer.transform = rotation;
  }
  detailFace.alpha = flip ? (progress < 0.5) : 1 - progress;
  sourceFace.alpha = flip ? (progress >= 0.5) : progress;
  [CATransaction commit];
}

typedef NS_ENUM(NSUInteger, TiOverlayState) {
  TiOverlayIdle,
  TiOverlayOpening,
  TiOverlayOpen,
  TiOverlayClosing,
  TiOverlayFinished
};

@interface TiZoomTransitionOverlay () <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIView *source;
@property (nonatomic, strong) TiViewProxy *content;
@property (nonatomic, strong) UIBlurEffect *blurEffect;
@property (nonatomic, strong) UIVisualEffectView *blurView;
@property (nonatomic, strong) UIViewPropertyAnimator *blurAnimator;
@property (nonatomic, strong) UIControl *backdrop;
@property (nonatomic, strong) UIView *card;
@property (nonatomic, strong) UIPanGestureRecognizer *pan;
@property (nonatomic, weak) UIScrollView *touchedScroller;
@property (nonatomic, weak) UIPanGestureRecognizer *suspendedScrollPan;
@property (nonatomic, strong) UIImage *sourceImage;
@property (nonatomic, strong) UIImageView *cardFace;
@property (nonatomic, strong) UIImageView *sourceFace;
@property (nonatomic, strong) CADisplayLink *displayLink;
@property (nonatomic, copy) void (^animationCompletion)(void);
@property (nonatomic, copy) NSString *deferredCloseReason;
@property (nonatomic) CGRect stageStart;
@property (nonatomic) CGRect stageEnd;
@property (nonatomic) CGFloat progress;
@property (nonatomic) CGFloat animationStart;
@property (nonatomic) CGFloat animationEnd;
@property (nonatomic) CFTimeInterval animationTime;
@property (nonatomic) CFTimeInterval animationDuration;
@property (nonatomic) CGFloat dragOrigin;
@property (nonatomic) CGFloat dimmingOpacity;
@property (nonatomic) TiOverlayState state;
@property (nonatomic) BOOL dragging;
@property (nonatomic) BOOL flip;
@property (nonatomic) BOOL animated;
@property (nonatomic) BOOL deferredCloseAnimated;
@property (nonatomic) BOOL sourceHiddenByOverlay;
@property (nonatomic) BOOL contentMounted;
@property (nonatomic) BOOL keyboardAvoidance;
@property (nonatomic) BOOL keyboardOverlaps;
@property (nonatomic) BOOL interactiveDismiss;
@end

@implementation TiZoomTransitionOverlay

- (instancetype)initWithSource:(UIView *)source content:(TiViewProxy *)content options:(NSDictionary *)options
{
  if ((self = [super initWithFrame:CGRectZero])) {
    _source = source;
    _content = content;
    _flip = [options[@"style"] isEqual:@"flip"];
    _animated = [TiUtils boolValue:options[@"animated"] def:YES];
    _keyboardAvoidance = [TiUtils boolValue:options[@"keyboardAvoidance"] def:YES];
    _interactiveDismiss = [TiUtils boolValue:options[@"interactiveDismiss"] def:YES];
    CGFloat opacity = [TiUtils floatValue:options[@"dimmingOpacity"] def:0.42];
    _dimmingOpacity = isfinite(opacity) ? MIN(1, MAX(0, opacity)) : 0.42;
    _blurEffect = TiZoomTransitionBlurEffect(options);

    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.accessibilityViewIsModal = YES;

    if (_blurEffect != nil) {
      _blurView = [[UIVisualEffectView alloc] initWithEffect:nil];
      _blurView.userInteractionEnabled = NO;
      _blurView.isAccessibilityElement = NO;
      _blurView.accessibilityElementsHidden = YES;
      [self addSubview:_blurView];
    }

    _backdrop = [[UIControl alloc] init];
    _backdrop.backgroundColor = [UIColor colorWithWhite:0 alpha:_dimmingOpacity];
    _backdrop.isAccessibilityElement = NO;
    [_backdrop addTarget:self action:@selector(onBackdropTap) forControlEvents:UIControlEventTouchUpInside];
    _backdrop.userInteractionEnabled = [TiUtils boolValue:options[@"dismissOnBackdropTap"] def:YES];
    [self addSubview:_backdrop];

    _card = [[UIView alloc] init];
    _card.backgroundColor = UIColor.secondarySystemBackgroundColor;
    _card.layer.cornerRadius = 30;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.clipsToBounds = YES;
    [self addSubview:_card];

    if (_interactiveDismiss) {
      _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(onPan:)];
      _pan.maximumNumberOfTouches = 1;
      _pan.delegate = self;
      [_card addGestureRecognizer:_pan];
    }

    if (_keyboardAvoidance) {
      // Constraints on an otherwise unused guide make keyboard movement invalidate our card layout.
      UILayoutGuide *available = [[UILayoutGuide alloc] init];
      [self addLayoutGuide:available];
      [NSLayoutConstraint activateConstraints:@[
        [available.leadingAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.leadingAnchor],
        [available.trailingAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.trailingAnchor],
        [available.topAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.topAnchor],
        [available.bottomAnchor constraintEqualToAnchor:self.keyboardLayoutGuide.topAnchor]
      ]];
    }
  }
  return self;
}

- (void)layoutSubviews
{
  [super layoutSubviews];
  self.blurView.frame = self.bounds;
  self.backdrop.frame = self.bounds;
  CGRect safe = UIEdgeInsetsInsetRect(self.bounds, self.safeAreaInsets);
  CGRect keyboard = self.keyboardLayoutGuide.layoutFrame;
  self.keyboardOverlaps = !CGRectIsEmpty(keyboard) && CGRectGetMinY(keyboard) < CGRectGetMaxY(safe) - 1;
  if (self.keyboardAvoidance && self.keyboardOverlaps) {
    safe.size.height = MAX(0, CGRectGetMinY(keyboard) - CGRectGetMinY(safe));
  }

  CGSize size = CGSizeMake(MIN(500, MAX(0, safe.size.width - 48)), MIN(520, MAX(0, safe.size.height * 0.66)));
  CGRect frame = CGRectMake(CGRectGetMidX(safe) - size.width / 2, CGRectGetMidY(safe) - size.height / 2, size.width, size.height);
  if (CGRectEqualToRect(self.card.frame, frame)) {
    return;
  }
  if (self.state == TiOverlayOpen && (self.dragging || self.displayLink != nil)) {
    [self stopAnimation];
    [self resetDrag];
    [self removeStage];
    [self applyProgress:0];
  }
  BOOL resized = !CGSizeEqualToSize(self.card.bounds.size, size);
  self.card.frame = frame;
  if (resized && self.contentMounted) {
    [self layoutContent];
  }
}

- (void)safeAreaInsetsDidChange
{
  [super safeAreaInsetsDidChange];
  [self setNeedsLayout];
}

- (void)layoutContent
{
  self.content.sandboxBounds = self.card.bounds;
  [self.content relayout];
  [self.content layoutChildren:NO];
  [self.card layoutIfNeeded];
}

- (CGRect)sourceFrameIn:(UIView *)container
{
  UIView *source = self.source;
  if (source.window == nil || source.window != container.window || CGRectIsEmpty(source.bounds)) {
    return CGRectNull;
  }
  CGRect frame = [source convertRect:source.bounds toView:container];
  CGRect visible = CGRectIntersection(frame, container.bounds);
  for (UIView *view = source; view != nil; view = view.superview) {
    if (view.alpha <= 0.01 || (view.hidden && !(view == source && self.sourceHiddenByOverlay))) {
      return CGRectNull;
    }
    if (view != source && view.clipsToBounds) {
      visible = CGRectIntersection(visible, [view convertRect:view.bounds toView:container]);
    }
  }
  return CGRectIsEmpty(visible) ? CGRectNull : frame;
}

- (UIView *)presentationHost
{
  UIWindow *window = self.source.window;
  for (UIResponder *responder = self.source; responder != nil; responder = responder.nextResponder) {
    if ([responder isKindOfClass:[UIViewController class]]) {
      UIViewController *controller = (UIViewController *)responder;
      UIView *host = controller.navigationController.viewIfLoaded ?: controller.viewIfLoaded;
      if (host.window == window) {
        return host;
      }
    }
  }
  return window;
}

- (BOOL)present
{
  UIView *host = [self presentationHost];
  if (self.state != TiOverlayIdle || host == nil || CGRectIsNull([self sourceFrameIn:host])) {
    return NO;
  }

  self.state = TiOverlayOpening;
  self.userInteractionEnabled = NO;
  if ((self.animated || self.interactiveDismiss) && !UIAccessibilityIsReduceMotionEnabled()) {
    self.sourceImage = TiZoomTransitionSnapshot(self.source, NO);
  }

  self.frame = host.bounds;
  [host addSubview:self];
  [self layoutIfNeeded];
  self.contentMounted = YES;
  [self.card addSubview:[self.content view]];
  [self.content parentWillShow];
  [self layoutContent];
  [self.content windowWillOpen];
  [self layoutContent];

  if (self.animated) {
    [self makeStageForReturnFrame:[self sourceFrameIn:self] startingAt:1];
  }
  self.source.hidden = YES;
  self.sourceHiddenByOverlay = YES;

  __weak TiZoomTransitionOverlay *weakSelf = self;
  [self applyProgress:1];
  [self animateTo:0 duration:self.animated ? (self.flip ? 0.46 : 0.34) : 0 completion:^{
    [weakSelf finishOpening];
  }];
  return YES;
}

- (void)finishOpening
{
  self.state = TiOverlayOpen;
  [self removeStage];
  [self applyProgress:0];
  self.userInteractionEnabled = YES;
  [self.content windowDidOpen];
  if (self.state != TiOverlayOpen) {
    return;
  }
  NSString *deferred = self.deferredCloseReason;
  self.deferredCloseReason = nil;
  if (deferred != nil) {
    [self dismissAnimated:self.deferredCloseAnimated reason:deferred];
  } else {
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, nil);
  }
}

- (BOOL)dismissAnimated:(BOOL)animated reason:(NSString *)reason
{
  if (self.state == TiOverlayOpening && animated) {
    self.deferredCloseReason = reason;
    self.deferredCloseAnimated = animated;
    return YES;
  }
  if (self.state == TiOverlayIdle || self.state == TiOverlayFinished) {
    return NO;
  }
  if (!animated) {
    [self finishClose:reason];
    return YES;
  }
  if (self.state != TiOverlayOpen) {
    return NO;
  }

  self.state = TiOverlayClosing;
  self.userInteractionEnabled = NO;
  [self endEditing:YES];
  CGRect target = [self sourceFrameIn:self];
  if (!self.dragging && self.displayLink == nil) {
    [self makeStageForReturnFrame:target startingAt:self.progress];
  } else if (CGRectIsNull(target)) {
    [self removeStage];
  }

  __weak TiZoomTransitionOverlay *weakSelf = self;
  NSTimeInterval wholeDuration = self.cardFace == nil ? 0.18 : (self.flip ? 0.46 : 0.34);
  NSTimeInterval remaining = wholeDuration * (1 - self.progress);
  [self animateTo:1 duration:MAX(0.08, remaining) completion:^{
    [weakSelf finishClose:reason];
  }];
  return YES;
}

- (void)finishClose:(NSString *)reason
{
  if (self.state == TiOverlayFinished) {
    return;
  }
  self.state = TiOverlayFinished;
  [self stopAnimation];
  if (self.blurAnimator.state == UIViewAnimatingStateActive) {
    [self.blurAnimator stopAnimation:YES];
  }
  self.blurAnimator = nil;
  self.blurView.effect = nil;
  [self resetDrag];
  [self endEditing:YES];
  if (self.contentMounted) {
    self.contentMounted = NO;
    [self.content windowWillClose];
    [[self.content view] removeFromSuperview];
    [self.content windowDidClose];
    [self.content parentWillHide];
  }
  self.content = nil;
  if (self.sourceHiddenByOverlay) {
    self.source.hidden = NO;
    self.sourceHiddenByOverlay = NO;
  }
  [self removeStage];
  BOOL wasAttached = self.window != nil;
  [self removeFromSuperview];
  if (wasAttached) {
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification, nil);
  }
  void (^finished)(NSString *) = self.didFinish;
  self.didFinish = nil;
  if (finished != nil) {
    finished(reason);
  }
}

- (void)didMoveToWindow
{
  [super didMoveToWindow];
  if (self.window == nil && self.state != TiOverlayIdle && self.state != TiOverlayFinished) {
    [self finishClose:@"host"];
  }
}

- (BOOL)accessibilityPerformEscape
{
  return [self dismissAnimated:YES reason:@"escape"];
}

- (void)onBackdropTap
{
  [self dismissAnimated:YES reason:@"backdrop"];
}

#pragma mark - Interactive dismissal

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch
{
  self.touchedScroller = nil;
  if (self.state != TiOverlayOpen || self.displayLink != nil || self.keyboardOverlaps) {
    return NO;
  }
  for (UIView *view = touch.view; view != nil && view != self.card; view = view.superview) {
    if ([view isKindOfClass:[UIScrollView class]] && ((UIScrollView *)view).scrollEnabled) {
      self.touchedScroller = (UIScrollView *)view;
      break;
    }
  }
  return YES;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture
{
  CGPoint velocity = [self.pan velocityInView:self];
  return self.state == TiOverlayOpen && !self.keyboardOverlaps
      && fabs(velocity.y) > fabs(velocity.x) && (velocity.y > 0 || self.touchedScroller != nil);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other
{
  return other == self.touchedScroller.panGestureRecognizer;
}

- (void)onPan:(UIPanGestureRecognizer *)pan
{
  if (self.state != TiOverlayOpen || self.displayLink != nil || self.keyboardOverlaps) {
    return;
  }
  CGFloat y = [pan translationInView:self].y;
  CGFloat velocity = [pan velocityInView:self].y;
  CGFloat length = MAX(160, self.card.bounds.size.height * 0.55);
  CGFloat distance = MAX(0, y - self.dragOrigin);
  UIScrollView *scroller = self.touchedScroller;
  CGFloat top = -scroller.adjustedContentInset.top;

  switch (pan.state) {
  case UIGestureRecognizerStateBegan:
  case UIGestureRecognizerStateChanged:
    if (!self.dragging && velocity > 0 && (scroller == nil || (!scroller.refreshControl.refreshing && scroller.contentOffset.y <= top + 1))) {
      self.dragging = YES;
      self.dragOrigin = pan.state == UIGestureRecognizerStateBegan ? 0 : y;
      if (scroller.panGestureRecognizer.enabled) {
        self.suspendedScrollPan = scroller.panGestureRecognizer;
        self.suspendedScrollPan.enabled = NO;
        [scroller setContentOffset:CGPointMake(scroller.contentOffset.x, top) animated:NO];
      }
      [self makeStageForReturnFrame:[self sourceFrameIn:self] startingAt:0];
      distance = MAX(0, y - self.dragOrigin);
    }
    if (self.dragging) {
      [self applyProgress:MIN(0.97, distance / length)];
    }
    break;
  case UIGestureRecognizerStateEnded:
    if (self.dragging && (distance >= length * 0.28 || (distance > 28 && velocity > 850))) {
      [self dismissAnimated:YES reason:@"swipe"];
    } else if (self.dragging) {
      [self cancelDrag];
    }
    break;
  case UIGestureRecognizerStateCancelled:
  case UIGestureRecognizerStateFailed:
    if (self.dragging) {
      [self cancelDrag];
    }
    break;
  default:
    break;
  }
}

- (void)cancelDrag
{
  __weak TiZoomTransitionOverlay *weakSelf = self;
  [self animateTo:0 duration:0.22 completion:^{
    [weakSelf resetDrag];
    [weakSelf removeStage];
    [weakSelf applyProgress:0];
  }];
}

- (void)resetDrag
{
  self.dragging = NO;
  self.suspendedScrollPan.enabled = YES;
  self.suspendedScrollPan = nil;
  self.touchedScroller = nil;
}

#pragma mark - Shared zoom and flip animation

- (void)makeStageForReturnFrame:(CGRect)target startingAt:(CGFloat)progress
{
  if (UIAccessibilityIsReduceMotionEnabled() || CGRectIsNull(target) || self.sourceImage == nil) {
    return;
  }
  UIImage *cardImage = TiZoomTransitionSnapshot(self.card, NO);
  if (cardImage == nil) {
    return;
  }
  self.stageStart = self.card.frame;
  self.stageEnd = target;
  self.cardFace = [[UIImageView alloc] initWithImage:cardImage];
  self.sourceFace = [[UIImageView alloc] initWithImage:self.sourceImage];
  // Set geometry and face visibility before either snapshot enters the render tree.
  [self applyProgress:progress];
  for (UIImageView *face in @[ self.cardFace, self.sourceFace ]) {
    face.isAccessibilityElement = NO;
    face.accessibilityElementsHidden = YES;
    face.layer.zPosition = MAX(self.stageStart.size.width, self.stageEnd.size.width) / 2 + 1;
    [self addSubview:face];
  }
  self.card.accessibilityElementsHidden = YES;
}

- (void)removeStage
{
  [self.cardFace removeFromSuperview];
  [self.sourceFace removeFromSuperview];
  self.cardFace = nil;
  self.sourceFace = nil;
  self.card.accessibilityElementsHidden = NO;
}

- (void)applyProgress:(CGFloat)progress
{
  self.progress = progress;
  [self updateBackdropVisibility:1 - progress];
  if (self.cardFace == nil) {
    self.card.alpha = 1 - progress;
    return;
  }
  self.card.alpha = 0;
  CGRect start = self.stageStart;
  CGRect end = self.stageEnd;
  TiZoomTransitionRenderFaces(self.cardFace, self.sourceFace, start, end, progress, self.flip);
}

- (void)updateBackdropVisibility:(CGFloat)visibility
{
  visibility = MIN(1, MAX(0, visibility));
  self.backdrop.alpha = visibility;

  UIVisualEffectView *blur = self.blurView;
  UIBlurEffect *effect = self.blurEffect;
  if (blur == nil || effect == nil) {
    return;
  }

  if (visibility <= 0 || visibility >= 1) {
    if (self.blurAnimator.state == UIViewAnimatingStateActive) {
      [self.blurAnimator stopAnimation:YES];
    }
    self.blurAnimator = nil;
    blur.effect = visibility >= 1 ? effect : nil;
    return;
  }

  if (self.blurAnimator == nil) {
    blur.effect = nil;
    UIViewPropertyAnimator *animator = [[UIViewPropertyAnimator alloc] initWithDuration:1
        curve:UIViewAnimationCurveLinear animations:^{ blur.effect = effect; }];
    [animator startAnimation];
    [animator pauseAnimation];
    self.blurAnimator = animator;
  }
  self.blurAnimator.fractionComplete = visibility;
}

- (void)animateTo:(CGFloat)end duration:(NSTimeInterval)duration completion:(void (^)(void))completion
{
  [self stopAnimation];
  if (duration <= 0 || fabs(end - self.progress) < 0.001) {
    [self applyProgress:end];
    completion();
    return;
  }
  self.animationStart = self.progress;
  self.animationEnd = end;
  self.animationTime = CACurrentMediaTime();
  self.animationDuration = duration;
  self.animationCompletion = completion;
  self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
  [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)tick:(CADisplayLink *)link
{
  CGFloat time = MIN(1, MAX(0, (link.timestamp - self.animationTime) / self.animationDuration));
  CGFloat eased = time * time * (3 - 2 * time);
  [self applyProgress:interpolate(self.animationStart, self.animationEnd, eased)];
  if (time >= 1) {
    void (^completion)(void) = self.animationCompletion;
    [self stopAnimation];
    if (completion != nil) {
      completion();
    }
  }
}

- (void)stopAnimation
{
  [self.displayLink invalidate];
  self.displayLink = nil;
  self.animationCompletion = nil;
}

@end
