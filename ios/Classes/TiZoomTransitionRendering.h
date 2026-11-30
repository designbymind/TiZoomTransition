#import <UIKit/UIKit.h>

UIImage *TiZoomTransitionSnapshot(UIView *view, BOOL afterUpdates);
void TiZoomTransitionRenderFaces(UIImageView *detailFace, UIImageView *sourceFace,
    CGRect start, CGRect end, CGFloat progress, BOOL flip);
UIBlurEffect *TiZoomTransitionBlurEffect(NSDictionary *options);
