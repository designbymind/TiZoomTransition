#import <UIKit/UIKit.h>

// An inert descendant observes the destination's effective traits, not Titanium's root.
@interface TiZoomTransitionAppearanceObserver : UIView
- (instancetype)initWithHandler:(void (^)(UIUserInterfaceStyle style))handler;
- (void)invalidate;
@end
