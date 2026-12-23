import 'dart:typed_data';
import 'package:flutter/services.dart';

/// Unified Platform Bridge for both Android (Kotlin) and HarmonyOS 5.0+ (ArkTS).
/// Zero third-party native plugin dependencies — implemented directly in android/ and ohos/.
class NativeBridge {
  static const MethodChannel _audioChannel = MethodChannel('com.opennbs.mobile/audio_sink');
  static const MethodChannel _fileChannel = MethodChannel('com.opennbs.mobile/file_bridge');

  static bool _audioInitialized = false;

  // --- Real-Time PCM Audio Sink (Android AudioTrack / HarmonyOS @kit.AudioKit AudioRenderer) ---

  static Future<bool> initAudioSink({int sampleRate = 44100, int channels = 2}) async {
    try {
      final res = await _audioChannel.invokeMethod<bool>('init', {
        'sampleRate': sampleRate,
        'channels': channels,
      });
      _audioInitialized = res ?? true;
      return _audioInitialized;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> startAudioSink() async {
    if (!_audioInitialized) await initAudioSink();
    try {
      await _audioChannel.invokeMethod('start');
    } catch (_) {}
  }

  static Future<void> writePcm(Uint8List pcmS16Le) async {
    if (!_audioInitialized) return;
    try {
      await _audioChannel.invokeMethod('write', {'data': pcmS16Le});
    } catch (_) {}
  }

  static Future<void> stopAudioSink() async {
    try {
      await _audioChannel.invokeMethod('stop');
    } catch (_) {}
  }

  static Future<void> releaseAudioSink() async {
    _audioInitialized = false;
    try {
      await _audioChannel.invokeMethod('release');
    } catch (_) {}
  }

  // --- Native Document Picker & Saver (Android SAF / HarmonyOS DocumentViewPicker) ---

  /// Opens native system file picker and returns `{name: String, bytes: Uint8List}` or null if canceled.
  static Future<({String name, Uint8List bytes})?> pickFile({
    List<String> extensions = const ['.nbs', '.mid', '.midi', '.wav'],
  }) async {
    try {
      final result = await _fileChannel.invokeMapMethod<String, dynamic>('pickFile', {
        'extensions': extensions,
      });
      if (result == null) return null;
      final name = (result['name'] as String?) ?? 'file';
      final bytes = result['bytes'] as Uint8List?;
      if (bytes == null) return null;
      return (name: name, bytes: bytes);
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Opens native system save-file dialog (SAF / DocumentViewPicker) and writes [bytes].
  /// Returns saved path/display name or null if canceled.
  static Future<String?> saveFile({
    required String suggestedName,
    required Uint8List bytes,
    String mimeType = 'application/octet-stream',
  }) async {
    try {
      final res = await _fileChannel.invokeMethod<String>('saveFile', {
        'name': suggestedName,
        'bytes': bytes,
        'mimeType': mimeType,
      });
      return res;
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Returns platform identifier (e.g. "Android 15", "HarmonyOS 5.0 (API 12)").
  static Future<String> getPlatformInfo() async {
    try {
      final info = await _fileChannel.invokeMethod<String>('getPlatformInfo');
      return info ?? 'Flutter';
    } catch (_) {
      return 'Flutter';
    }
  }
}
