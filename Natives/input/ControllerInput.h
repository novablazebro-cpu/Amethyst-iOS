#import <GameController/GameController.h>
#import <UIKit/UIKit.h>

@interface ControllerInput : NSObject

+ (void)initKeycodeTable;
+ (void)registerControllerCallbacks:(GCController *)controller;
+ (void)unregisterControllerCallbacks:(GCController *)controller;
+ (void)tick;
+ (void)grabStateChanged;
// Direction from 0 (east) to 7 (south east), counter-clockwise. -1 is centred.
+ (int)walkWithX:(CGFloat)x y:(CGFloat)y;

@end
