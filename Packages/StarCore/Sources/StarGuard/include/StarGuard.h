#pragma once
#import <AVFAudio/AVFAudio.h>
#import "StarCrashTrace.h"

NS_ASSUME_NONNULL_BEGIN

/// Starts a player, or returns NO where AVAudioPlayerNode would raise an exception.
/// The system may stop an engine on any thread, at any moment, when the audio hardware changes, and Swift cannot
/// catch what `play` raises then. `when` is the time to start at; nil means now.
FOUNDATION_EXPORT BOOL StarPlay(AVAudioPlayerNode *player, AVAudioTime *_Nullable when);

NS_ASSUME_NONNULL_END
