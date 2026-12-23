import {
  FlutterPlugin,
  FlutterPluginBinding,
  MethodCall,
  MethodCallHandler,
  MethodChannel,
  MethodResult,
  Log,
} from '@ohos/flutter_ohos';
import { audio } from '@kit.AudioKit';

const TAG = 'NbsAudioSinkPlugin';
const CHANNEL_NAME = 'com.opennbs.mobile/audio_sink';

/**
 * HarmonyOS 5.0+ (API 12) Real-Time PCM Audio Sink using @kit.AudioKit AudioRenderer.
 * Feeds stereo 16-bit PCM streams from the Flutter Dart mixer into a ring buffer
 * drained seamlessly by AudioRenderer's `writeData` callback.
 */
export default class AudioSinkPlugin implements FlutterPlugin, MethodCallHandler {
  private channel: MethodChannel | null = null;
  private renderer: audio.AudioRenderer | null = null;

  // Ring buffer: 256 KB (~1.45 seconds of 44100 Hz stereo S16LE)
  private readonly ringCapacity: number = 262144;
  private ringBuf: Uint8Array = new Uint8Array(262144);
  private readPos: number = 0;
  private writePos: number = 0;
  private bufferedBytes: number = 0;

  getUniqueClassName(): string {
    return TAG;
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.channel = new MethodChannel(binding.getBinaryMessenger(), CHANNEL_NAME);
    this.channel.setMethodCallHandler(this);
  }

  onDetachedFromEngine(binding: FlutterPluginBinding): void {
    this.releaseRenderer();
    if (this.channel !== null) {
      this.channel.setMethodCallHandler(null);
      this.channel = null;
    }
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    switch (call.method) {
      case 'init': {
        const sr: number = (call.argument('sampleRate') as number) ?? 44100;
        const ch: number = (call.argument('channels') as number) ?? 2;
        this.initRenderer(sr, ch)
          .then(() => result.success(true))
          .catch((e: Error) => {
            Log.e(TAG, 'initRenderer failed: ' + e.message);
            result.success(false);
          });
        break;
      }
      case 'start': {
        this.startRenderer()
          .then(() => result.success(null))
          .catch(() => result.success(null));
        break;
      }
      case 'write': {
        const data = call.argument('data') as Uint8Array | null;
        if (data !== null && data !== undefined) {
          this.enqueuePcm(data);
        }
        result.success(null);
        break;
      }
      case 'stop': {
        this.stopRenderer()
          .then(() => result.success(null))
          .catch(() => result.success(null));
        break;
      }
      case 'release': {
        this.releaseRenderer()
          .then(() => result.success(null))
          .catch(() => result.success(null));
        break;
      }
      default:
        result.notImplemented();
    }
  }

  private async initRenderer(sampleRate: number, channels: number): Promise<void> {
    await this.releaseRenderer();
    const streamInfo: audio.AudioStreamInfo = {
      samplingRate: sampleRate === 48000
        ? audio.AudioSamplingRate.SAMPLE_RATE_48000
        : audio.AudioSamplingRate.SAMPLE_RATE_44100,
      channels: channels === 1 ? audio.AudioChannel.CHANNEL_1 : audio.AudioChannel.CHANNEL_2,
      sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
      encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW,
    };
    const rendererInfo: audio.AudioRendererInfo = {
      usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
      rendererFlags: 0,
    };
    const options: audio.AudioRendererOptions = {
      streamInfo: streamInfo,
      rendererInfo: rendererInfo,
    };
    this.renderer = await audio.createAudioRenderer(options);
    this.renderer.on('writeData', (buffer: ArrayBuffer): audio.AudioDataCallbackResult => {
      const dst = new Uint8Array(buffer);
      const len = dst.byteLength;
      if (this.bufferedBytes === 0) {
        dst.fill(0);
        return audio.AudioDataCallbackResult.VALID;
      }
      const toCopy = Math.min(len, this.bufferedBytes);
      const firstPart = Math.min(toCopy, this.ringCapacity - this.readPos);
      dst.set(this.ringBuf.subarray(this.readPos, this.readPos + firstPart), 0);
      if (toCopy > firstPart) {
        dst.set(this.ringBuf.subarray(0, toCopy - firstPart), firstPart);
      }
      if (toCopy < len) {
        dst.fill(0, toCopy);
      }
      this.readPos = (this.readPos + toCopy) % this.ringCapacity;
      this.bufferedBytes -= toCopy;
      return audio.AudioDataCallbackResult.VALID;
    });
  }

  private enqueuePcm(data: Uint8Array): void {
    const free = this.ringCapacity - this.bufferedBytes;
    const n = Math.min(data.byteLength, free);
    if (n <= 0) {
      return;
    }
    const firstPart = Math.min(n, this.ringCapacity - this.writePos);
    this.ringBuf.set(data.subarray(0, firstPart), this.writePos);
    if (n > firstPart) {
      this.ringBuf.set(data.subarray(firstPart, n), 0);
    }
    this.writePos = (this.writePos + n) % this.ringCapacity;
    this.bufferedBytes += n;
  }

  private async startRenderer(): Promise<void> {
    if (this.renderer !== null && this.renderer.state !== audio.AudioState.STATE_RUNNING) {
      await this.renderer.start();
    }
  }

  private async stopRenderer(): Promise<void> {
    this.readPos = 0;
    this.writePos = 0;
    this.bufferedBytes = 0;
    if (this.renderer !== null && this.renderer.state === audio.AudioState.STATE_RUNNING) {
      await this.renderer.pause();
    }
  }

  private async releaseRenderer(): Promise<void> {
    this.readPos = 0;
    this.writePos = 0;
    this.bufferedBytes = 0;
    if (this.renderer !== null) {
      try {
        await this.renderer.stop();
      } catch (_) {}
      try {
        await this.renderer.release();
      } catch (_) {}
      this.renderer = null;
    }
  }
}
