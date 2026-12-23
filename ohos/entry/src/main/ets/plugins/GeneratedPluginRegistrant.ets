import { FlutterEngine, Log } from '@ohos/flutter_ohos';
import AudioSinkPlugin from './AudioSinkPlugin';
import FileBridgePlugin from './FileBridgePlugin';

const TAG = 'GeneratedPluginRegistrant';

export class GeneratedPluginRegistrant {
  static registerWith(flutterEngine: FlutterEngine): void {
    try {
      flutterEngine.getPlugins()?.add(new AudioSinkPlugin());
      flutterEngine.getPlugins()?.add(new FileBridgePlugin());
    } catch (e) {
      Log.e(TAG, 'Failed to register Note Block Studio native plugins: ' + JSON.stringify(e));
    }
  }
}
