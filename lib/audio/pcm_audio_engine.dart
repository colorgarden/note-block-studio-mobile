import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart';
import '../core/models/nbs_models.dart';
import '../platform/native_bridge.dart';
import 'wav_codec.dart';

class _ActiveVoice {
  final Float32List buffer;
  double position;
  final double step; // playback pitch multiplier * (sampleRate / outRate)
  final double gainL;
  final double gainR;
  final int priority;

  _ActiveVoice({
    required this.buffer,
    required this.step,
    required this.gainL,
    required this.gainR,
    this.priority = 0,
  }) : position = 0.0;

  bool get finished => position >= buffer.length - 1;
}

/// High-performance Real-Time & Offline Polyphonic PCM Audio Engine.
/// - Supports all 20 OpenNBS v6 vanilla instruments + up to 236 custom WAV instruments
/// - Supports full 88-key pitch range + fine pitch (-1200..+1200 cents) via linear interpolation
/// - Supports OpenNBS stereo panning (note pan + layer stereo) & velocity/layer volume
/// - Soft tanh limiter prevents distortion on dense Black MIDI chords
/// - Streams directly to Android AudioTrack & HarmonyOS 5.0 AudioRenderer via NativeBridge
class PcmAudioEngine {
  static const int sampleRate = 44100;
  static const int chunkFrames = 1024; // ~23.2 ms per chunk

  final Map<int, Float32List> _vanillaSamples = <int, Float32List>{};
  final Map<String, Float32List> _customSamples = <String, Float32List>{};
  late final Float32List _metronomeHigh;
  late final Float32List _metronomeLow;

  final List<_ActiveVoice> _voices = <_ActiveVoice>[];
  bool _loaded = false;
  bool _sinkRunning = false;
  Timer? _streamTimer;

  // Song playback scheduler state
  NbsSong? _playingSong;
  bool _isPlayingSong = false;
  double _currentTick = 0.0;
  double _samplesUntilNextTick = 0.0;
  int _loopCounter = 0;
  bool _metronome = false;
  double _masterVolume = 0.85;
  int _maxPolyphony = 256;

  void Function(double tick, Set<int> triggeredKeys)? onPlaybackProgress;
  void Function()? onPlaybackFinished;

  bool get isLoaded => _loaded;
  bool get isPlaying => _isPlayingSong;

  PcmAudioEngine() {
    _metronomeHigh = _synthClick(1400.0, 0.035);
    _metronomeLow = _synthClick(920.0, 0.030);
  }

  /// Loads all 20 bundled WAV samples from assets/sounds/ (with procedural fallback if any missing).
  Future<void> init() async {
    if (_loaded) return;
    final defaults = NbsInstrument.defaultVanillaInstruments();
    for (final inst in defaults) {
      try {
        final bd = await rootBundle.load('assets/sounds/${inst.soundFile}');
        final decoded = WavCodec.decodeMono(bd.buffer.asUint8List());
        if (decoded.samples.isNotEmpty) {
          _vanillaSamples[inst.id] = decoded.samples;
          continue;
        }
      } catch (_) {}
      // Procedural fallback guarantee
      _vanillaSamples[inst.id] = _synthesizeFallback(inst.id);
    }
    _loaded = true;
    await NativeBridge.initAudioSink(sampleRate: sampleRate, channels: 2);
  }

  /// Registers a user-imported custom WAV sound buffer by filename/key.
  bool loadCustomWavBytes(String soundFileName, Uint8List wavBytes) {
    final decoded = WavCodec.decodeMono(wavBytes);
    if (decoded.samples.isEmpty) return false;
    _customSamples[soundFileName] = decoded.samples;
    return true;
  }

  /// Replaces a vanilla instrument sound with a custom user WAV sample.
  bool replaceVanillaSound(int instrumentId, Uint8List wavBytes) {
    final decoded = WavCodec.decodeMono(wavBytes);
    if (decoded.samples.isEmpty) return false;
    _vanillaSamples[instrumentId] = decoded.samples;
    return true;
  }

  Float32List _getSampleForInstrument(NbsSong? song, int instrumentId) {
    final vc = song?.vanillaInstrumentCount ?? 20;
    if (instrumentId >= 0 && instrumentId < vc && _vanillaSamples.containsKey(instrumentId)) {
      return _vanillaSamples[instrumentId]!;
    }
    if (song != null && instrumentId >= vc) {
      final ciIdx = instrumentId - vc;
      if (ciIdx >= 0 && ciIdx < song.customInstruments.length) {
        final fname = song.customInstruments[ciIdx].soundFile;
        if (_customSamples.containsKey(fname)) {
          return _customSamples[fname]!;
        }
      }
    }
    return _vanillaSamples[instrumentId % 20] ?? _vanillaSamples[0] ?? _synthesizeFallback(0);
  }

  /// Trigger an immediate preview note (e.g. pressing piano keyboard or placing a note).
  void previewNote({
    required int instrument,
    required int key,
    int velocity = 100,
    int panning = 100,
    int pitch = 0,
    NbsSong? song,
  }) {
    if (!_loaded) return;
    final sample = _getSampleForInstrument(song, instrument);
    final baseKey = song?.getInstrument(instrument).keyOffset ?? 45;
    final note = NbsNote(
      instrument: instrument,
      key: key,
      velocity: velocity,
      panning: panning,
      pitch: pitch,
    );
    _spawnVoice(
      sample: sample,
      step: note.pitchMultiplier(baseKey),
      volume: (velocity / 100.0) * _masterVolume,
      pan: panning.toDouble(),
    );
    _ensureAudioLoopRunning();
  }

  void configure({
    double? masterVolume,
    bool? metronome,
    int? maxPolyphony,
  }) {
    if (masterVolume != null) _masterVolume = masterVolume.clamp(0.0, 1.5);
    if (metronome != null) _metronome = metronome;
    if (maxPolyphony != null) _maxPolyphony = maxPolyphony.clamp(16, 1024);
  }

  void startSong(NbsSong song, {double startTick = 0.0}) {
    _playingSong = song;
    _currentTick = startTick;
    _samplesUntilNextTick = 0.0;
    _loopCounter = 0;
    _isPlayingSong = true;
    _ensureAudioLoopRunning();
  }

  void pauseSong() {
    _isPlayingSong = false;
  }

  void stopSong() {
    _isPlayingSong = false;
    _currentTick = 0.0;
    _voices.clear();
  }

  void seekTo(double tick) {
    _currentTick = math.max(0.0, tick);
    _samplesUntilNextTick = 0.0;
  }

  void _spawnVoice({
    required Float32List sample,
    required double step,
    required double volume,
    required double pan, // 0..200 (100=center)
  }) {
    if (volume <= 0.001 || sample.isEmpty) return;
    if (_voices.length >= _maxPolyphony) {
      // Drop oldest voice cleanly (essential for Black MIDI)
      _voices.removeAt(0);
    }
    // Equal-power stereo panning
    final panNorm = ((pan - 100.0) / 100.0).clamp(-1.0, 1.0);
    final angle = (panNorm + 1.0) * math.pi * 0.25;
    final gainL = volume * math.cos(angle);
    final gainR = volume * math.sin(angle);

    _voices.add(_ActiveVoice(
      buffer: sample,
      step: step.clamp(0.05, 16.0),
      gainL: gainL,
      gainR: gainR,
    ));
  }

  void _triggerTickColumn(NbsSong song, int tick, Set<int> triggeredKeys) {
    if (_metronome && (tick % 4 == 0)) {
      final isMeasure = tick % (song.timeSignature * 4) == 0;
      _spawnVoice(
        sample: isMeasure ? _metronomeHigh : _metronomeLow,
        step: 1.0,
        volume: 0.45 * _masterVolume,
        pan: 100.0,
      );
    }

    final col = song.columns[tick];
    if (col == null || col.isEmpty) return;

    final hasSolo = song.hasAnySolo;
    for (final entry in col.entries) {
      final layerIdx = entry.key;
      final note = entry.value;

      double layerVol = 1.0;
      double layerStereo = 100.0;
      if (layerIdx >= 0 && layerIdx < song.layers.length) {
        final layer = song.layers[layerIdx];
        if (hasSolo ? !layer.isSolo : layer.isMuted) continue;
        layerVol = layer.volume / 100.0;
        layerStereo = layer.stereo.toDouble();
      }

      final inst = song.getInstrument(note.instrument);
      final sample = _getSampleForInstrument(song, note.instrument);
      final combinedPan = layerStereo == 100.0
          ? note.panning.toDouble()
          : (layerStereo + note.panning) * 0.5;
      final vol = (note.velocity / 100.0) * layerVol * _masterVolume;

      _spawnVoice(
        sample: sample,
        step: note.pitchMultiplier(inst.keyOffset),
        volume: vol,
        pan: combinedPan,
      );
      if (inst.pressKey) {
        triggeredKeys.add(note.key);
      }
    }
  }

  void _ensureAudioLoopRunning() {
    if (!_sinkRunning) {
      _sinkRunning = true;
      NativeBridge.startAudioSink();
    }
    _streamTimer ??= Timer.periodic(const Duration(milliseconds: 20), (_) {
      _pumpChunk();
    });
  }

  void _pumpChunk() {
    if (!_isPlayingSong && _voices.isEmpty) {
      // Idle sleep to save mobile battery
      _streamTimer?.cancel();
      _streamTimer = null;
      if (_sinkRunning) {
        _sinkRunning = false;
        NativeBridge.stopAudioSink();
      }
      return;
    }

    final mixL = Float32List(chunkFrames);
    final mixR = Float32List(chunkFrames);
    final triggeredKeys = <int>{};

    final song = _playingSong;
    final songLen = song?.songLength ?? 0;

    for (int f = 0; f < chunkFrames; f++) {
      if (_isPlayingSong && song != null) {
        if (_samplesUntilNextTick <= 0.0) {
          final tInt = _currentTick.floor();
          if (tInt > songLen) {
            if (song.loop && (song.maxLoopCount == 0 || _loopCounter < song.maxLoopCount)) {
              _loopCounter++;
              _currentTick = song.loopStartTick.toDouble();
              _triggerTickColumn(song, _currentTick.floor(), triggeredKeys);
            } else {
              _isPlayingSong = false;
              onPlaybackFinished?.call();
            }
          } else {
            _triggerTickColumn(song, tInt, triggeredKeys);
          }
          final samplesPerTick = sampleRate / song.ticksPerSecond;
          _samplesUntilNextTick += samplesPerTick;
          if (_isPlayingSong) {
            _currentTick += 1.0;
          }
        }
        _samplesUntilNextTick -= 1.0;
      }

      // Mix active voices
      double l = 0.0;
      double r = 0.0;
      for (int v = _voices.length - 1; v >= 0; v--) {
        final voice = _voices[v];
        final pos = voice.position;
        final idx = pos.floor();
        if (idx >= voice.buffer.length - 1) {
          _voices.removeAt(v);
          continue;
        }
        final frac = pos - idx;
        final s = voice.buffer[idx] * (1.0 - frac) + voice.buffer[idx + 1] * frac;
        l += s * voice.gainL;
        r += s * voice.gainR;
        voice.position += voice.step;
      }

      // Soft limiter (smooth tanh saturation prevents harsh Black MIDI clipping)
      mixL[f] = _softClip(l * 0.45);
      mixR[f] = _softClip(r * 0.45);
    }

    // Convert to S16LE interleaved stereo
    final outBytes = Uint8List(chunkFrames * 4);
    final bd = ByteData.sublistView(outBytes);
    for (int f = 0; f < chunkFrames; f++) {
      final sL = (mixL[f] * 32767.0).round().clamp(-32768, 32767);
      final sR = (mixR[f] * 32767.0).round().clamp(-32768, 32767);
      bd.setInt16(f * 4, sL, Endian.little);
      bd.setInt16(f * 4 + 2, sR, Endian.little);
    }
    NativeBridge.writePcm(outBytes);

    if (_isPlayingSong) {
      onPlaybackProgress?.call(_currentTick, triggeredKeys);
    }
  }

  /// Offline full-song mixdown to 16-bit 44100 Hz Stereo WAV bytes (100% identical sound to real-time playback).
  Uint8List renderSongToWav(
    NbsSong song, {
    int tailSeconds = 2,
    double masterVolume = 0.85,
    int maxPolyphony = 512,
    void Function(double progress)? onProgress,
  }) {
    final lenTicks = song.songLength;
    final samplesPerTick = sampleRate / song.ticksPerSecond;
    final totalFrames = ((lenTicks + 1) * samplesPerTick).ceil() + tailSeconds * sampleRate;
    final pcm = Int16List(totalFrames * 2);
    final voices = <_ActiveVoice>[];
    final hasSolo = song.hasAnySolo;

    int nextTick = 0;
    double nextTickSample = 0.0;

    for (int f = 0; f < totalFrames; f++) {
      while (nextTick <= lenTicks && f >= nextTickSample) {
        final col = song.columns[nextTick];
        if (col != null) {
          for (final entry in col.entries) {
            final layerIdx = entry.key;
            final note = entry.value;
            double layerVol = 1.0;
            double layerStereo = 100.0;
            if (layerIdx >= 0 && layerIdx < song.layers.length) {
              final layer = song.layers[layerIdx];
              if (hasSolo ? !layer.isSolo : layer.isMuted) continue;
              layerVol = layer.volume / 100.0;
              layerStereo = layer.stereo.toDouble();
            }
            final inst = song.getInstrument(note.instrument);
            final sample = _getSampleForInstrument(song, note.instrument);
            final combinedPan = layerStereo == 100.0
                ? note.panning.toDouble()
                : (layerStereo + note.panning) * 0.5;
            final vol = (note.velocity / 100.0) * layerVol * masterVolume;
            if (vol > 0.001 && sample.isNotEmpty) {
              if (voices.length >= maxPolyphony) voices.removeAt(0);
              final panNorm = ((combinedPan - 100.0) / 100.0).clamp(-1.0, 1.0);
              final angle = (panNorm + 1.0) * math.pi * 0.25;
              voices.add(_ActiveVoice(
                buffer: sample,
                step: note.pitchMultiplier(inst.keyOffset).clamp(0.05, 16.0),
                gainL: vol * math.cos(angle),
                gainR: vol * math.sin(angle),
              ));
            }
          }
        }
        nextTick++;
        nextTickSample = nextTick * samplesPerTick;
      }

      double l = 0.0;
      double r = 0.0;
      for (int v = voices.length - 1; v >= 0; v--) {
        final voice = voices[v];
        final pos = voice.position;
        final idx = pos.floor();
        if (idx >= voice.buffer.length - 1) {
          voices.removeAt(v);
          continue;
        }
        final frac = pos - idx;
        final s = voice.buffer[idx] * (1.0 - frac) + voice.buffer[idx + 1] * frac;
        l += s * voice.gainL;
        r += s * voice.gainR;
        voice.position += voice.step;
      }

      pcm[f * 2] = (_softClip(l * 0.45) * 32767.0).round().clamp(-32768, 32767);
      pcm[f * 2 + 1] = (_softClip(r * 0.45) * 32767.0).round().clamp(-32768, 32767);

      if (onProgress != null && (f & 8191) == 0) {
        onProgress(f / totalFrames);
      }
    }
    onProgress?.call(1.0);
    return WavCodec.encodeStereo16(pcm, sampleRate: sampleRate);
  }

  static double _softClip(double x) {
    // Fast smooth tanh approximation
    if (x > 3.0) return 1.0;
    if (x < -3.0) return -1.0;
    final x2 = x * x;
    return x * (27.0 + x2) / (27.0 + 9.0 * x2);
  }

  static Float32List _synthClick(double freq, double dur) {
    final n = (sampleRate * dur).round();
    final out = Float32List(n);
    for (int i = 0; i < n; i++) {
      final t = i / sampleRate;
      out[i] = math.sin(2 * math.pi * freq * t) * math.exp(-t * 90.0) * 0.8;
    }
    return out;
  }

  /// Procedural fallback synthesizer for any instrument ID (0..19) at F#4 (369.994 Hz).
  static Float32List _synthesizeFallback(int instId) {
    const f0 = 369.9944227116344;
    final dur = (instId == 2 || instId == 3 || instId == 4) ? 0.18 : 0.6;
    final n = (sampleRate * dur).round();
    final out = Float32List(n);
    final rng = math.Random(instId + 42);
    for (int i = 0; i < n; i++) {
      final t = i / sampleRate;
      double val;
      if (instId == 2) {
        // Bass drum pitch drop
        final f = 140.0 * math.exp(-t * 28.0) + 42.0;
        val = math.sin(2 * math.pi * f * t) * math.exp(-t * 18.0);
      } else if (instId == 3) {
        // Snare noise + body
        val = ((rng.nextDouble() * 2 - 1) * 0.7 + math.sin(2 * math.pi * 210 * t) * 0.3) *
            math.exp(-t * 22.0);
      } else if (instId == 4) {
        // Click / Hat
        val = (rng.nextDouble() * 2 - 1) * math.exp(-t * 65.0);
      } else if (instId == 13) {
        // Bit square wave
        val = (math.sin(2 * math.pi * f0 * t) >= 0 ? 0.6 : -0.6) * math.exp(-t * 4.0);
      } else {
        // Warm harmonic tone
        val = (math.sin(2 * math.pi * f0 * t) +
                0.4 * math.sin(4 * math.pi * f0 * t) +
                0.15 * math.sin(6 * math.pi * f0 * t)) *
            0.55 *
            math.exp(-t * 5.0);
      }
      out[i] = val;
    }
    return out;
  }

  void dispose() {
    _streamTimer?.cancel();
    NativeBridge.releaseAudioSink();
  }
}
