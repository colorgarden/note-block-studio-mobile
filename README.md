# Note Block Studio Mobile (Android & HarmonyOS 5.0+)

基于 **Flutter + OpenHarmony Flutter** 打造的手机端 **Open Note Block Studio**，功能与桌面原版保持完整对齐，同时支持 **Android** 与 **鸿蒙 5.0+ (HarmonyOS NEXT / API 12，支持无签名 HAP 构建)**。

## 核心功能一览

- **完整 NBS v0–v6 二进制读写**：
  - 兼容经典 NBS v0 至最新 OpenNBS v6（支持 20 种原版乐器，含 4 种铜小号 `Trumpet / Exposed / Weathered / Oxidized`，以及最多 236/240 种自定义乐器）。
  - 完整支持音符力度 (Velocity)、立体声声像 (Panning)、精细音分微调 (-1200..+1200 cents)、音层音量/声像/静音/独奏、循环起止与次数。
- **高性能 60fps 移动端编辑器**：
  - 视口裁剪 `CustomPainter` 音符网格（流畅打开 240+ 音层、上万 Tick 的黑乐谱 / Black MIDI）。
  - 同步滚动音层面板（静音 M / 独奏 S / 音量与声像条 / 插入复制换序删除）。
  - 完整 **88 键钢琴键盘**（高亮 Minecraft 原版 2 八度 F#3–F#5 音域，支持点击试听、播放联动高亮、琴键实时录入模式）。
  - 画笔 / 橡皮 / 框选 / 拖动工具，多步撤销重做、剪贴板、音符精调检查器、插入/删除 Tick、缩放与小节书签。
- **全部 16 种 OpenNBS 宏工具 (Macros)**：
  - 颤音 (Tremolo)、立体声交替/扫描 (Stereo)、分解和弦 (Arpeggio)、滑音 (Portamento)、揉弦 (Vibrato)、扫弦错位 (Stagger)、合唱加厚 (Chorus)、音量波动 (Volume LFO)、渐入/渐出、批量设值、重置属性、时间 2x/0.5x 缩放、倒放选区、折叠至 MC 2 八度、压缩/打包音层。
- **内置 20 种官方高保真音色 + 零第三方插件冲突的原生音频引擎**：
  - 内置 16 种 OpenNBS 官方采样音色 + 4 种 v6 铜小号音色（44.1kHz PCM WAV），支持自定义 `.wav` 乐器导入及替换原版音色。
  - 纯 Dart 实时复音 PCM 混音引擎（支持 88 键全音域精确变调、软限幅防破音、可调最大复音数至 1024），通过内置 MethodChannel 直连 **Android `AudioTrack`** 与 **鸿蒙 5.0 `@kit.AudioKit` `AudioRenderer`**。
- **全格式导入与导出**：
  - 导入：`.nbs` (v0–v6)、`.mid` / `.midi`（内置完整轨道/乐器/速度/八度映射向导）、自定义 `.wav` 音色。
  - 导出：`.nbs` (v6/v5/v0)、分支 `.nbs`、高音质离线混音 `.wav`、标准 `.mid`、**Minecraft Java 1.20.4 / 1.21+ 数据包 (`.zip`)**、**Minecraft 红石原理图 (`.schem` Sponge v2 / `.schematic` Legacy)**、乐谱 `.csv`。

## 构建安装包（APK 与 鸿蒙 5.0+ 无签名 HAP）

### 方式一：GitHub Actions 云端自动构建（推荐）
将本目录推送至 GitHub 仓库后，[.github/workflows/build.yml](.github/workflows/build.yml) 会自动同时构建并上传：
1. `NoteBlockStudio-Android-APK` (`app-release.apk`)
2. `NoteBlockStudio-HarmonyOS5-Unsigned-HAP` (`entry-default-unsigned.hap`，**无签名**)

### 方式二：本地命令行 / IDE 构建

#### 1. Android APK
```bash
flutter pub get
flutter build apk --release
# 产物: build/app/outputs/flutter-apk/app-release.apk
```

#### 2. 鸿蒙 5.0+ 无签名 HAP (HarmonyOS API 12)
需安装 [openharmony-tpc/flutter_flutter](https://gitee.com/openharmony-sig/flutter_flutter) 与 HarmonyOS 5.0 Command Line Tools / DevEco Studio：
```bash
flutter pub get
flutter build hap --target-platform=ohos-arm64 --release --no-codesign
# 或进入 ohos 目录直接调用 hvigorw：
cd ohos && hvigorw assembleHap --mode module -p module=entry@default -p buildMode=release --no-daemon
# 产物: build/ohos/hap/entry-default-unsigned.hap 或 ohos/entry/build/default/outputs/default/entry-default-unsigned.hap
```
> 工程级 `ohos/build-profile.json5` 已配置 `compatibleSdkVersion: "5.0.0(12)"`、`runtimeOS: "HarmonyOS"` 且 `signingConfigs: []`，可直接产出未签名 `.hap` 包。
