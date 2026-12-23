/// 单个日语假名学习项（含平假名、片假名、罗马音、汉字字源、趣味谐音助记与常用例词）
class KanaItem {
  final String hiragana;
  final String katakana;
  final String romaji;
  final String rowName;
  final String group; // 'seion' | 'dakuon' | 'yoon'
  final String origin;
  final String mnemonic;
  final String sampleWord;
  final String sampleReading;
  final String sampleMeaning;

  const KanaItem({
    required this.hiragana,
    required this.katakana,
    required this.romaji,
    required this.rowName,
    required this.group,
    required this.origin,
    required this.mnemonic,
    required this.sampleWord,
    required this.sampleReading,
    required this.sampleMeaning,
  });
}

/// 日语零基础发音规则 / 核心助词速成卡片
class JapaneseGrammarTip {
  final String title;
  final String badge;
  final String rule;
  final String exampleJa;
  final String exampleReading;
  final String exampleZh;

  const JapaneseGrammarTip({
    required this.title,
    required this.badge,
    required this.rule,
    required this.exampleJa,
    required this.exampleReading,
    required this.exampleZh,
  });
}

/// 日语零基础生存高频口语句
class JapaneseSurvivalPhrase {
  final String category;
  final String japanese;
  final String reading;
  final String romaji;
  final String chinese;

  const JapaneseSurvivalPhrase({
    required this.category,
    required this.japanese,
    required this.reading,
    required this.romaji,
    required this.chinese,
  });
}

/// 日语零基础完整离线数据包（46 清音 + 25 浊/半浊音 + 33 拗音 + 发音规则 + 6 助词 + 50 生存句）
class JapaneseBeginnerData {
  /// 五十音清音表（按 5 列排列，null 表示や行/わ行空位，实际包含 46 个清音假名）
  static const List<KanaItem?> seionGrid = [
    // あ行
    KanaItem(hiragana: 'あ', katakana: 'ア', romaji: 'a', rowName: 'あ行', group: 'seion', origin: '安 / 阿', mnemonic: '平假名像草书的“安”字，片假名像“阿”的左耳旁，读“啊”', sampleWord: 'あさ', sampleReading: 'asa', sampleMeaning: '早晨'),
    KanaItem(hiragana: 'い', katakana: 'イ', romaji: 'i', rowName: 'あ行', group: 'seion', origin: '以 / 伊', mnemonic: '平假名像“以”字左半边两竖，片假名像“伊”的单人旁，读“衣”', sampleWord: 'いぬ', sampleReading: 'inu', sampleMeaning: '狗'),
    KanaItem(hiragana: 'う', katakana: 'ウ', romaji: 'u', rowName: 'あ行', group: 'seion', origin: '宇', mnemonic: '平假名像人弯腰捂肚子“呜呜”叫，片假名像宝盖头，嘴微扁读 u', sampleWord: 'うみ', sampleReading: 'umi', sampleMeaning: '大海'),
    KanaItem(hiragana: 'え', katakana: 'エ', romaji: 'e', rowName: 'あ行', group: 'seion', origin: '衣 / 江', mnemonic: '平假名像“元”字连笔，片假名就是“工”字，读轻短的“诶”', sampleWord: 'えき', sampleReading: 'eki', sampleMeaning: '车站'),
    KanaItem(hiragana: 'お', katakana: 'オ', romaji: 'o', rowName: 'あ行', group: 'seion', origin: '於', mnemonic: '平假名像高尔夫球杆旁有个小球，片假名像“才”字，圆唇读“哦”', sampleWord: 'おちゃ', sampleReading: 'ocha', sampleMeaning: '茶'),
    // か行
    KanaItem(hiragana: 'か', katakana: 'カ', romaji: 'ka', rowName: 'か行', group: 'seion', origin: '加', mnemonic: '“力”加一点就是 か，片假名就是“力”，咔嚓用力的 ka', sampleWord: 'かさ', sampleReading: 'kasa', sampleMeaning: '雨伞'),
    KanaItem(hiragana: 'き', katakana: 'キ', romaji: 'ki', rowName: 'か行', group: 'seion', origin: '幾', mnemonic: '像一把钥匙 (key)，片假名是上面两横一斜，读 ki', sampleWord: 'きた', sampleReading: 'kita', sampleMeaning: '北方'),
    KanaItem(hiragana: 'く', katakana: 'ク', romaji: 'ku', rowName: 'か行', group: 'seion', origin: '久', mnemonic: '平假名像小于号“<”像委屈扁嘴“哭”，片假名像“久”上部', sampleWord: 'くも', sampleReading: 'kumo', sampleMeaning: '云'),
    KanaItem(hiragana: 'け', katakana: 'ケ', romaji: 'ke', rowName: 'か行', group: 'seion', origin: '計 / 介', mnemonic: '平假名像“计”字，片假名像竹子的一半，读 ke', sampleWord: 'けさ', sampleReading: 'kesa', sampleMeaning: '今天早上'),
    KanaItem(hiragana: 'こ', katakana: 'コ', romaji: 'ko', rowName: 'か行', group: 'seion', origin: '己', mnemonic: '平假名像两条平行小弧线，片假名像张开的方括号口，读 ko', sampleWord: 'ここ', sampleReading: 'koko', sampleMeaning: '这里'),
    // さ行
    KanaItem(hiragana: 'さ', katakana: 'サ', romaji: 'sa', rowName: 'さ行', group: 'seion', origin: '左 / 散', mnemonic: '平假名比 き 少一横像“杀”的简写，片假名像草字头，读 sa', sampleWord: 'さくら', sampleReading: 'sakura', sampleMeaning: '樱花'),
    KanaItem(hiragana: 'し', katakana: 'シ', romaji: 'shi', rowName: 'さ行', group: 'seion', origin: '之', mnemonic: '平假名像一根弯吸管（吸 shi），片假名像三点水笑脸', sampleWord: 'しろ', sampleReading: 'shiro', sampleMeaning: '白色'),
    KanaItem(hiragana: 'す', katakana: 'ス', romaji: 'su', rowName: 'さ行', group: 'seion', origin: '寸 / 須', mnemonic: '平假名像筷子卷起一根面条（嗦面 su），片假名像“经”右上', sampleWord: 'すし', sampleReading: 'sushi', sampleMeaning: '寿司'),
    KanaItem(hiragana: 'せ', katakana: 'セ', romaji: 'se', rowName: 'さ行', group: 'seion', origin: '世', mnemonic: '平假名和片假名都像“世”字的简化（世界 se），读 se', sampleWord: 'せかい', sampleReading: 'sekai', sampleMeaning: '世界'),
    KanaItem(hiragana: 'そ', katakana: 'ソ', romaji: 'so', rowName: 'さ行', group: 'seion', origin: '曽', mnemonic: '平假名像缝纫机走线（sew），片假名像“曾”上面两点', sampleWord: 'そら', sampleReading: 'sora', sampleMeaning: '天空'),
    // た行
    KanaItem(hiragana: 'た', katakana: 'タ', romaji: 'ta', rowName: 'た行', group: 'seion', origin: '太 / 多', mnemonic: '平假名像“太”字变形，片假名像“夕”阳西下，读 ta', sampleWord: 'たべる', sampleReading: 'taberu', sampleMeaning: '吃'),
    KanaItem(hiragana: 'ち', katakana: 'チ', romaji: 'chi', rowName: 'た行', group: 'seion', origin: '知 / 千', mnemonic: '平假名像数字 5（5 点吃 chi 饭），片假名像“千”字', sampleWord: 'ちず', sampleReading: 'chizu', sampleMeaning: '地图'),
    KanaItem(hiragana: 'つ', katakana: 'ツ', romaji: 'tsu', rowName: 'た行', group: 'seion', origin: '川', mnemonic: '平假名像海啸大波浪（tsunami），片假名像“川”三笔，读“次”', sampleWord: 'つき', sampleReading: 'tsuki', sampleMeaning: '月亮'),
    KanaItem(hiragana: 'て', katakana: 'テ', romaji: 'te', rowName: 'た行', group: 'seion', origin: '天', mnemonic: '平假名像少了一笔的“天”，片假名像小桌子 (table)，读 te', sampleWord: 'てがみ', sampleReading: 'tegami', sampleMeaning: '信件'),
    KanaItem(hiragana: 'と', katakana: 'ト', romaji: 'to', rowName: 'た行', group: 'seion', origin: '止', mnemonic: '平假名像一根萝卜/脚趾 (toe)，片假名就是“卜”字，读 to', sampleWord: 'とけい', sampleReading: 'tokei', sampleMeaning: '钟表'),
    // な行
    KanaItem(hiragana: 'な', katakana: 'ナ', romaji: 'na', rowName: 'な行', group: 'seion', origin: '奈', mnemonic: '平假名像“大+二”打结，片假名就是“十”字微弯，读 na', sampleWord: 'なつ', sampleReading: 'natsu', sampleMeaning: '夏天'),
    KanaItem(hiragana: 'に', katakana: 'ニ', romaji: 'ni', rowName: 'な行', group: 'seion', origin: '仁 / 二', mnemonic: '平假名是“仁”的简写，片假名就是汉字“二”，读 ni', sampleWord: 'にほん', sampleReading: 'nihon', sampleMeaning: '日本'),
    KanaItem(hiragana: 'ぬ', katakana: 'ヌ', romaji: 'nu', rowName: 'な行', group: 'seion', origin: '奴', mnemonic: '平假名像“奴”字草书打卷，片假名像“又”字，读 nu', sampleWord: 'ぬの', sampleReading: 'nuno', sampleMeaning: '布料'),
    KanaItem(hiragana: 'ね', katakana: 'ネ', romaji: 'ne', rowName: 'な行', group: 'seion', origin: '禰', mnemonic: '平假名像猫咪卷尾巴（猫 neko），片假名像示字旁，读 ne', sampleWord: 'ねこ', sampleReading: 'neko', sampleMeaning: '猫'),
    KanaItem(hiragana: 'の', katakana: 'ノ', romaji: 'no', rowName: 'な行', group: 'seion', origin: '乃', mnemonic: '平假名像禁止符号（NO）也像“乃”，片假名一撇，最常见助词', sampleWord: 'のむ', sampleReading: 'nomu', sampleMeaning: '喝'),
    // は行
    KanaItem(hiragana: 'は', katakana: 'ハ', romaji: 'ha', rowName: 'は行', group: 'seion', origin: '波 / 八', mnemonic: '平假名像“仗”字，片假名就是“八”字（哈哈大笑 ha）', sampleWord: 'はな', sampleReading: 'hana', sampleMeaning: '花 / 鼻子'),
    KanaItem(hiragana: 'ひ', katakana: 'ヒ', romaji: 'hi', rowName: 'は行', group: 'seion', origin: '比', mnemonic: '平假名像微笑的大嘴巴（嘻嘻 hi），片假名像“匕”首', sampleWord: 'ひと', sampleReading: 'hito', sampleMeaning: '人'),
    KanaItem(hiragana: 'ふ', katakana: 'フ', romaji: 'fu', rowName: 'は行', group: 'seion', origin: '不', mnemonic: '平假名像富士山 (Fuji)，片假名像“不”的第一笔，轻吹气读 fu', sampleWord: 'ふゆ', sampleReading: 'fuyu', sampleMeaning: '冬天'),
    KanaItem(hiragana: 'へ', katakana: 'ヘ', romaji: 'he', rowName: 'は行', group: 'seion', origin: '部', mnemonic: '平片假名长得几乎一样，像小山坡“∧”（嘿嘿爬山 he）', sampleWord: 'へや', sampleReading: 'heya', sampleMeaning: '房间'),
    KanaItem(hiragana: 'ほ', katakana: 'ホ', romaji: 'ho', rowName: 'は行', group: 'seion', origin: '保', mnemonic: '平假名比 は 多一横，片假名像“木”字，读 ho', sampleWord: 'ほし', sampleReading: 'hoshi', sampleMeaning: '星星'),
    // ま行
    KanaItem(hiragana: 'ま', katakana: 'マ', romaji: 'ma', rowName: 'ま行', group: 'seion', origin: '末', mnemonic: '平假名像“马”字简写，片假名像“通”右上角，读 ma', sampleWord: 'まち', sampleReading: 'machi', sampleMeaning: '街道 / 城镇'),
    KanaItem(hiragana: 'み', katakana: 'ミ', romaji: 'mi', rowName: 'ま行', group: 'seion', origin: '美 / 三', mnemonic: '平假名像 21 岁青春美丽（mi），片假名就是三斜杠“三”', sampleWord: 'みず', sampleReading: 'mizu', sampleMeaning: '水'),
    KanaItem(hiragana: 'む', katakana: 'ム', romaji: 'mu', rowName: 'ま行', group: 'seion', origin: '武 / 牟', mnemonic: '平假名像奶牛“哞哞”叫（mu），片假名像“私”右边', sampleWord: 'むら', sampleReading: 'mura', sampleMeaning: '村庄'),
    KanaItem(hiragana: 'め', katakana: 'メ', romaji: 'me', rowName: 'ま行', group: 'seion', origin: '女', mnemonic: '平假名像“女”字草书少个圈（比 ぬ 少一圈），片假名像刀疤 ×', sampleWord: 'めがね', sampleReading: 'megane', sampleMeaning: '眼镜'),
    KanaItem(hiragana: 'も', katakana: 'モ', romaji: 'mo', rowName: 'ま行', group: 'seion', origin: '毛', mnemonic: '平假名和片假名都像“毛”字去掉撇（毛 mo），读 mo', sampleWord: 'もり', sampleReading: 'mori', sampleMeaning: '森林'),
    // や行（含 2 空位）
    KanaItem(hiragana: 'や', katakana: 'ヤ', romaji: 'ya', rowName: 'や行', group: 'seion', origin: '也', mnemonic: '平片假名都来自“也”字（呀 ya），读 ya', sampleWord: 'やま', sampleReading: 'yama', sampleMeaning: '山'),
    null,
    KanaItem(hiragana: 'ゆ', katakana: 'ユ', romaji: 'yu', rowName: 'や行', group: 'seion', origin: '由', mnemonic: '平假名像一条游动的小鱼（yu），片假名像温泉浴池门牌', sampleWord: 'ゆき', sampleReading: 'yuki', sampleMeaning: '雪'),
    null,
    KanaItem(hiragana: 'よ', katakana: 'ヨ', romaji: 'yo', rowName: 'や行', group: 'seion', origin: '与', mnemonic: '平假名像“上”字加小圈（哟 yo），片假名像倒写的 E', sampleWord: 'よる', sampleReading: 'yoru', sampleMeaning: '夜晚'),
    // ら行
    KanaItem(hiragana: 'ら', katakana: 'ラ', romaji: 'ra', rowName: 'ら行', group: 'seion', origin: '良', mnemonic: '平假名像数字 5 歪帽子，片假名像拉面碗（拉面 ramen），读 la', sampleWord: 'らいねん', sampleReading: 'rainen', sampleMeaning: '明年'),
    KanaItem(hiragana: 'り', katakana: 'リ', romaji: 'ri', rowName: 'ら行', group: 'seion', origin: '利', mnemonic: '平片假名都像“利”的立刀旁（利 li），读 li', sampleWord: 'りんご', sampleReading: 'ringo', sampleMeaning: '苹果'),
    KanaItem(hiragana: 'る', katakana: 'ル', romaji: 'ru', rowName: 'ら行', group: 'seion', origin: '留 / 流', mnemonic: '平假名像数字 3 结尾打个圈（留住），片假名像“儿”字，读 lu', sampleWord: 'るす', sampleReading: 'rusu', sampleMeaning: '不在家'),
    KanaItem(hiragana: 'れ', katakana: 'レ', romaji: 're', rowName: 'ら行', group: 'seion', origin: '礼', mnemonic: '平假名像“礼”字草书外翘，片假名像对勾，读 le', sampleWord: 'れきし', sampleReading: 'rekishi', sampleMeaning: '历史'),
    KanaItem(hiragana: 'ろ', katakana: 'ロ', romaji: 'ro', rowName: 'ら行', group: 'seion', origin: '呂', mnemonic: '平假名像数字 3 不打圈（对比 る），片假名就是“口”字，读 lo', sampleWord: 'ろく', sampleReading: 'roku', sampleMeaning: '六'),
    // わ行 + 拨音ん
    KanaItem(hiragana: 'わ', katakana: 'ワ', romaji: 'wa', rowName: 'わ行', group: 'seion', origin: '和', mnemonic: '平假名像“13”连在一起哇塞（wa），片假名像张大嘴“哇”', sampleWord: 'わたし', sampleReading: 'watashi', sampleMeaning: '我'),
    null,
    null,
    null,
    KanaItem(hiragana: 'を', katakana: 'ヲ', romaji: 'o (wo)', rowName: 'わ行', group: 'seion', origin: '遠 / 乎', mnemonic: '现代日语只作宾语助词，读音和 お 完全一样，读 o', sampleWord: 'みずをのむ', sampleReading: 'mizu o nomu', sampleMeaning: '喝水'),
    // 拨音
    KanaItem(hiragana: 'ん', katakana: 'ン', romaji: 'n', rowName: '拨音', group: 'seion', origin: '无 / 尔', mnemonic: '平假名就像英文字母 h/n，片假名两点像笑脸，鼻音轻哼“嗯”', sampleWord: 'にほん', sampleReading: 'nihon', sampleMeaning: '日本'),
  ];

  static List<KanaItem> get seionList =>
      seionGrid.whereType<KanaItem>().toList();

  /// 浊音 + 半浊音（25 音，5 行 × 5 列）
  static const List<KanaItem> dakuonList = [
    // が行
    KanaItem(hiragana: 'が', katakana: 'ガ', romaji: 'ga', rowName: 'が行', group: 'dakuon', origin: 'か + ゛', mnemonic: 'か 加两点变浊音，声带振动读 ga', sampleWord: 'がっこう', sampleReading: 'gakkou', sampleMeaning: '学校'),
    KanaItem(hiragana: 'ぎ', katakana: 'ギ', romaji: 'gi', rowName: 'が行', group: 'dakuon', origin: 'き + ゛', mnemonic: 'き 加两点变浊音，读 gi', sampleWord: 'ぎんこう', sampleReading: 'ginkou', sampleMeaning: '银行'),
    KanaItem(hiragana: 'ぐ', katakana: 'グ', romaji: 'gu', rowName: 'が行', group: 'dakuon', origin: 'く + ゛', mnemonic: 'く 加两点变浊音，读 gu', sampleWord: 'ぐあい', sampleReading: 'guai', sampleMeaning: '身体状况'),
    KanaItem(hiragana: 'げ', katakana: 'ゲ', romaji: 'ge', rowName: 'が行', group: 'dakuon', origin: 'け + ゛', mnemonic: 'け 加两点变浊音，读 ge', sampleWord: 'げんき', sampleReading: 'genki', sampleMeaning: '元气 / 健康'),
    KanaItem(hiragana: 'ご', katakana: 'ゴ', romaji: 'go', rowName: 'が行', group: 'dakuon', origin: 'こ + ゛', mnemonic: 'こ 加两点变浊音，读 go', sampleWord: 'ごはん', sampleReading: 'gohan', sampleMeaning: '米饭 / 饭菜'),
    // ざ行
    KanaItem(hiragana: 'ざ', katakana: 'ザ', romaji: 'za', rowName: 'ざ行', group: 'dakuon', origin: 'さ + ゛', mnemonic: 'さ 加两点变浊音，读 za', sampleWord: 'ざっし', sampleReading: 'zasshi', sampleMeaning: '杂志'),
    KanaItem(hiragana: 'じ', katakana: 'ジ', romaji: 'ji', rowName: 'ざ行', group: 'dakuon', origin: 'し + ゛', mnemonic: 'し 加两点变浊音，读“鸡”ji', sampleWord: 'じかん', sampleReading: 'jikan', sampleMeaning: '时间'),
    KanaItem(hiragana: 'ず', katakana: 'ズ', romaji: 'zu', rowName: 'ざ行', group: 'dakuon', origin: 'す + ゛', mnemonic: 'す 加两点变浊音，读 zu', sampleWord: 'ちず', sampleReading: 'chizu', sampleMeaning: '地图'),
    KanaItem(hiragana: 'ぜ', katakana: 'ゼ', romaji: 'ze', rowName: 'ざ行', group: 'dakuon', origin: 'せ + ゛', mnemonic: 'せ 加两点变浊音，读 ze', sampleWord: 'ぜんぶ', sampleReading: 'zenbu', sampleMeaning: '全部'),
    KanaItem(hiragana: 'ぞ', katakana: 'ゾ', romaji: 'zo', rowName: 'ざ行', group: 'dakuon', origin: 'そ + ゛', mnemonic: 'そ 加两点变浊音，读 zo', sampleWord: 'かぞく', sampleReading: 'kazoku', sampleMeaning: '家人'),
    // だ行
    KanaItem(hiragana: 'だ', katakana: 'ダ', romaji: 'da', rowName: 'だ行', group: 'dakuon', origin: 'た + ゛', mnemonic: 'た 加两点变浊音，读 da', sampleWord: 'だいがく', sampleReading: 'daigaku', sampleMeaning: '大学'),
    KanaItem(hiragana: 'ぢ', katakana: 'ヂ', romaji: 'ji', rowName: 'だ行', group: 'dakuon', origin: 'ち + ゛', mnemonic: '读音与 じ 相同 (ji)，极少出现', sampleWord: 'はなぢ', sampleReading: 'hanaji', sampleMeaning: '鼻血'),
    KanaItem(hiragana: 'づ', katakana: 'ヅ', romaji: 'zu', rowName: 'だ行', group: 'dakuon', origin: 'つ + ゛', mnemonic: '读音与 ず 相同 (zu)，多见于连浊', sampleWord: 'つづく', sampleReading: 'tsuzuku', sampleMeaning: '继续'),
    KanaItem(hiragana: 'で', katakana: 'デ', romaji: 'de', rowName: 'だ行', group: 'dakuon', origin: 'て + ゛', mnemonic: 'て 加两点变浊音，常用助词 で', sampleWord: 'でんしゃ', sampleReading: 'densha', sampleMeaning: '电车'),
    KanaItem(hiragana: 'ど', katakana: 'ド', romaji: 'do', rowName: 'だ行', group: 'dakuon', origin: 'と + ゛', mnemonic: 'と 加两点变浊音，读 do', sampleWord: 'どこ', sampleReading: 'doko', sampleMeaning: '哪里'),
    // ば行
    KanaItem(hiragana: 'ば', katakana: 'バ', romaji: 'ba', rowName: 'ば行', group: 'dakuon', origin: 'は + ゛', mnemonic: 'は 加两点变浊音，读 ba', sampleWord: 'バス', sampleReading: 'basu', sampleMeaning: '公交车'),
    KanaItem(hiragana: 'び', katakana: 'ビ', romaji: 'bi', rowName: 'ば行', group: 'dakuon', origin: 'ひ + ゛', mnemonic: 'ひ 加两点变浊音，读 bi', sampleWord: 'びょういん', sampleReading: 'byouin', sampleMeaning: '医院'),
    KanaItem(hiragana: 'ぶ', katakana: 'ブ', romaji: 'bu', rowName: 'ば行', group: 'dakuon', origin: 'ふ + ゛', mnemonic: 'ふ 加两点变浊音，读 bu', sampleWord: 'ぶたにく', sampleReading: 'butaniku', sampleMeaning: '猪肉'),
    KanaItem(hiragana: 'べ', katakana: 'ベ', romaji: 'be', rowName: 'ば行', group: 'dakuon', origin: 'へ + ゛', mnemonic: 'へ 加两点变浊音，读 be', sampleWord: 'べんきょう', sampleReading: 'benkyou', sampleMeaning: '学习'),
    KanaItem(hiragana: 'ぼ', katakana: 'ボ', romaji: 'bo', rowName: 'ば行', group: 'dakuon', origin: 'ほ + ゛', mnemonic: 'ほ 加两点变浊音，读 bo', sampleWord: 'ぼうし', sampleReading: 'boushi', sampleMeaning: '帽子'),
    // ぱ行（半浊音）
    KanaItem(hiragana: 'ぱ', katakana: 'パ', romaji: 'pa', rowName: 'ぱ行', group: 'dakuon', origin: 'は + ゜', mnemonic: 'は 加小圆圈变爆破半浊音 pa', sampleWord: 'パン', sampleReading: 'pan', sampleMeaning: '面包'),
    KanaItem(hiragana: 'ぴ', katakana: 'ピ', romaji: 'pi', rowName: 'ぱ行', group: 'dakuon', origin: 'ひ + ゜', mnemonic: 'ひ 加小圆圈变半浊音 pi', sampleWord: 'えんぴつ', sampleReading: 'enpitsu', sampleMeaning: '铅笔'),
    KanaItem(hiragana: 'ぷ', katakana: 'プ', romaji: 'pu', rowName: 'ぱ行', group: 'dakuon', origin: 'ふ + ゜', mnemonic: 'ふ 加小圆圈变半浊音 pu', sampleWord: 'プレゼント', sampleReading: 'purezento', sampleMeaning: '礼物'),
    KanaItem(hiragana: 'ぺ', katakana: 'ペ', romaji: 'pe', rowName: 'ぱ行', group: 'dakuon', origin: 'へ + ゜', mnemonic: 'へ 加小圆圈变半浊音 pe', sampleWord: 'ペン', sampleReading: 'pen', sampleMeaning: '钢笔'),
    KanaItem(hiragana: 'ぽ', katakana: 'ポ', romaji: 'po', rowName: 'ぱ行', group: 'dakuon', origin: 'ほ + ゜', mnemonic: 'ほ 加小圆圈变半浊音 po', sampleWord: 'さんぽ', sampleReading: 'sanpo', sampleMeaning: '散步'),
  ];

  /// 拗音表（33 音，11 行 × 3 列：い段假名 + 小 ゃ / ゅ / ょ 拼成 1 拍）
  static const List<KanaItem> yoonList = [
    KanaItem(hiragana: 'きゃ', katakana: 'キャ', romaji: 'kya', rowName: 'きゃ行', group: 'yoon', origin: 'き + ゃ', mnemonic: 'き 与小 ゃ 快速滑读成 1 拍 kya', sampleWord: 'きゃく', sampleReading: 'kyaku', sampleMeaning: '客人'),
    KanaItem(hiragana: 'きゅ', katakana: 'キュ', romaji: 'kyu', rowName: 'きゃ行', group: 'yoon', origin: 'き + ゅ', mnemonic: 'き 与小 ゅ 快速滑读成 1 拍 kyu', sampleWord: 'きゅう', sampleReading: 'kyuu', sampleMeaning: '九'),
    KanaItem(hiragana: 'きょ', katakana: 'キョ', romaji: 'kyo', rowName: 'きゃ行', group: 'yoon', origin: 'き + ょ', mnemonic: 'き 与小 ょ 快速滑读成 1 拍 kyo', sampleWord: 'きょう', sampleReading: 'kyou', sampleMeaning: '今天'),
    KanaItem(hiragana: 'しゃ', katakana: 'シャ', romaji: 'sha', rowName: 'しゃ行', group: 'yoon', origin: 'し + ゃ', mnemonic: 'し + 小 ゃ 合成 1 拍 sha', sampleWord: 'しゃしん', sampleReading: 'shashin', sampleMeaning: '照片'),
    KanaItem(hiragana: 'しゅ', katakana: 'シュ', romaji: 'shu', rowName: 'しゃ行', group: 'yoon', origin: 'し + ゅ', mnemonic: 'し + 小 ゅ 合成 1 拍 shu', sampleWord: 'しゅみ', sampleReading: 'shumi', sampleMeaning: '兴趣爱好'),
    KanaItem(hiragana: 'しょ', katakana: 'ショ', romaji: 'sho', rowName: 'しゃ行', group: 'yoon', origin: 'し + ょ', mnemonic: 'し + 小 ょ 合成 1 拍 sho', sampleWord: 'しょくじ', sampleReading: 'shokuji', sampleMeaning: '用餐'),
    KanaItem(hiragana: 'ちゃ', katakana: 'チャ', romaji: 'cha', rowName: 'ちゃ行', group: 'yoon', origin: 'ち + ゃ', mnemonic: 'ち + 小 ゃ 合成 1 拍 cha', sampleWord: 'おちゃ', sampleReading: 'ocha', sampleMeaning: '茶'),
    KanaItem(hiragana: 'ちゅ', katakana: 'チュ', romaji: 'chu', rowName: 'ちゃ行', group: 'yoon', origin: 'ち + ゅ', mnemonic: 'ち + 小 ゅ 合成 1 拍 chu', sampleWord: 'ちゅうごく', sampleReading: 'chuugoku', sampleMeaning: '中国'),
    KanaItem(hiragana: 'ちょ', katakana: 'チョ', romaji: 'cho', rowName: 'ちゃ行', group: 'yoon', origin: 'ち + ょ', mnemonic: 'ち + 小 ょ 合成 1 拍 cho', sampleWord: 'ちょっと', sampleReading: 'chotto', sampleMeaning: '稍微 / 一下'),
    KanaItem(hiragana: 'にゃ', katakana: 'ニャ', romaji: 'nya', rowName: 'にゃ行', group: 'yoon', origin: 'に + ゃ', mnemonic: 'に + 小 ゃ 合成 1 拍 nya（猫咪喵）', sampleWord: 'にゃんこ', sampleReading: 'nyanko', sampleMeaning: '小猫咪'),
    KanaItem(hiragana: 'にゅ', katakana: 'ニュ', romaji: 'nyu', rowName: 'にゃ行', group: 'yoon', origin: 'に + ゅ', mnemonic: 'に + 小 ゅ 合成 1 拍 nyu', sampleWord: 'ぎゅうにゅう', sampleReading: 'gyuunyuu', sampleMeaning: '牛奶'),
    KanaItem(hiragana: 'にょ', katakana: 'ニョ', romaji: 'nyo', rowName: 'にゃ行', group: 'yoon', origin: 'に + ょ', mnemonic: 'に + 小 ょ 合成 1 拍 nyo', sampleWord: 'にょうぼう', sampleReading: 'nyoubou', sampleMeaning: '妻子'),
    KanaItem(hiragana: 'ひゃ', katakana: 'ヒャ', romaji: 'hya', rowName: 'ひゃ行', group: 'yoon', origin: 'ひ + ゃ', mnemonic: 'ひ + 小 ゃ 合成 1 拍 hya', sampleWord: 'ひゃく', sampleReading: 'hyaku', sampleMeaning: '一百'),
    KanaItem(hiragana: 'ひゅ', katakana: 'ヒュ', romaji: 'hyu', rowName: 'ひゃ行', group: 'yoon', origin: 'ひ + ゅ', mnemonic: 'ひ + 小 ゅ 合成 1 拍 hyu', sampleWord: 'ひゅうが', sampleReading: 'hyuuga', sampleMeaning: '向阳处'),
    KanaItem(hiragana: 'ひょ', katakana: 'ヒョ', romaji: 'hyo', rowName: 'ひゃ行', group: 'yoon', origin: 'ひ + ょ', mnemonic: 'ひ + 小 ょ 合成 1 拍 hyo', sampleWord: 'ひょうか', sampleReading: 'hyouka', sampleMeaning: '评价'),
    KanaItem(hiragana: 'みゃ', katakana: 'ミャ', romaji: 'mya', rowName: 'みゃ行', group: 'yoon', origin: 'み + ゃ', mnemonic: 'み + 小 ゃ 合成 1 拍 mya', sampleWord: 'みゃく', sampleReading: 'myaku', sampleMeaning: '脉搏'),
    KanaItem(hiragana: 'みゅ', katakana: 'ミュ', romaji: 'myu', rowName: 'みゃ行', group: 'yoon', origin: 'み + ゅ', mnemonic: 'み + 小 ゅ 合成 1 拍 myu', sampleWord: 'ミュージック', sampleReading: 'myuujikku', sampleMeaning: '音乐'),
    KanaItem(hiragana: 'みょ', katakana: 'ミョ', romaji: 'myo', rowName: 'みゃ行', group: 'yoon', origin: 'み + ょ', mnemonic: 'み + 小 ょ 合成 1 拍 myo', sampleWord: 'みょうじ', sampleReading: 'myouji', sampleMeaning: '姓氏'),
    KanaItem(hiragana: 'りゃ', katakana: 'リャ', romaji: 'rya', rowName: 'りゃ行', group: 'yoon', origin: 'り + ゃ', mnemonic: 'り + 小 ゃ 合成 1 拍 rya', sampleWord: 'りゃくご', sampleReading: 'ryakugo', sampleMeaning: '缩略语'),
    KanaItem(hiragana: 'りゅ', katakana: 'リュ', romaji: 'ryu', rowName: 'りゃ行', group: 'yoon', origin: 'り + ゅ', mnemonic: 'り + 小 ゅ 合成 1 拍 ryu', sampleWord: 'りゅうがく', sampleReading: 'ryuugaku', sampleMeaning: '留学'),
    KanaItem(hiragana: 'りょ', katakana: 'リョ', romaji: 'ryo', rowName: 'りゃ行', group: 'yoon', origin: 'り + ょ', mnemonic: 'り + 小 ょ 合成 1 拍 ryo', sampleWord: 'りょこう', sampleReading: 'ryokou', sampleMeaning: '旅行'),
    KanaItem(hiragana: 'ぎゃ', katakana: 'ギャ', romaji: 'gya', rowName: 'ぎゃ行', group: 'yoon', origin: 'ぎ + ゃ', mnemonic: 'ぎ + 小 ゃ 合成 1 拍 gya', sampleWord: 'ぎゃく', sampleReading: 'gyaku', sampleMeaning: '相反'),
    KanaItem(hiragana: 'ぎゅ', katakana: 'ギュ', romaji: 'gyu', rowName: 'ぎゃ行', group: 'yoon', origin: 'ぎ + ゅ', mnemonic: 'ぎ + 小 ゅ 合成 1 拍 gyu', sampleWord: 'ぎゅうにく', sampleReading: 'gyuuniku', sampleMeaning: '牛肉'),
    KanaItem(hiragana: 'ぎょ', katakana: 'ギョ', romaji: 'gyo', rowName: 'ぎゃ行', group: 'yoon', origin: 'ぎ + ょ', mnemonic: 'ぎ + 小 ょ 合成 1 拍 gyo', sampleWord: 'ぎょうざ', sampleReading: 'gyouza', sampleMeaning: '饺子'),
    KanaItem(hiragana: 'じゃ', katakana: 'ジャ', romaji: 'ja', rowName: 'じゃ行', group: 'yoon', origin: 'じ + ゃ', mnemonic: 'じ + 小 ゃ 合成 1 拍 ja', sampleWord: 'じゃあね', sampleReading: 'jaane', sampleMeaning: '那再见咯'),
    KanaItem(hiragana: 'じゅ', katakana: 'ジュ', romaji: 'ju', rowName: 'じゃ行', group: 'yoon', origin: 'じ + ゅ', mnemonic: 'じ + 小 ゅ 合成 1 拍 ju', sampleWord: 'じゅぎょう', sampleReading: 'jugyou', sampleMeaning: '上课 / 课程'),
    KanaItem(hiragana: 'じょ', katakana: 'ジョ', romaji: 'jo', rowName: 'じゃ行', group: 'yoon', origin: 'じ + ょ', mnemonic: 'じ + 小 ょ 合成 1 拍 jo', sampleWord: 'じょうず', sampleReading: 'jouzu', sampleMeaning: '擅长 / 厉害'),
    KanaItem(hiragana: 'びゃ', katakana: 'ビャ', romaji: 'bya', rowName: 'びゃ行', group: 'yoon', origin: 'び + ゃ', mnemonic: 'び + 小 ゃ 合成 1 拍 bya', sampleWord: 'さんびゃく', sampleReading: 'sanbyaku', sampleMeaning: '三百'),
    KanaItem(hiragana: 'びゅ', katakana: 'ビュ', romaji: 'byu', rowName: 'びゃ行', group: 'yoon', origin: 'び + ゅ', mnemonic: 'び + 小 ゅ 合成 1 拍 byu', sampleWord: 'インタビュー', sampleReading: 'intabyuu', sampleMeaning: '采访'),
    KanaItem(hiragana: 'びょ', katakana: 'ビョ', romaji: 'byo', rowName: 'びゃ行', group: 'yoon', origin: 'び + ょ', mnemonic: 'び + 小 ょ 合成 1 拍 byo', sampleWord: 'びょういん', sampleReading: 'byouin', sampleMeaning: '医院'),
    KanaItem(hiragana: 'ぴゃ', katakana: 'ピャ', romaji: 'pya', rowName: 'ぴゃ行', group: 'yoon', origin: 'ぴ + ゃ', mnemonic: 'ぴ + 小 ゃ 合成 1 拍 pya', sampleWord: 'ろっぴゃく', sampleReading: 'roppyaku', sampleMeaning: '六百'),
    KanaItem(hiragana: 'ぴゅ', katakana: 'ピュ', romaji: 'pyu', rowName: 'ぴゃ行', group: 'yoon', origin: 'ぴ + ゅ', mnemonic: 'ぴ + 小 ゅ 合成 1 拍 pyu', sampleWord: 'コンピュータ', sampleReading: 'konpyuuta', sampleMeaning: '电脑'),
    KanaItem(hiragana: 'ぴょ', katakana: 'ピョ', romaji: 'pyo', rowName: 'ぴゃ行', group: 'yoon', origin: 'ぴ + ょ', mnemonic: 'ぴ + 小 ょ 合成 1 拍 pyo', sampleWord: 'はっぴょう', sampleReading: 'happyou', sampleMeaning: '发表 / 汇报'),
  ];

  static List<KanaItem> get allKana => [...seionList, ...dakuonList, ...yoonList];

  /// 3 大特殊发音规则（3 分钟通关）
  static const List<JapaneseGrammarTip> pronunciationRules = [
    JapaneseGrammarTip(
      title: '长音（拖长一拍，意思完全不同！）',
      badge: '发音法则 1',
      rule: '平假名里出现 おう / えい / ああ 等组合，或片假名里出现「ー」时，把前一个元音拉长一拍。比如 おばさん(阿姨) vs おばあさん(奶奶)。',
      exampleJa: 'おかあさん / コーヒー',
      exampleReading: 'okaasan / koohii',
      exampleZh: '妈妈 / 咖啡',
    ),
    JapaneseGrammarTip(
      title: '促音（小 っ：憋住气停顿一拍！）',
      badge: '发音法则 2',
      rule: '看到个头偏小的「っ / ッ」时不发声，而是突然收声停顿 1 拍再爆破读出后面的辅音。比如 きて(来) vs きって(邮票)。',
      exampleJa: 'ちょっとまってください',
      exampleReading: 'chotto matte kudasai',
      exampleZh: '请稍微等一下',
    ),
    JapaneseGrammarTip(
      title: '拨音（ん / ン：鼻音占满一拍）',
      badge: '发音法则 3',
      rule: 'ん 单独占 1 拍，轻闭口或舌抵上颚发柔和鼻音。注意不要吞掉这一拍，比如 にほん(日本) 是 3 拍 ni-ho-n。',
      exampleJa: 'こんばんは / かんぱい',
      exampleReading: 'konbanwa / kanpai',
      exampleZh: '晚上好 / 干杯',
    ),
  ];

  /// 6 大核心助词极简口诀（零基础看懂 80% 简单句）
  static const List<JapaneseGrammarTip> coreParticles = [
    JapaneseGrammarTip(
      title: 'は (读 wa) —— 话题主角标记',
      badge: '关于…',
      rule: '提示“接下来我要说的是谁/什么”。作助词时虽然写作 は，但固定读作 wa！',
      exampleJa: 'わたしは がくせいです。',
      exampleReading: 'watashi wa gakusei desu.',
      exampleZh: '我是学生。',
    ),
    JapaneseGrammarTip(
      title: 'の (no) —— 相当于中文的“的”',
      badge: '所属 / 修饰',
      rule: 'A の B 就是“A 的 B”，几乎和中文语序完全一致，零基础最友好！',
      exampleJa: 'にほんの おりょうり',
      exampleReading: 'nihon no oryouri',
      exampleZh: '日本的料理',
    ),
    JapaneseGrammarTip(
      title: 'を (读 o) —— 动作的对象（宾语）',
      badge: '把 / 吃…',
      rule: '放在名词后面，表示后面的动词作用在它身上（日语动词放句尾）。',
      exampleJa: 'すしを たべます。',
      exampleReading: 'sushi o tabemasu.',
      exampleZh: '吃寿司。',
    ),
    JapaneseGrammarTip(
      title: 'に (ni) —— 时间点 / 目的地',
      badge: '在某时 / 去某地',
      rule: '接在具体时间（7点）或移动目的地（日本、学校）后面。',
      exampleJa: 'あした とうきょうに いきます。',
      exampleReading: 'ashita toukyou ni ikimasu.',
      exampleZh: '明天去东京。',
    ),
    JapaneseGrammarTip(
      title: 'で (de) —— 动作场所 / 交通工具',
      badge: '在某地做 / 乘…',
      rule: '表示“在某个地点干某事”或“用某种工具/语言”。',
      exampleJa: 'でんしゃで かいしゃに いきます。',
      exampleReading: 'densha de kaisha ni ikimasu.',
      exampleZh: '坐电车去公司。',
    ),
    JapaneseGrammarTip(
      title: 'が (ga) —— 强调主语 / 喜欢与能力',
      badge: '正是… / 喜欢',
      rule: '配合 すき(喜欢)、わかります(懂)、あります(有) 使用，标出你喜欢或拥有的对象。',
      exampleJa: 'アニメが だいすきです。',
      exampleReading: 'anime ga daisuki desu.',
      exampleZh: '我超级喜欢动漫。',
    ),
  ];

  /// 零基础生存高频 50 句（5 大场景 × 10 句，每句带假名/罗马音/中文）
  static const List<JapaneseSurvivalPhrase> survivalPhrases = [
    // 1. 日常问候（10句）
    JapaneseSurvivalPhrase(category: '日常问候', japanese: 'おはようございます', reading: 'おはようございます', romaji: 'ohayou gozaimasu', chinese: '早上好（敬语）'),
    JapaneseSurvivalPhrase(category: '日常问候', japanese: 'こんにちは', reading: 'こんにちは', romaji: 'konnichiwa', chinese: '你好（白天常用）'),
    JapaneseSurvivalPhrase(category: '日常问候', japanese: 'こんばんは', reading: 'こんばんは', romaji: 'konbanwa', chinese: '晚上好'),
    JapaneseSurvivalPhrase(category: '日常问候', japanese: 'おやすみなさい', reading: 'おやすみなさい', romaji: 'oyasuminasai', chinese: '晚安'),
    JapaneseSurvivalPhrase(category: '日常问候', japanese: 'ありがとうございます', reading: 'ありがとうございます', romaji: 'arigatou gozaimasu', chinese: '非常感谢'),
    JapaneseSurvivalPhrase(category: '日常问候', japanese: 'どういたしまして', reading: 'どういたしまして', romaji: 'dou itashimashite', chinese: '不客气'),
    JapaneseSurvivalPhrase(category: '日常问候', japanese: 'すみません', reading: 'すみません', romaji: 'sumimasen', chinese: '不好意思 / 打扰一下 / 请问'),
    JapaneseSurvivalPhrase(category: '日常问候', japanese: 'ごめんなさい', reading: 'ごめんなさい', romaji: 'gomennasai', chinese: '对不起（较真诚的道歉）'),
    JapaneseSurvivalPhrase(category: '日常问候', japanese: 'お疲れ様です', reading: 'おつかれさまです', romaji: 'otsukaresama desu', chinese: '辛苦了（职场/日常万能句）'),
    JapaneseSurvivalPhrase(category: '日常问候', japanese: 'また明日', reading: 'またあした', romaji: 'mata ashita', chinese: '明天见'),

    // 2. 自我介绍与交流（10句）
    JapaneseSurvivalPhrase(category: '自我介绍', japanese: 'はじめまして', reading: 'はじめまして', romaji: 'hajimemashite', chinese: '初次见面'),
    JapaneseSurvivalPhrase(category: '自我介绍', japanese: 'よろしくお願いします', reading: 'よろしくおねがいします', romaji: 'yoroshiku onegaishimasu', chinese: '请多多关照'),
    JapaneseSurvivalPhrase(category: '自我介绍', japanese: '中国から来ました', reading: 'ちゅうごくからきました', romaji: 'chuugoku kara kimashita', chinese: '我来自中国'),
    JapaneseSurvivalPhrase(category: '自我介绍', japanese: '日本語を勉強しています', reading: 'にほんごをべんきょうしています', romaji: 'nihongo o benkyou shite imasu', chinese: '我正在学习日语'),
    JapaneseSurvivalPhrase(category: '自我介绍', japanese: '少しだけわかります', reading: 'すこしだけわかります', romaji: 'sukoshi dake wakarimasu', chinese: '我只听懂一点点'),
    JapaneseSurvivalPhrase(category: '自我介绍', japanese: 'もう一度お願いします', reading: 'もういちどおねがいします', romaji: 'mou ichido onegaishimasu', chinese: '请再说一遍'),
    JapaneseSurvivalPhrase(category: '自我介绍', japanese: 'ゆっくり話してください', reading: 'ゆっくりはなしてください', romaji: 'yukkuri hanashite kudasai', chinese: '请说慢一点'),
    JapaneseSurvivalPhrase(category: '自我介绍', japanese: 'これは日本語で何ですか', reading: 'これはにほんごでなんですか', romaji: 'kore wa nihongo de nan desu ka', chinese: '这个用日语怎么说？'),
    JapaneseSurvivalPhrase(category: '自我介绍', japanese: 'お元気ですか', reading: 'おげんきですか', romaji: 'ogenki desu ka', chinese: '你最近好吗？'),
    JapaneseSurvivalPhrase(category: '自我介绍', japanese: 'はい、元気です', reading: 'はい、げんきです', romaji: 'hai, genki desu', chinese: '是的，我很好'),

    // 3. 美食点餐（10句）
    JapaneseSurvivalPhrase(category: '美食点餐', japanese: 'メニューをください', reading: 'メニューをください', romaji: 'menyuu o kudasai', chinese: '请给我菜单'),
    JapaneseSurvivalPhrase(category: '美食点餐', japanese: 'おすすめは何ですか', reading: 'おすすめはなんですか', romaji: 'osusume wa nan desu ka', chinese: '有什么推荐菜吗？'),
    JapaneseSurvivalPhrase(category: '美食点餐', japanese: 'これを一つお願いします', reading: 'これをひとつおねがいします', romaji: 'kore o hitotsu onegaishimasu', chinese: '请给我来一份这个'),
    JapaneseSurvivalPhrase(category: '美食点餐', japanese: 'お水をください', reading: 'おみずをください', romaji: 'omizu o kudasai', chinese: '请给我一杯水'),
    JapaneseSurvivalPhrase(category: '美食点餐', japanese: 'いただきます', reading: 'いただきます', romaji: 'itadakimasu', chinese: '我开动了（餐前礼仪）'),
    JapaneseSurvivalPhrase(category: '美食点餐', japanese: 'とても美味しいです', reading: 'とてもおいしいです', romaji: 'totemo oishii desu', chinese: '非常好吃！'),
    JapaneseSurvivalPhrase(category: '美食点餐', japanese: 'ごちそうさまでした', reading: 'ごちそうさまでした', romaji: 'gochisousama deshita', chinese: '多谢款待（餐后礼仪）'),
    JapaneseSurvivalPhrase(category: '美食点餐', japanese: 'お会計お願いします', reading: 'おかいけいおねがいします', romaji: 'okaikei onegaishimasu', chinese: '麻烦结账'),
    JapaneseSurvivalPhrase(category: '美食点餐', japanese: '持ち帰りできますか', reading: 'もちかえりできますか', romaji: 'mochikaeri dekimasu ka', chinese: '可以打包带走吗？'),
    JapaneseSurvivalPhrase(category: '美食点餐', japanese: '辛くないものはありますか', reading: 'からくないものはありますか', romaji: 'karakunai mono wa arimasu ka', chinese: '有不辣的菜吗？'),

    // 4. 交通购物（10句）
    JapaneseSurvivalPhrase(category: '交通购物', japanese: 'これはいくらですか', reading: 'これはいくらですか', romaji: 'kore wa ikura desu ka', chinese: '这个多少钱？'),
    JapaneseSurvivalPhrase(category: '交通购物', japanese: 'カードは使えますか', reading: 'カードはつかえますか', romaji: 'kaado wa tsukaemasu ka', chinese: '可以刷卡吗？'),
    JapaneseSurvivalPhrase(category: '交通购物', japanese: '免税できますか', reading: 'めんぜいできますか', romaji: 'menzei dekimasu ka', chinese: '可以免税吗？'),
    JapaneseSurvivalPhrase(category: '交通购物', japanese: '袋はいりません', reading: 'ふくろはいりません', romaji: 'fukuro wa irimasen', chinese: '不需要购物袋'),
    JapaneseSurvivalPhrase(category: '交通购物', japanese: 'トイレはどこですか', reading: 'トイレはどこですか', romaji: 'toire wa doko desu ka', chinese: '洗手间在哪里？'),
    JapaneseSurvivalPhrase(category: '交通购物', japanese: '駅はどこですか', reading: 'えきはどこですか', romaji: 'eki wa doko desu ka', chinese: '车站在哪里？'),
    JapaneseSurvivalPhrase(category: '交通购物', japanese: 'ここで降ります', reading: 'ここでおります', romaji: 'koko de orimasu', chinese: '我在这里下车'),
    JapaneseSurvivalPhrase(category: '交通购物', japanese: '写真を撮ってもいいですか', reading: 'しゃしんをとってもいいですか', romaji: 'shashin o totte mo ii desu ka', chinese: '我可以拍照吗？'),
    JapaneseSurvivalPhrase(category: '交通购物', japanese: '試着してもいいですか', reading: 'しちゃくしてもいいですか', romaji: 'shichaku shite mo ii desu ka', chinese: '我可以试穿一下吗？'),
    JapaneseSurvivalPhrase(category: '交通购物', japanese: '助けてください', reading: 'たすけてください', romaji: 'tasukete kudasai', chinese: '请帮帮我'),

    // 5. 聊天与动漫高频（10句）
    JapaneseSurvivalPhrase(category: '高频实用', japanese: '大丈夫です', reading: 'だいじょうぶです', romaji: 'daijoubu desu', chinese: '没关系 / 不要紧 / 不用啦'),
    JapaneseSurvivalPhrase(category: '高频实用', japanese: 'なるほど', reading: 'なるほど', romaji: 'naruhodo', chinese: '原来如此'),
    JapaneseSurvivalPhrase(category: '高频实用', japanese: 'すごいですね', reading: 'すごいですね', romaji: 'sugoi desu ne', chinese: '好厉害啊！'),
    JapaneseSurvivalPhrase(category: '高频实用', japanese: '本当ですか', reading: 'ほんとうですか', romaji: 'hontou desu ka', chinese: '真的吗？'),
    JapaneseSurvivalPhrase(category: '高频实用', japanese: 'ちょっと待ってください', reading: 'ちょっとまってください', romaji: 'chotto matte kudasai', chinese: '请稍微等一下'),
    JapaneseSurvivalPhrase(category: '高频实用', japanese: 'わかりました', reading: 'わかりました', romaji: 'wakarimashita', chinese: '我明白了 / 好的'),
    JapaneseSurvivalPhrase(category: '高频实用', japanese: 'わかりません', reading: 'わかりません', romaji: 'wakarimasen', chinese: '我不明白 / 不知道'),
    JapaneseSurvivalPhrase(category: '高频实用', japanese: '頑張ってください', reading: 'がんばってください', romaji: 'ganbatte kudasai', chinese: '请加油！'),
    JapaneseSurvivalPhrase(category: '高频实用', japanese: '嬉しいです', reading: 'うれしいです', romaji: 'ureshii desu', chinese: '我很开心'),
    JapaneseSurvivalPhrase(category: '高频实用', japanese: '楽しいです', reading: 'たのしいです', romaji: 'tanoshii desu', chinese: '好有趣 / 很愉快'),
  ];
}
