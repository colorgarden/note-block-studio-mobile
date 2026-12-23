import {
  AbilityAware,
  AbilityPluginBinding,
  FlutterPlugin,
  FlutterPluginBinding,
  MethodCall,
  MethodCallHandler,
  MethodChannel,
  MethodResult,
  Log,
} from '@ohos/flutter_ohos';
import { common } from '@kit.AbilityKit';
import { picker, fileIo as fs } from '@kit.CoreFileKit';

const TAG = 'NbsFileBridgePlugin';
const CHANNEL_NAME = 'com.opennbs.mobile/file_bridge';

/**
 * HarmonyOS 5.0+ (API 12) Native File Picker & Saver using @kit.CoreFileKit DocumentViewPicker.
 * Requires zero extra dangerous permissions; supports .nbs, .mid, .wav, .zip, .schem, .schematic, .csv.
 */
export default class FileBridgePlugin implements FlutterPlugin, AbilityAware, MethodCallHandler {
  private channel: MethodChannel | null = null;
  private abilityContext: common.UIAbilityContext | null = null;

  getUniqueClassName(): string {
    return TAG;
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.channel = new MethodChannel(binding.getBinaryMessenger(), CHANNEL_NAME);
    this.channel.setMethodCallHandler(this);
  }

  onDetachedFromEngine(binding: FlutterPluginBinding): void {
    if (this.channel !== null) {
      this.channel.setMethodCallHandler(null);
      this.channel = null;
    }
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    this.abilityContext = binding.getAbility().context;
  }

  onDetachedFromAbility(): void {
    this.abilityContext = null;
  }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    switch (call.method) {
      case 'getPlatformInfo':
        result.success('HarmonyOS 5.0+ (API 12 Stage Model)');
        break;
      case 'pickFile': {
        const exts = (call.argument('extensions') as Array<string>) ?? ['.nbs', '.mid', '.wav'];
        this.pickFile(exts, result);
        break;
      }
      case 'saveFile': {
        const name = (call.argument('name') as string) ?? 'song.nbs';
        const bytes = call.argument('bytes') as Uint8Array | null;
        if (bytes === null || bytes === undefined) {
          result.success(null);
          return;
        }
        this.saveFile(name, bytes, result);
        break;
      }
      default:
        result.notImplemented();
    }
  }

  private async pickFile(extensions: Array<string>, result: MethodResult): Promise<void> {
    if (this.abilityContext === null) {
      result.error('NO_CONTEXT', 'UIAbilityContext is not attached', null);
      return;
    }
    try {
      const docPicker = new picker.DocumentViewPicker(this.abilityContext);
      const opts = new picker.DocumentSelectOptions();
      opts.maxSelectNumber = 1;
      if (extensions.length > 0) {
        opts.fileSuffixFilters = extensions;
      }
      const uris: Array<string> = await docPicker.select(opts);
      if (uris.length === 0) {
        result.success(null);
        return;
      }
      const uri = uris[0];
      const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      try {
        const stat = fs.statSync(file.fd);
        const buf = new ArrayBuffer(stat.size);
        fs.readSync(file.fd, buf);
        const decodedName = decodeURIComponent(uri.substring(uri.lastIndexOf('/') + 1));
        const resMap = new Map<string, Object>();
        resMap.set('name', decodedName.length > 0 ? decodedName : 'song.nbs');
        resMap.set('bytes', new Uint8Array(buf));
        result.success(resMap);
      } finally {
        fs.closeSync(file);
      }
    } catch (e) {
      Log.e(TAG, 'pickFile failed: ' + JSON.stringify(e));
      result.error('PICK_ERROR', JSON.stringify(e), null);
    }
  }

  private async saveFile(suggestedName: string, bytes: Uint8Array, result: MethodResult): Promise<void> {
    if (this.abilityContext === null) {
      result.error('NO_CONTEXT', 'UIAbilityContext is not attached', null);
      return;
    }
    try {
      const docPicker = new picker.DocumentViewPicker(this.abilityContext);
      const opts = new picker.DocumentSaveOptions();
      opts.newFileNames = [suggestedName];
      const uris: Array<string> = await docPicker.save(opts);
      if (uris.length === 0) {
        result.success(null);
        return;
      }
      const uri = uris[0];
      const file = fs.openSync(uri, fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        const copyBuf = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
        fs.writeSync(file.fd, copyBuf);
        result.success(suggestedName);
      } finally {
        fs.closeSync(file);
      }
    } catch (e) {
      Log.e(TAG, 'saveFile failed: ' + JSON.stringify(e));
      result.error('SAVE_ERROR', JSON.stringify(e), null);
    }
  }
}
