#import "TiZoomtransitionModule.h"
#import "TiUtils.h"
#import "TiZoomTransitionAppearanceObserver.h"
#import "TiZoomTransitionOverlay.h"
#import "TiZoomTransitionRendering.h"
#import "TiZoomTransitionWindowFlip.h"
#import "TiUIView.h"
#import "TiViewProxy.h"
#import "TiWindowProxy.h"
#import <UIKit/UIKit.h>
#import <math.h>
#import <objc/runtime.h>

static const void *kTiZoomTransitionConfigurationKey = &kTiZoomTransitionConfigurationKey;
static const void *kTiZoomTransitionScrollHandoffKey = &kTiZoomTransitionScrollHandoffKey;

UIBlurEffect *TiZoomTransitionBlurEffect(NSDictionary *options)
{
  if (![TiUtils boolValue:@"blurBackdrop" properties:options def:NO]) return nil;

  NSDictionary<NSString *, NSNumber *> *styles = @{
    @"regular" : @(UIBlurEffectStyleRegular),
    @"extra-light" : @(UIBlurEffectStyleExtraLight),
    @"light" : @(UIBlurEffectStyleLight),
    @"dark" : @(UIBlurEffectStyleDark),
    @"prominent" : @(UIBlurEffectStyleProminent),
    @"system-ultra-thin-material" : @(UIBlurEffectStyleSystemUltraThinMaterial),
    @"system-thin-material" : @(UIBlurEffectStyleSystemThinMaterial),
    @"system-material" : @(UIBlurEffectStyleSystemMaterial),
    @"system-thick-material" : @(UIBlurEffectStyleSystemThickMaterial),
    @"system-chrome-material" : @(UIBlurEffectStyleSystemChromeMaterial),
    @"ultraThin" : @(UIBlurEffectStyleSystemUltraThinMaterial),
    @"thick" : @(UIBlurEffectStyleSystemThickMaterial)
  };
  id name = options[@"blurBackdropStyle"];
  NSNumber *style = [name isKindOfClass:NSString.class] ? styles[name] : nil;
  return [UIBlurEffect effectWithStyle:style != nil ? style.integerValue : UIBlurEffectStyleSystemThinMaterial];
}

@class TiZoomTransitionScrollHandoffCoordinator;

@interface TiZoomTransitionConfiguration : NSObject

@property (nonatomic, weak) UIView *sourceView;
@property (nonatomic, weak) UIView *alignmentView;
@property (nonatomic, weak) UIScrollView *scrollView;
@property (nonatomic, weak) UIViewController *zoomedViewController;
@property (nonatomic, weak) UIView *alignmentCoordinateView;
@property (nonatomic, strong) TiZoomTransitionScrollHandoffCoordinator *scrollHandoffCoordinator;
@property (nonatomic, strong) TiZoomTransitionAppearanceObserver *appearanceObserver;
@property (nonatomic, strong) TiZoomTransitionWindowFlip *windowFlip;
@property (nonatomic, assign) CGRect cachedAlignmentRect;
@property (nonatomic, assign) BOOL hasCachedAlignmentRect;
@property (nonatomic, assign) BOOL interactiveDismissEnabled;
@property (nonatomic, assign) BOOL onlyWhenScrollAtTop;
@property (nonatomic, assign) BOOL preferDismissAtTop;
@property (nonatomic, assign) CGFloat scrollTopTolerance;

- (void)invalidateAlignmentRect;
- (BOOL)refreshAlignmentRectForZoomedView:(UIView *)zoomedView;
- (CGRect)alignmentRectForZoomedView:(UIView *)zoomedView;

@end

@implementation TiZoomTransitionConfiguration

- (void)invalidateAlignmentRect
{
  self.cachedAlignmentRect = CGRectNull;
  self.hasCachedAlignmentRect = NO;
  self.alignmentCoordinateView = nil;
}

- (BOOL)refreshAlignmentRectForZoomedView:(UIView *)zoomedView
{
  UIView *alignmentView = self.alignmentView;
  if (alignmentView == nil || zoomedView == nil) {
    return NO;
  }

  [zoomedView layoutIfNeeded];
  [alignmentView layoutIfNeeded];

  if (alignmentView != zoomedView && ![alignmentView isDescendantOfView:zoomedView]) {
    return NO;
  }

  CGRect alignmentRect = [alignmentView convertRect:alignmentView.bounds toView:zoomedView];
  if (CGRectIsNull(alignmentRect) || CGRectIsInfinite(alignmentRect) || CGRectIsEmpty(alignmentRect)) {
    return NO;
  }

  self.cachedAlignmentRect = alignmentRect;
  self.hasCachedAlignmentRect = YES;
  self.alignmentCoordinateView = zoomedView;
  return YES;
}

- (CGRect)alignmentRectForZoomedView:(UIView *)zoomedView
{
  if (zoomedView == nil) {
    return CGRectNull;
  }

  if (self.hasCachedAlignmentRect && self.alignmentCoordinateView == zoomedView) {
    return self.cachedAlignmentRect;
  }

  if ([self refreshAlignmentRectForZoomedView:zoomedView]) {
    return self.cachedAlignmentRect;
  }

  return CGRectNull;
}

@end

@interface TiZoomTransitionScrollHandoffCoordinator : NSObject <UIGestureRecognizerDelegate>

@property (nonatomic, weak) UIScrollView *scrollView;
@property (nonatomic, weak) TiZoomTransitionConfiguration *configuration;
@property (nonatomic, strong) UIPanGestureRecognizer *gestureRecognizer;

- (instancetype)initWithScrollView:(UIScrollView *)scrollView;
- (void)activateWithConfiguration:(TiZoomTransitionConfiguration *)configuration;
- (void)deactivateForConfiguration:(TiZoomTransitionConfiguration *)configuration;

@end

@implementation TiZoomTransitionScrollHandoffCoordinator

- (instancetype)initWithScrollView:(UIScrollView *)scrollView
{
  self = [super init];
  if (self != nil) {
    _scrollView = scrollView;
    _gestureRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                  action:@selector(handleGesture:)];
    _gestureRecognizer.delegate = self;
    _gestureRecognizer.cancelsTouchesInView = NO;
    _gestureRecognizer.delaysTouchesBegan = NO;
    _gestureRecognizer.maximumNumberOfTouches = 1;
    _gestureRecognizer.enabled = NO;

    [scrollView addGestureRecognizer:_gestureRecognizer];
    [scrollView.panGestureRecognizer requireGestureRecognizerToFail:_gestureRecognizer];
  }
  return self;
}

- (void)activateWithConfiguration:(TiZoomTransitionConfiguration *)configuration
{
  self.configuration = configuration;
  self.gestureRecognizer.enabled = NO;
  self.gestureRecognizer.enabled = YES;
}

- (void)deactivateForConfiguration:(TiZoomTransitionConfiguration *)configuration
{
  if (self.configuration != configuration) {
    return;
  }

  self.gestureRecognizer.enabled = NO;
  self.configuration = nil;
}

- (void)handleGesture:(UIPanGestureRecognizer *)gestureRecognizer
{
  // UIKit owns the interactive zoom. This recognizer only gives it priority
  // over the scroll view's pan at the top edge.
  (void)gestureRecognizer;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
  TiZoomTransitionConfiguration *configuration = self.configuration;
  UIScrollView *scrollView = self.scrollView;

  if (gestureRecognizer != self.gestureRecognizer
      || configuration == nil
      || scrollView == nil
      || configuration.scrollView != scrollView
      || !configuration.interactiveDismissEnabled
      || !configuration.onlyWhenScrollAtTop
      || !configuration.preferDismissAtTop) {
    return NO;
  }

  UIView *sourceView = configuration.sourceView;
  UIViewController *zoomedViewController = configuration.zoomedViewController;
  if (sourceView == nil
      || zoomedViewController == nil
      || zoomedViewController.view.window == nil) {
    return NO;
  }

  if (scrollView.refreshControl.isRefreshing) {
    return NO;
  }

  CGFloat topOffset = -scrollView.adjustedContentInset.top;
  BOOL isAtTop = scrollView.contentOffset.y
      <= topOffset + configuration.scrollTopTolerance;
  if (!isAtTop) {
    return NO;
  }

  UIPanGestureRecognizer *panGestureRecognizer = (UIPanGestureRecognizer *)gestureRecognizer;
  CGPoint velocity = [panGestureRecognizer velocityInView:scrollView];
  CGPoint translation = [panGestureRecognizer translationInView:scrollView];
  CGPoint direction = fabs(velocity.x) + fabs(velocity.y) > 0.0 ? velocity : translation;

  return direction.y > 0.0 && fabs(direction.y) >= fabs(direction.x) * 0.5;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer
{
  return gestureRecognizer == self.gestureRecognizer
      || otherGestureRecognizer == self.gestureRecognizer;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer
{
  if (gestureRecognizer != self.gestureRecognizer) {
    return NO;
  }

  UIView *otherView = otherGestureRecognizer.view;
  if (![otherView isKindOfClass:[UIScrollView class]]) {
    return NO;
  }

  UIScrollView *otherScrollView = (UIScrollView *)otherView;
  if (otherScrollView.panGestureRecognizer != otherGestureRecognizer) {
    return NO;
  }

  UIScrollView *scrollView = self.scrollView;
  return scrollView != nil
      && (otherScrollView == scrollView || [otherScrollView isDescendantOfView:scrollView]);
}

@end

@interface TiZoomtransitionModule ()

@property (nonatomic, strong) TiZoomTransitionOverlay *activeOverlay;

- (UIViewController *)controllerFromObject:(id)object;
- (UIView *)viewFromObject:(id)object;
- (UIScrollView *)scrollViewFromView:(UIView *)view;
- (void)configureScrollHandoff:(TiZoomTransitionConfiguration *)configuration;
- (void)applyConfiguration:(TiZoomTransitionConfiguration *)configuration
              toController:(UIViewController *)controller;

@end

@implementation TiZoomtransitionModule

#pragma mark - Titanium module plumbing

- (NSString *)moduleGUID
{
  return @"7d3d3eb6-eb49-4754-b795-5dd6049f1006";
}

- (NSString *)moduleId
{
  return @"ti.zoomtransition";
}

#pragma mark - Public API

- (NSNumber *)presentOverlay:(id)args
{
  ENSURE_ARG_COUNT(args, 1);
  NSDictionary *options = [args firstObject];
  ENSURE_TYPE(options, NSDictionary);
  id source = options[@"sourceView"];
  id content = options[@"contentView"];
  id style = options[@"style"] ?: @"zoom";
  if (![source isKindOfClass:[TiViewProxy class]] || ![content isKindOfClass:[TiViewProxy class]]
      || [content isKindOfClass:[TiWindowProxy class]]
      || (![style isEqual:@"zoom"] && ![style isEqual:@"flip"])) {
    return @NO;
  }
  __block BOOL presented = NO;
  TiThreadPerformOnMainThread(^{
    TiViewProxy *detail = content;
    if (self.activeOverlay != nil || detail.parent != nil || ![source viewAttached]
        || ([detail viewAttached] && [detail view].superview != nil)) {
      return;
    }
    for (TiViewProxy *ancestor = source; ancestor != nil; ancestor = ancestor.parent) {
      if (ancestor == detail) {
        return;
      }
    }

    TiZoomTransitionOverlay *overlay = [[TiZoomTransitionOverlay alloc] initWithSource:[source view] content:detail options:options];
    self.activeOverlay = overlay;
    __weak TiZoomtransitionModule *weakSelf = self;
    overlay.didFinish = ^(NSString *reason) {
      weakSelf.activeOverlay = nil;
      [weakSelf fireEvent:@"overlayclose" withObject:@{ @"reason" : reason }];
    };
    presented = [overlay present];
    if (!presented) {
      self.activeOverlay = nil;
    }
  }, YES);
  return @(presented);
}

- (NSNumber *)dismissOverlay:(id)args
{
  id options = [args firstObject];
  BOOL animated = [options isKindOfClass:[NSDictionary class]] ? [TiUtils boolValue:options[@"animated"] def:YES] : YES;
  __block BOOL dismissed = NO;
  TiThreadPerformOnMainThread(^{
    dismissed = [self.activeOverlay dismissAnimated:animated reason:@"programmatic"];
  }, YES);
  return @(dismissed);
}

- (NSNumber *)isSupported:(id)unused
{
  if (@available(iOS 18.0, *)) {
    return NUMBOOL(YES);
  }
  return NUMBOOL(NO);
}

- (void)prepareWindow:(id)args
{
  ENSURE_UI_THREAD(prepareWindow, args);
  ENSURE_ARG_COUNT(args, 2);

  id windowObject = [args objectAtIndex:0];
  NSDictionary *options = [args objectAtIndex:1];
  ENSURE_TYPE(options, NSDictionary);

  if (@available(iOS 18.0, *)) {
    id sourceObject = [options objectForKey:@"sourceView"];
    if (sourceObject == nil || sourceObject == [NSNull null]) {
      [self throwException:@"invalid_source_view"
                 subreason:@"prepareWindow requires options.sourceView"
                  location:CODELOCATION];
      return;
    }

    UIViewController *controller = [self controllerFromObject:windowObject];
    UIView *sourceView = [self viewFromObject:sourceObject];

    if (controller == nil) {
      [self throwException:@"invalid_window"
                 subreason:@"Unable to resolve the destination Window's native UIViewController"
                  location:CODELOCATION];
      return;
    }

    if (sourceView == nil) {
      [self throwException:@"invalid_source_view"
                 subreason:@"Unable to resolve options.sourceView to a native UIView"
                  location:CODELOCATION];
      return;
    }

    BOOL flip = [options[@"style"] isEqual:@"flip"];
    if (flip && (![windowObject isKindOfClass:TiWindowProxy.class] || [(TiWindowProxy *)windowObject windowHasOpened])) {
      [self throwException:@"invalid_window"
                 subreason:@"Prepare the flip before opening a modal Window or NavigationWindow"
                  location:CODELOCATION];
      return;
    }

    UIScrollView *scrollView = nil;
    id scrollObject = [options objectForKey:@"scrollView"];
    if (scrollObject != nil && scrollObject != [NSNull null]) {
      scrollView = [self scrollViewFromView:[self viewFromObject:scrollObject]];
      if (scrollView == nil) {
        [self throwException:@"invalid_scroll_view"
                   subreason:@"options.scrollView must resolve to a Ti.UI.ScrollView, TableView, or ListView"
                    location:CODELOCATION];
        return;
      }
    }

    UIView *alignmentView = nil;
    id alignmentObject = [options objectForKey:@"alignmentView"];
    if (alignmentObject != nil && alignmentObject != [NSNull null]) {
      alignmentView = [self viewFromObject:alignmentObject];
      if (alignmentView == nil) {
        [self throwException:@"invalid_alignment_view"
                   subreason:@"Unable to resolve options.alignmentView to a native UIView"
                    location:CODELOCATION];
        return;
      }
    }

    TiZoomTransitionConfiguration *configuration = [TiZoomTransitionConfiguration new];
    configuration.sourceView = sourceView;
    configuration.alignmentView = alignmentView;
    [configuration invalidateAlignmentRect];
    configuration.scrollView = scrollView;
    configuration.zoomedViewController = controller;
    configuration.interactiveDismissEnabled = [TiUtils boolValue:@"interactiveDismiss"
                                                       properties:options
                                                              def:YES];
    configuration.onlyWhenScrollAtTop = [TiUtils boolValue:@"onlyWhenScrollAtTop"
                                                    properties:options
                                                           def:YES];
    configuration.preferDismissAtTop = [TiUtils boolValue:@"preferDismissAtTop"
                                                   properties:options
                                                          def:YES];
    configuration.scrollTopTolerance = MAX(0.0,
        [TiUtils floatValue:@"scrollTopTolerance" properties:options def:1.0]);

    TiZoomTransitionConfiguration *previousConfiguration = objc_getAssociatedObject(
        controller,
        kTiZoomTransitionConfigurationKey);
    if (previousConfiguration.windowFlip.isPresenting) {
      [self throwException:@"window_already_presented"
                 subreason:@"Close the flip window before preparing it again"
                  location:CODELOCATION];
      return;
    }
    [previousConfiguration.windowFlip detach];
    [previousConfiguration.scrollHandoffCoordinator deactivateForConfiguration:previousConfiguration];
    [previousConfiguration.appearanceObserver invalidate];

    if (flip) {
      controller.preferredTransition = nil;
      TiZoomTransitionWindowFlip *transition = [[TiZoomTransitionWindowFlip alloc] initWithWindow:windowObject
                                                                                     controller:controller];
      transition.sourceView = sourceView;
      transition.scrollView = scrollView;
      transition.interactiveDismiss = configuration.interactiveDismissEnabled;
      transition.onlyWhenScrollAtTop = configuration.onlyWhenScrollAtTop;
      transition.scrollTopTolerance = configuration.scrollTopTolerance;
      CGFloat opacity = [TiUtils floatValue:@"dimmingOpacity" properties:options def:0];
      transition.dimmingOpacity = isfinite(opacity) ? MIN(1, MAX(0, opacity)) : 0;
      transition.blurEffect = TiZoomTransitionBlurEffect(options);
      configuration.windowFlip = transition;
    } else if ([TiUtils boolValue:@"fullScreen" properties:options def:NO]) {
      controller.modalPresentationStyle = UIModalPresentationFullScreen;
    }

    objc_setAssociatedObject(controller,
        kTiZoomTransitionConfigurationKey,
        configuration,
        OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    if (!flip) {
      [self applyConfiguration:configuration toController:controller];
      [self configureScrollHandoff:configuration];
    }

    if ([TiUtils boolValue:@"observeAppearance" properties:options def:NO]) {
      if (![windowObject isKindOfClass:TiProxy.class]) {
        [self throwException:@"invalid_window" subreason:@"observeAppearance requires a Titanium Window or NavigationWindow proxy" location:CODELOCATION];
        return;
      }
      __weak TiProxy *weakWindow = windowObject;
      TiZoomTransitionAppearanceObserver *observer = [[TiZoomTransitionAppearanceObserver alloc]
          initWithHandler:^(UIUserInterfaceStyle style) {
            TiProxy *window = weakWindow;
            if ([window _hasListeners:@"appearancechange"]) {
              [window fireEvent:@"appearancechange" withObject:@{
                @"value": @(style),
                @"theme": style == UIUserInterfaceStyleLight ? @"light" : @"dark"
              }];
            }
          }];
      configuration.appearanceObserver = observer;
      [controller.view addSubview:observer];
    }
  }
}

- (void)clearWindow:(id)args
{
  ENSURE_UI_THREAD(clearWindow, args);
  ENSURE_SINGLE_ARG(args, NSObject);

  UIViewController *controller = [self controllerFromObject:args];
  if (controller == nil) {
    return;
  }

  TiZoomTransitionConfiguration *configuration = objc_getAssociatedObject(
      controller,
      kTiZoomTransitionConfigurationKey);
  [configuration.scrollHandoffCoordinator deactivateForConfiguration:configuration];
  [configuration.appearanceObserver invalidate];
  [configuration.windowFlip detach];

  objc_setAssociatedObject(controller,
      kTiZoomTransitionConfigurationKey,
      nil,
      OBJC_ASSOCIATION_RETAIN_NONATOMIC);

  if (@available(iOS 18.0, *)) {
    controller.preferredTransition = nil;
  }
}

- (void)setSourceView:(id)args
{
  ENSURE_UI_THREAD(setSourceView, args);
  ENSURE_ARG_COUNT(args, 2);

  UIViewController *controller = [self controllerFromObject:[args objectAtIndex:0]];
  UIView *sourceView = [self viewFromObject:[args objectAtIndex:1]];
  TiZoomTransitionConfiguration *configuration = controller == nil
      ? nil
      : objc_getAssociatedObject(controller, kTiZoomTransitionConfigurationKey);

  if (configuration == nil) {
    [self throwException:@"window_not_prepared"
               subreason:@"Call prepareWindow before setSourceView"
                location:CODELOCATION];
    return;
  }

  if (sourceView == nil) {
    [self throwException:@"invalid_source_view"
               subreason:@"Unable to resolve the supplied source view to a native UIView"
                location:CODELOCATION];
    return;
  }

  configuration.sourceView = sourceView;
  configuration.windowFlip.sourceView = sourceView;
}

- (void)setAlignmentView:(id)args
{
  ENSURE_UI_THREAD(setAlignmentView, args);
  ENSURE_ARG_COUNT(args, 2);

  UIViewController *controller = [self controllerFromObject:[args objectAtIndex:0]];
  UIView *alignmentView = [self viewFromObject:[args objectAtIndex:1]];
  TiZoomTransitionConfiguration *configuration = controller == nil
      ? nil
      : objc_getAssociatedObject(controller, kTiZoomTransitionConfigurationKey);

  if (configuration == nil) {
    [self throwException:@"window_not_prepared"
               subreason:@"Call prepareWindow before setAlignmentView"
                location:CODELOCATION];
    return;
  }

  if (alignmentView == nil) {
    [self throwException:@"invalid_alignment_view"
               subreason:@"Unable to resolve the supplied alignment view to a native UIView"
                location:CODELOCATION];
    return;
  }

  BOOL needsUpdatedTransition = configuration.alignmentView == nil;
  configuration.alignmentView = alignmentView;
  [configuration invalidateAlignmentRect];
  [configuration refreshAlignmentRectForZoomedView:controller.view];

  if (needsUpdatedTransition && configuration.windowFlip == nil) {
    [self applyConfiguration:configuration toController:controller];
  }
}

- (void)setInteractiveDismiss:(id)args
{
  ENSURE_UI_THREAD(setInteractiveDismiss, args);
  ENSURE_ARG_COUNT(args, 2);

  UIViewController *controller = [self controllerFromObject:[args objectAtIndex:0]];
  TiZoomTransitionConfiguration *configuration = controller == nil
      ? nil
      : objc_getAssociatedObject(controller, kTiZoomTransitionConfigurationKey);

  if (configuration == nil) {
    [self throwException:@"window_not_prepared"
               subreason:@"Call prepareWindow before setInteractiveDismiss"
                location:CODELOCATION];
    return;
  }

  BOOL enabled = [TiUtils boolValue:[args objectAtIndex:1] def:NO];
  if (configuration.interactiveDismissEnabled == enabled) {
    return;
  }

  configuration.interactiveDismissEnabled = enabled;

  if (configuration.windowFlip != nil) {
    configuration.windowFlip.interactiveDismiss = enabled;
  } else if (enabled) {
    [self configureScrollHandoff:configuration];
  } else {
    [configuration.scrollHandoffCoordinator deactivateForConfiguration:configuration];
  }
}

- (void)refreshAlignmentRect:(id)args
{
  ENSURE_UI_THREAD(refreshAlignmentRect, args);
  ENSURE_SINGLE_ARG(args, NSObject);

  UIViewController *controller = [self controllerFromObject:args];
  TiZoomTransitionConfiguration *configuration = controller == nil
      ? nil
      : objc_getAssociatedObject(controller, kTiZoomTransitionConfigurationKey);

  if (configuration == nil) {
    [self throwException:@"window_not_prepared"
               subreason:@"Call prepareWindow before refreshAlignmentRect"
                location:CODELOCATION];
    return;
  }

  if (configuration.alignmentView == nil) {
    [self throwException:@"alignment_view_not_configured"
               subreason:@"prepareWindow or setAlignmentView must supply an alignment view"
                location:CODELOCATION];
    return;
  }

  [configuration invalidateAlignmentRect];
  [configuration refreshAlignmentRectForZoomedView:controller.view];
}

#pragma mark - Native object resolution

- (UIViewController *)controllerFromObject:(id)object
{
  if (object == nil || object == [NSNull null]) {
    return nil;
  }

  if ([object isKindOfClass:[UIViewController class]]) {
    return (UIViewController *)object;
  }

  if ([object isKindOfClass:[TiWindowProxy class]]) {
    return [(TiWindowProxy *)object hostingController];
  }

  if ([object respondsToSelector:@selector(hostingController)]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    id controller = [object performSelector:@selector(hostingController)];
#pragma clang diagnostic pop
    if ([controller isKindOfClass:[UIViewController class]]) {
      return controller;
    }
  }

  if ([object respondsToSelector:@selector(viewController)]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    id controller = [object performSelector:@selector(viewController)];
#pragma clang diagnostic pop
    if ([controller isKindOfClass:[UIViewController class]]) {
      return controller;
    }
  }

  return nil;
}

- (UIView *)viewFromObject:(id)object
{
  if (object == nil || object == [NSNull null]) {
    return nil;
  }

  if ([object isKindOfClass:[UIView class]]) {
    return (UIView *)object;
  }

  if ([object isKindOfClass:[TiViewProxy class]]) {
    return [(TiViewProxy *)object view];
  }

  if ([object respondsToSelector:@selector(view)]) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    id view = [object performSelector:@selector(view)];
#pragma clang diagnostic pop
    if ([view isKindOfClass:[UIView class]]) {
      return view;
    }
  }

  return nil;
}

- (UIScrollView *)scrollViewFromView:(UIView *)view
{
  if (view == nil) {
    return nil;
  }

  if ([view isKindOfClass:[UIScrollView class]]) {
    return (UIScrollView *)view;
  }

  for (UIView *subview in view.subviews) {
    UIScrollView *scrollView = [self scrollViewFromView:subview];
    if (scrollView != nil) {
      return scrollView;
    }
  }

  return nil;
}

- (void)configureScrollHandoff:(TiZoomTransitionConfiguration *)configuration
{
  UIScrollView *scrollView = configuration.scrollView;
  if (scrollView == nil
      || !configuration.interactiveDismissEnabled
      || !configuration.onlyWhenScrollAtTop
      || !configuration.preferDismissAtTop) {
    return;
  }

  TiZoomTransitionScrollHandoffCoordinator *coordinator = objc_getAssociatedObject(
      scrollView,
      kTiZoomTransitionScrollHandoffKey);
  if (coordinator == nil) {
    coordinator = [[TiZoomTransitionScrollHandoffCoordinator alloc] initWithScrollView:scrollView];
    objc_setAssociatedObject(scrollView,
        kTiZoomTransitionScrollHandoffKey,
        coordinator,
        OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  }

  configuration.scrollHandoffCoordinator = coordinator;
  [coordinator activateWithConfiguration:configuration];
}

#pragma mark - Zoom transition

- (void)applyConfiguration:(TiZoomTransitionConfiguration *)configuration
              toController:(UIViewController *)controller
{
  if (@available(iOS 18.0, *)) {
    UIZoomTransitionOptions *zoomOptions = [UIZoomTransitionOptions new];
    __weak TiZoomTransitionConfiguration *weakConfiguration = configuration;

    if (configuration.alignmentView != nil) {
      zoomOptions.alignmentRectProvider = ^CGRect(UIZoomTransitionAlignmentRectContext *context) {
        TiZoomTransitionConfiguration *strongConfiguration = weakConfiguration;
        if (strongConfiguration == nil) {
          return CGRectNull;
        }
        return [strongConfiguration alignmentRectForZoomedView:context.zoomedViewController.view];
      };
    }

    zoomOptions.interactiveDismissShouldBegin = ^BOOL(UIZoomTransitionInteractionContext *context) {
      TiZoomTransitionConfiguration *strongConfiguration = weakConfiguration;
      if (strongConfiguration == nil) {
        return context.willBegin;
      }

      if (!strongConfiguration.interactiveDismissEnabled) {
        return NO;
      }

      UIScrollView *scrollView = strongConfiguration.scrollView;
      UIViewController *zoomedViewController = strongConfiguration.zoomedViewController;
      if (scrollView == nil || !strongConfiguration.onlyWhenScrollAtTop) {
        return context.willBegin;
      }

      if (zoomedViewController == nil) {
        return context.willBegin;
      }

      CGVector velocity = context.velocity;
      CGPoint scrollVelocity = [scrollView.panGestureRecognizer velocityInView:scrollView];
      CGPoint scrollTranslation = [scrollView.panGestureRecognizer translationInView:scrollView];
      BOOL contextShowsDownwardIntent =
          velocity.dy > 0.0 && fabs(velocity.dy) >= fabs(velocity.dx) * 0.5;
      BOOL scrollVelocityShowsDownwardIntent =
          scrollVelocity.y > 0.0 && fabs(scrollVelocity.y) >= fabs(scrollVelocity.x) * 0.5;
      BOOL scrollTranslationShowsDownwardIntent =
          scrollTranslation.y > 0.0 && fabs(scrollTranslation.y) >= fabs(scrollTranslation.x) * 0.5;
      BOOL isDownwardVerticalDrag = contextShowsDownwardIntent
          || scrollVelocityShowsDownwardIntent
          || scrollTranslationShowsDownwardIntent;
      if (!isDownwardVerticalDrag) {
        return context.willBegin;
      }

      CGPoint pointInScrollView = [scrollView convertPoint:context.location
                                                   fromView:zoomedViewController.view];
      if (![scrollView pointInside:pointInScrollView withEvent:nil]) {
        return context.willBegin;
      }

      CGFloat topOffset = -scrollView.adjustedContentInset.top;
      BOOL isAtTop = scrollView.contentOffset.y
          <= topOffset + strongConfiguration.scrollTopTolerance;
      if (!isAtTop) {
        return NO;
      }

      return YES;
    };

    controller.preferredTransition =
        [UIViewControllerTransition zoomWithOptions:zoomOptions
                                sourceViewProvider:^UIView *(UIZoomTransitionSourceViewProviderContext *context) {
      return weakConfiguration.sourceView;
    }];
  }
}

@end
