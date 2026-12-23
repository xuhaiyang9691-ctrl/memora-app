import 'package:flutter/material.dart';

import '../models/vocab_card.dart';
import '../models/vocab_deck.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';

/// 新建或编辑词库的底部表单对话框
Future<VocabDeck?> showDeckFormDialog(
  BuildContext context, {
  VocabDeck? existing,
}) {
  return showModalBottomSheet<VocabDeck>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _DeckFormSheet(existing: existing),
  );
}

class _DeckFormSheet extends StatefulWidget {
  final VocabDeck? existing;

  const _DeckFormSheet({this.existing});

  @override
  State<_DeckFormSheet> createState() => _DeckFormSheetState();
}

class _DeckFormSheetState extends State<_DeckFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late DeckLanguage _language;
  late DeckCategory _category;
  late int _colorValue;
  late String _iconKey;

  static const _iconOptions = [
    'book',
    'auto_awesome',
    'chat_bubble',
    'work',
    'school',
    'translate',
    'flight',
    'star',
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _descController = TextEditingController(text: e?.description ?? '');
    _language = e?.language ?? DeckLanguage.english;
    _category = e?.category ?? DeckCategory.custom;
    _colorValue = e?.colorValue ?? AppTheme.deckColorPalette.first;
    _iconKey = e?.iconKey ?? 'book';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final store = AppScope.read(context);
    if (widget.existing == null) {
      final created = await store.addDeck(
        name: _nameController.text,
        description: _descController.text,
        language: _language,
        category: _category,
        colorValue: _colorValue,
        iconKey: _iconKey,
      );
      if (mounted) Navigator.of(context).pop(created);
    } else {
      final updated = widget.existing!.copyWith(
        name: _nameController.text.trim(),
        description: _descController.text.trim(),
        language: _language,
        category: _category,
        colorValue: _colorValue,
        iconKey: _iconKey,
      );
      await store.updateDeck(updated);
      if (mounted) Navigator.of(context).pop(updated);
    }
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
                isEditing ? '编辑词库' : '新建自定义词库',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: '词库名称 *',
                  hintText: '例如：托福听力高频 / 日语 N3 动词',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? '请输入词库名称' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: '词库简介',
                  hintText: '简单记录词库用途或学习目标',
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<DeckLanguage>(
                      initialValue: _language,
                      decoration: const InputDecoration(labelText: '语言与朗读'),
                      items: DeckLanguage.values
                          .map(
                            (lang) => DropdownMenuItem(
                              value: lang,
                              child: Text(lang.label),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _language = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<DeckCategory>(
                      initialValue: _category,
                      decoration: const InputDecoration(labelText: '分类标签'),
                      items: DeckCategory.values
                          .map(
                            (cat) => DropdownMenuItem(
                              value: cat,
                              child: Text(cat.label),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _category = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '主题颜色',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: AppTheme.deckColorPalette.map((colorVal) {
                  final selected = _colorValue == colorVal;
                  return InkWell(
                    onTap: () => setState(() => _colorValue = colorVal),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: Color(colorVal),
                        shape: BoxShape.circle,
                        border: selected
                            ? Border.all(
                                color: Theme.of(context).colorScheme.onSurface,
                                width: 2.5,
                              )
                            : null,
                      ),
                      child: selected
                          ? const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 18,
                            )
                          : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Text(
                '封面图标',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: _iconOptions.map((key) {
                  final selected = _iconKey == key;
                  final accent = Color(_colorValue);
                  return InkWell(
                    onTap: () => setState(() => _iconKey = key),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: selected
                            ? accent.withAlpha(38)
                            : Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withAlpha(110),
                        borderRadius: BorderRadius.circular(12),
                        border: selected
                            ? Border.all(color: accent, width: 1.8)
                            : null,
                      ),
                      child: Icon(
                        AppTheme.deckIcon(key),
                        color: selected
                            ? accent
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(isEditing ? '保存修改' : '创建词库'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
