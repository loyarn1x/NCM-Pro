# NCM Pro

第三方网易云音乐客户端，基于 Flutter 构建，支持 Android 与 Windows。

> 本项目仅供学习与个人使用，与网易云音乐官方无关。请遵守相关服务条款，不要用于商业用途。

## 功能

- 网易云账号登录：手机号密码、Cookie/Token、网页登录、二维码登录
- 首页推荐：每日推荐、推荐歌单、排行榜
- 音乐库：账号歌单、我喜欢的音乐、云盘
- 搜索与发现：歌曲搜索、搜索历史、推荐歌单、排行榜
- 播放器：播放/暂停、上一首/下一首、进度拖动、循环模式、音量控制、歌词与评论
- 系统媒体控制：Android 通知栏 / 锁屏 / 耳机按键控制播放（`audio_service`）
- 歌单管理：本地与网易云歌单的创建、编辑信息、删除
- 歌单详情、歌手与专辑信息、本地歌单、播放历史、下载管理
- 深浅色主题、Material 3 界面

## 技术栈

- Flutter / Dart
- `material_ui`（Material 3）
- `dio`（网络请求）
- `just_audio`（音频播放）
- `audio_service`（系统媒体通知与控制）
- `shared_preferences`（本地存储）
- `webview_flutter`（网页登录）

## 运行

```bash
flutter pub get
flutter run
```

## 构建 Android APK

```bash
flutter build apk --release
```

产物位于 `build/app/outputs/flutter-apk/app-release.apk`。

## 测试

```bash
flutter analyze
flutter test
dart run tool/api_test.dart
```

## 目录结构

```
lib/
  core/       网络、状态、存储等核心逻辑
  pages/      页面
  ui/         主题、组件、动效
android/      Android 工程
windows/      Windows 工程
tool/         接口测试与调试脚本
test/         Widget/单元测试
```

## 说明

- 部分接口依赖登录态，未登录时仅可使用公开内容。
- 播放与图片资源来自网易云音乐 CDN，需要网络连接。
- 本项目不提供任何音乐下载或破解能力。
