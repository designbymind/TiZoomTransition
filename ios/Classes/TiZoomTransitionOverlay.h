#import <UIKit/UIKit.h>

@class TiViewProxy;

@interface TiZoomTransitionOverlay : UIView

- (instancetype)initWithSource:(UIView *)source content:(TiViewProxy *)content options:(NSDictionary *)options;
- (BOOL)present;
- (BOOL)dismissAnimated:(BOOL)animated reason:(NSString *)reason;

@property (nonatomic, copy) void (^didFinish)(NSString *reason);

@end
