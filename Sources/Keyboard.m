#import <Foundation/Foundation.h>

@protocol Backlight
- (NSArray<NSNumber *> *)copyKeyboardBacklightIDs;
- (float)brightnessForKeyboard:(uint64_t)keyboard;
- (BOOL)setBrightness:(float)value forKeyboard:(uint64_t)keyboard;
@end

static id<Backlight> client;
static NSNumber *keyboard;
int keyboardLevel(float *level, int write) {
    if (!client) {
        NSBundle *bundle = [NSBundle bundleWithPath:@"/System/Library/PrivateFrameworks/CoreBrightness.framework"];
        [bundle load];
        Class type = NSClassFromString(@"KeyboardBrightnessClient");
        if (![type instancesRespondToSelector:@selector(copyKeyboardBacklightIDs)] ||
            ![type instancesRespondToSelector:@selector(brightnessForKeyboard:)] ||
            ![type instancesRespondToSelector:@selector(setBrightness:forKeyboard:)]) return 0;
        client = [[type alloc] init];
    }
    if (!keyboard) keyboard = [client copyKeyboardBacklightIDs].firstObject;
    if (!keyboard) return 0;
    if (write) return [client setBrightness:*level forKeyboard:keyboard.unsignedLongLongValue];
    *level = [client brightnessForKeyboard:keyboard.unsignedLongLongValue];
    return *level >= 0 && *level <= 1;
}
