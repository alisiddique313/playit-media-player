abstract final class MediaFormats {
  static const video = <String>{
    'mp4', 'mkv', 'avi', 'mov', 'webm', 'm4v', 'wmv', 'flv', 'ts', 'mts',
    'm2ts', '3gp', 'ogv', 'vob',
  };

  static const audio = <String>{
    'mp3', 'aac', 'wav', 'flac', 'ogg', 'm4a', 'wma', 'opus', 'aiff', 'ape',
  };

  static const subtitles = <String>{
    'srt', 'ass', 'ssa', 'vtt', 'sub',
  };

  static const conversionAudio = <String>['mp3', 'aac', 'wav', 'flac', 'ogg', 'm4a'];
  static const conversionVideo = <String>['mp4', 'mkv', 'avi', 'mov', 'webm'];
  /// Encoders available in the bundled FFmpeg full-GPL build.
  static const videoCodecs = <String>['H.264', 'H.265', 'VP9', 'AV1'];

  static String extensionOf(String path) {
    final name = path.split(RegExp(r'[/\\]')).last;
    final dot = name.lastIndexOf('.');
    return dot == -1 ? '' : name.substring(dot + 1).toLowerCase();
  }

  static bool isVideo(String path) => video.contains(extensionOf(path));
  static bool isAudio(String path) => audio.contains(extensionOf(path));
  static bool isSubtitle(String path) => subtitles.contains(extensionOf(path));
  static bool isMedia(String path) => isVideo(path) || isAudio(path);
}
