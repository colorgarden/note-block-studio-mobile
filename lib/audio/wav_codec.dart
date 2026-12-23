import 'dart:math' as math;
import 'dart:typed_data';

/// Pure-Dart WAV PCM decoder and encoder (supports 8-bit, 16-bit, 24-bit, 32-bit float WAV).
class WavCodec {
  /// Decode a WAV file into normalized mono/interleaved Float32 PCM samples + sampleRate.
  static ({Float32List samples, int sampleRate}) decodeMono(Uint8List bytes) {
    if (bytes.length < 44) {
      return (samples: Float32List(0), sampleRate: 44100);
    }
    final bd = ByteData.sublistView(bytes);
    // Verify RIFF/WAVE
    if (bytes[0] != 0x52 || bytes[1] != 0x49 || bytes[2] != 0x46 || bytes[3] != 0x46) {
      return (samples: Float32List(0), sampleRate: 44100);
    }

    int audioFormat = 1;
    int numChannels = 1;
    int sampleRate = 44100;
    int bitsPerSample = 16;
    int dataOffset = -1;
    int dataSize = 0;

    int offset = 12;
    while (offset + 8 <= bytes.length) {
      final chunkId = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      final chunkSize = bd.getUint32(offset + 4, Endian.little);
      final bodyOffset = offset + 8;

      if (chunkId == 'fmt ' && bodyOffset + 16 <= bytes.length) {
        audioFormat = bd.getUint16(bodyOffset, Endian.little);
        numChannels = bd.getUint16(bodyOffset + 2, Endian.little);
        sampleRate = bd.getUint32(bodyOffset + 4, Endian.little);
        bitsPerSample = bd.getUint16(bodyOffset + 14, Endian.little);
      } else if (chunkId == 'data') {
        dataOffset = bodyOffset;
        dataSize = math.min(chunkSize, bytes.length - bodyOffset);
        break;
      }
      offset = bodyOffset + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }

    if (dataOffset < 0 || dataSize <= 0 || numChannels <= 0) {
      return (samples: Float32List(0), sampleRate: sampleRate);
    }

    final bytesPerSample = (bitsPerSample ~/ 8).clamp(1, 4);
    final frameSize = bytesPerSample * numChannels;
    final frameCount = dataSize ~/ frameSize;
    final out = Float32List(frameCount);

    for (int f = 0; f < frameCount; f++) {
      double sum = 0.0;
      for (int c = 0; c < numChannels; c++) {
        final pos = dataOffset + f * frameSize + c * bytesPerSample;
        if (audioFormat == 3 && bitsPerSample == 32) {
          sum += bd.getFloat32(pos, Endian.little);
        } else if (bitsPerSample == 16) {
          sum += bd.getInt16(pos, Endian.little) / 32768.0;
        } else if (bitsPerSample == 8) {
          sum += (bytes[pos] - 128) / 128.0;
        } else if (bitsPerSample == 24) {
          int v = bytes[pos] | (bytes[pos + 1] << 8) | (bytes[pos + 2] << 16);
          if ((v & 0x800000) != 0) v |= 0xFF000000;
          sum += v.toSigned(32) / 8388608.0;
        }
      }
      out[f] = sum / numChannels;
    }

    return (samples: out, sampleRate: sampleRate);
  }

  /// Encode interleaved 16-bit PCM stereo buffer into a standard RIFF WAV file.
  static Uint8List encodeStereo16(Int16List interleavedStereo, {int sampleRate = 44100}) {
    final dataBytes = interleavedStereo.length * 2;
    final totalSize = 44 + dataBytes;
    final out = Uint8List(totalSize);
    final bd = ByteData.sublistView(out);

    // RIFF header
    out.setRange(0, 4, 'RIFF'.codeUnits);
    bd.setUint32(4, 36 + dataBytes, Endian.little);
    out.setRange(8, 12, 'WAVE'.codeUnits);

    // fmt chunk
    out.setRange(12, 16, 'fmt '.codeUnits);
    bd.setUint32(16, 16, Endian.little); // PCM fmt size
    bd.setUint16(20, 1, Endian.little); // PCM format
    bd.setUint16(22, 2, Endian.little); // Stereo
    bd.setUint32(24, sampleRate, Endian.little);
    bd.setUint32(28, sampleRate * 4, Endian.little); // byte rate
    bd.setUint16(32, 4, Endian.little); // block align
    bd.setUint16(34, 16, Endian.little); // bits per sample

    // data chunk
    out.setRange(36, 40, 'data'.codeUnits);
    bd.setUint32(40, dataBytes, Endian.little);

    // Copy samples little-endian
    for (int i = 0; i < interleavedStereo.length; i++) {
      bd.setInt16(44 + i * 2, interleavedStereo[i], Endian.little);
    }
    return out;
  }
}
