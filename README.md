# 词匣 VocabDeck（Flutter 背单词卡片 App）

一款基于 **Flutter + Material 3** 构建的跨平台背单词卡片移动应用（支持 Android / iOS），集成 **SM-2 智能间隔重复**、**多语种语音朗读**、**多元测验模式**、**自定义词库与 JSON/CSV 导入导出** 以及 **学习打卡热力图统计**。

---

## 核心功能亮点

1. **SM-2 智能间隔重复算法（Spaced Repetition）**
   - 根据「忘记 / 模糊 / 认识 / 太简单」四档回忆反馈，动态调整简易度因子（EaseFactor）与下次复习间隔，按钮上实时预览下一次复习时间。
   - 点击「忘记」的卡片会在本轮靠后位置重新出现强化记忆，并自动收录进生词本。
2. **多语种语音朗读（TTS）**
   - 基于 `flutter_tts`，英语单词支持一键切换 **美式（en-US）/ 英式（en-GB）** 发音，并支持 **单词朗读 + 例句朗读**。
   - 原生支持日语（`ja-JP`）、法语（`fr-FR`）、西班牙语（`es-ES`）朗读，支持调节语速与切卡自动朗读。
3. **开箱即用的 6 大内置精选词库（共 90 张高质量词卡）**
   - 英语高频核心词汇（20 词）
   - 日常地道口语表达（15 词）
   - 职场与商务英语（15 词）
   - 四六级 / 雅思核心（15 词）
   - 日语 N5/N4 高频核心（15 词，含假名注音、罗马音与双语例句）
   - 法语 / 西语旅行速记（10 词，支持单卡独立语种发音）
4. **三种交互学习模式**
   - **3D 翻转卡片**：立体 Y 轴翻转动画、例句挖空提示、星标收藏、SM-2 排程。
   - **四选一快测**：支持「看词选义」与「听音选义」双模式，智能抽取干扰项。
   - **拼写听写**：渐进字母提示 + 提交后逐字符对比纠错高亮（日语支持输入汉字、假名或罗马音）。
5. **自定义词库与 JSON / CSV 批量导入导出**
   - 支持新建/编辑/删除词库与卡片。
   - 支持通过系统文件选择器导入本地 `.csv` / `.json` 文件，或直接粘贴文本导入（自动识别中英文表头与去重）。
   - 支持单个词库导出为 CSV / JSON，或全量导出应用备份。
6. **学习数据统计与生词本**
   - 今日目标圆环进度、连续打卡天数（Streak）、近 7 天学习柱状图、近 12 周打卡热力图、词汇掌握度分布条。
   - 专属生词本与错题本页面，支持筛选易错词/星标词并一键开启强化训练。

---

## 目录结构

```text
vocab_deck/
├── pubspec.yaml                       # 项目配置与依赖声明
├── analysis_options.yaml              # Dart Lint 规范
├── lib/
│   ├── main.dart                      # 应用入口与底部 4 Tab 导航壳
│   ├── theme/
│   │   └── app_theme.dart             # Material 3 浅色 / 深色主题与色板
│   ├── models/
│   │   ├── vocab_card.dart            # 卡片模型（含 SM-2 字段与语种枚举）
│   │   ├── vocab_deck.dart            # 词库模型与分类枚举
│   │   └── study_stats.dart           # 每日统计与全局设置模型
│   ├── data/
│   │   └── seed_decks.dart            # 6 大内置多语种精选词库（90 词）
│   ├── services/
│   │   ├── sm2_service.dart           # SuperMemo-2 算法服务
│   │   ├── tts_service.dart           # 多语种 TTS 朗读服务
│   │   ├── storage_service.dart       # SharedPreferences 本地持久化
│   │   └── import_export_service.dart # JSON / CSV 导入导出服务
│   ├── utils/
│   │   ├── csv_codec.dart             # 零依赖 RFC 4180 CSV 编解码器
│   │   └── date_utils.dart            # 打卡连击与日期序列工具
│   ├── state/
│   │   ├── vocab_store.dart           # 全局状态容器（ChangeNotifier）
│   │   └── app_scope.dart             # InheritedNotifier 上下文注入
│   ├── widgets/
│   │   ├── progress_ring.dart         # 自定义绘制圆环进度条
│   │   ├── deck_form_dialog.dart      # 新建/编辑词库表单
│   │   ├── card_form_dialog.dart      # 新建/编辑卡片表单
│   │   └── import_export_sheet.dart   # 导入导出操作面板
│   └── screens/
│       ├── home_screen.dart           # 学习首页与今日仪表盘
│       ├── decks_screen.dart          # 词库管理与全库搜索
│       ├── deck_detail_screen.dart    # 词库详情与卡片列表
│       ├── notebook_screen.dart       # 生词本与错题集
│       ├── flashcard_study_screen.dart# 3D 翻卡学习页
│       ├── choice_quiz_screen.dart    # 四选一快测页（看词 / 听音）
│       ├── spelling_quiz_screen.dart  # 拼写听写练习页
│       └── stats_screen.dart          # 学习热力图统计与偏好设置
└── test/
    ├── sm2_service_test.dart          # SM-2 算法单元测试
    └── csv_codec_test.dart            # CSV 编解码与导入导出测试
```

---

## 环境准备与运行指南

### 1. 安装 Flutter SDK
前往 [Flutter 官方安装文档](https://docs.flutter.dev/get-started/install) 安装 Flutter SDK（推荐 Flutter 3.24 及以上、Dart 3.4+），并运行 `flutter doctor` 确认 Android Studio / Xcode 工具链正常。

### 2. 补全平台壳工程并安装依赖
在项目根目录 `vocab_deck` 下打开终端执行：

```bash
# 为当前本机 Flutter 版本生成匹配的 android/ 与 ios/ 平台壳文件（不会覆盖 lib/ 和 pubspec.yaml）
flutter create . --platforms=android,ios

# 安装依赖包
flutter pub get

# 运行单元测试验证核心算法与 CSV 导入导出
flutter test
```

### 3. Android 11+ 语音朗读（TTS）权限配置
在生成 `android/` 目录后，打开 `android/app/src/main/AndroidManifest.xml`，在 `<manifest>` 根节点内添加以下 `<queries>`，确保 Android 11 及以上系统能正常调用系统 TTS 语音引擎：

```xml
<queries>
    <intent>
        <action android:name="android.intent.action.TTS_SERVICE" />
    </intent>
</queries>
```

### 4. 运行与打包

```bash
# 连接真机或模拟器调试运行
flutter run

# 打包 Android Release 安装包（APK）
flutter build apk --release
```

---

## CSV 批量导入格式说明

支持 UTF-8 编码的标准 CSV，第一行表头可使用英文或中文，也支持无表头的极简两列格式（`单词,释义`）：

```csv
word,phonetic,partOfSpeech,meaning,example,exampleTranslation,note,tags
serendipity,/ˌserənˈdɪpəti/,n.,机缘巧合,Finding that café was pure serendipity.,偶遇那家咖啡馆纯属意外之喜。,文学高频词,英语;进阶
習慣,しゅうかん · shuukan,名,习惯,毎朝単語を覚える習慣をつけました。,养成了每天早上背单词的习惯。,N4高频,日语;N4
```
