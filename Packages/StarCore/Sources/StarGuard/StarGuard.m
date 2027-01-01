#import "StarGuard.h"

BOOL StarPlay(AVAudioPlayerNode *player, AVAudioTime *when) {
    @try {
        [player playAtTime:when];
        return YES;
    } @catch (NSException *e) {
        NSLog(@"A player could not start: %@", e.reason);
        return NO;
    }
}
