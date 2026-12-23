/// Decisions the player takes on its own, kept apart so they can be tested
/// without a native player.
library;

/// How long the player may sit in "buffering" before that counts as a stall
/// and the stream is reopened. Seeking in a big film may take longer than a
/// channel that stops, and slow panels need 10 seconds just to start one.
Duration stallTimeout({required bool live, bool opening = false}) => Duration(
  seconds: !live
      ? 30
      : opening
      ? 20
      : 12,
);

/// Wait before automatic reconnect number [attempt] (0 is the first). Null
/// gives up and shows the error with "Tekrar dene".
Duration? reconnectDelay(int attempt, {bool live = true}) {
  // Live has the web player's budget. A film that won't open is usually not
  // on the server at all, so say so sooner.
  final delays = live ? const [1, 2, 4, 8, 10] : const [1, 3];
  return attempt < delays.length ? Duration(seconds: delays[attempt]) : null;
}

/// Whether an error logged by mpv means it gave up on the stream. Most don't:
/// it also logs a decoder it replaces, or a connection it is about to retry.
/// A message this doesn't know only costs time, because the stall timeout
/// catches it as well.
bool isOpenFailure(String message) =>
    message.startsWith('Failed to open ') ||
    message.startsWith('Failed to recognize file format');

/// Whether reaching the end at [position] means the film is over. A dropped
/// connection ends playback too, only much earlier. Not exact because the
/// duration in the file header often is not.
bool isFinished(Duration position, Duration duration) =>
    duration > Duration.zero &&
    position.inMilliseconds >= duration.inMilliseconds * 0.97;
