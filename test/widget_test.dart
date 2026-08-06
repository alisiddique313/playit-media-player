import 'package:flutter_test/flutter_test.dart';
import 'package:playit/core/constants/formats.dart';

void main() {
  group('MediaFormats', () {
    test('classifies media by extension, ignoring case and path style', () {
      expect(MediaFormats.isVideo(r'C:\movies\Sample.MKV'), isTrue);
      expect(MediaFormats.isAudio('/home/me/song.flac'), isTrue);
      expect(MediaFormats.isSubtitle('captions.srt'), isTrue);
      expect(MediaFormats.isMedia('notes.txt'), isFalse);
    });

    test('handles names without an extension', () {
      expect(MediaFormats.extensionOf('README'), isEmpty);
      expect(MediaFormats.isMedia('README'), isFalse);
    });

    test('offers the codecs present in the bundled FFmpeg build', () {
      expect(
        MediaFormats.videoCodecs,
        containsAll(['H.264', 'H.265', 'VP9', 'AV1']),
      );
    });
  });
}
