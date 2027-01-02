#pragma once

/// Writes the last moments of a crash to an open file: the signal, how much stack was used and the app's own return
/// addresses. Uses only what is safe inside a signal handler, runs on its own small stack so that running out of stack
/// is recorded too, and then lets the system make its usual crash report. Call it on the main thread, at launch.
void StarTraceCrashes(int file);
