#import "TiZoomTransitionAppearanceObserver.h"

@implementation TiZoomTransitionAppearanceObserver {
  void (^_appearanceHandler)(UIUserInterfaceStyle);
  id<UITraitChangeRegistration> _traitRegistration;
  UIUserInterfaceStyle _lastStyle;
}

- (instancetype)initWithHandler:(void (^)(UIUserInterfaceStyle))handler
{
  self = [super initWithFrame:CGRectZero];
  if (self) {
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    _appearanceHandler = [handler copy];
    _traitRegistration = [self registerForTraitChanges:@[UITraitUserInterfaceStyle.class]
        withHandler:^(__kindof TiZoomTransitionAppearanceObserver *view, UITraitCollection *previous) {
          [view reportAppearance];
        }];
  }
  return self;
}

- (void)didMoveToWindow
{
  [super didMoveToWindow];
  if (self.window) {
    [self reportAppearance];
  } else {
    _lastStyle = UIUserInterfaceStyleUnspecified;
  }
}

- (void)reportAppearance
{
  if (!self.window || !_appearanceHandler) return;
  UIUserInterfaceStyle style = self.traitCollection.userInterfaceStyle;
  if (style == UIUserInterfaceStyleUnspecified || style == _lastStyle) return;
  _lastStyle = style;
  _appearanceHandler(style);
}

- (void)invalidate
{
  _appearanceHandler = nil;
  if (_traitRegistration) {
    [self unregisterForTraitChanges:_traitRegistration];
    _traitRegistration = nil;
  }
  [self removeFromSuperview];
}
@end
