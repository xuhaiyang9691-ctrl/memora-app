import 'package:flutter/material.dart';

import '../models/vocab_card.dart';
import '../state/app_scope.dart';

/// 添加或编辑单词卡片的底部表单
Future<bool?> showCardFormDialog(
  BuildContext context, {
  required String deckId,
  VocabCard? existing,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _CardFormSheet(deckId: deckId, existing: existing),
  );
}

class _CardFormSheet extends StatefulWidget {
  final String deckId;
  final VocabCard? existing;

  const _CardFormSheet({required this.deckId, this.existing});

  @override
  State<_CardFormSheet> createState() => _CardFormSheetState();
}

class _CardFormSheetState extends State<_CardFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _wordCtrl;
  late final TextEditingController _phoneticCtrl;
  late final TextEditingController _posCtrl;
  late final TextEditingController _meaningCtrl;
  late final TextEditingController _exampleCtrl;
  late final TextEditingController _exampleZhCtrl;
  late final TextEditingController _noteCtrl;
  late final TextEditingController _tagsCtrl;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _wordCtrl = TextEditingController(text: e?.word ?? '');
    _phoneticCtrl = TextEditingController(text: e?.phonetic ?? '');
    _posCtrl = TextEditingController(text: e?.partOfSpeech ?? '');
    _meaningCtrl = TextEditingController(text: e?.meaning ?? '');
    _exampleCtrl = TextEditingController(text: e?.example ?? '');
    _exampleZhCtrl = TextEditingController(text: e?.exampleTranslation ?? '');
    _noteCtrl = TextEditingController(text: e?.note ?? '');
    _tagsCtrl = TextEditingController(text: e?.tags.join(', ') ?? '');
  }

  @override
  void dispose() {
    _wordCtrl.dispose();
    _phoneticCtrl.dispose();
    _posCtrl.dispose();
    _meaningCtrl.dispose();
    _exampleCtrl.dispose();
    _exampleZhCtrl.dispose();
    _noteCtrl.dispose();
    _tagsCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final store = AppScope.read(context);
    final tags = _tagsCtrl.text
        .split(RegExp(r'[,，;；]'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();

    if (widget.existing == null) {
      await store.addCard(
        deckId: widget.deckId,
        word: _wordCtrl.text,
        phonetic: _phoneticCtrl.text,
        partOfSpeech: _posCtrl.text,
        meaning: _meaningCtrl.text,
        example: _exampleCtrl.text,
        exampleTranslation: _exampleZhCtrl.text,
        note: _noteCtrl.text,
        tags: tags,
      );
    } else {
      await store.updateCard(
        widget.existing!.copyWith(
          word: _wordCtrl.text.trim(),
          phonetic: _phoneticCtrl.text.trim(),
          partOfSpeech: _posCtrl.text.trim(),
          meaning: _meaningCtrl.text.trim(),
          example: _exampleCtrl.text.trim(),
          exampleTranslation: _exampleZhCtrl.text.trim(),
          note: _noteCtrl.text.trim(),
          tags: tags,
        ),
      );
    }

    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isEditing = widget.existing != null;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isEditing ? '编辑单词卡片' : '添加新卡片',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _wordCtrl,
                decoration: const InputDecoration(
                  labelText: '单词 / 词条 *',
                  hintText: '例如：resilient 或 習慣',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '请输入单词或词条' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _phoneticCtrl,
                      decoration: const InputDecoration(
                        labelText: '音标 / 假名注音',
                        hintText: '/rɪˈzɪliənt/ 或 しゅうかん',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _posCtrl,
                      decoration: const InputDecoration(
                        labelText: '词性',
                        hintText: 'n. / adj. / 动1',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _meaningCtrl,
                decoration: const InputDecoration(
                  labelText: '中文释义 *',
                  hintText: '例如：有韧性的；能迅速恢复的',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '请输入中文释义' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _exampleCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: '外语例句',
                  hintText: '可选，支持例句语音朗读',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _exampleZhCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: '例句中文翻译',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: '助记 / 个人笔记',
                  hintText: '词根词缀、近义词辨析等',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _tagsCtrl,
                decoration: const InputDecoration(
                  labelText: '标签（用逗号分隔）',
                  hintText: '例如：高频, 雅思, 写作',
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(isEditing ? '保存卡片' : '添加到词库'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
