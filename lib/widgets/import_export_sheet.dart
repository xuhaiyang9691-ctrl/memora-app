import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/vocab_deck.dart';
import '../services/import_export_service.dart';
import '../state/app_scope.dart';

/// 导入导出功能底部操作面板（支持 JSON / CSV 文件导入、剪贴板粘贴导入及导出分享）
Future<void> showImportExportSheet(
  BuildContext context, {
  VocabDeck? focusedDeck,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _ImportExportSheet(focusedDeck: focusedDeck),
  );
}

class _ImportExportSheet extends StatefulWidget {
  final VocabDeck? focusedDeck;

  const _ImportExportSheet({this.focusedDeck});

  @override
  State<_ImportExportSheet> createState() => _ImportExportSheetState();
}

class _ImportExportSheetState extends State<_ImportExportSheet> {
  final _pasteController = TextEditingController();
  late String _targetDeckId;
  bool _busy = false;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    final store = AppScope.read(context);
    _targetDeckId = widget.focusedDeck?.id ??
        (store.decks.isNotEmpty ? store.decks.first.id : '');
  }

  @override
  void dispose() {
    _pasteController.dispose();
    super.dispose();
  }

  void _setStatus(String message, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _statusMessage = message;
      _statusIsError = isError;
    });
  }

  Future<void> _importFromFile() async {
    setState(() => _busy = true);
    try {
      final picked = await ImportExportService.pickImportFile();
      if (picked == null) return;
      await _processImportText(picked.content);
    } catch (e) {
      _setStatus('文件导入失败：$e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importFromPaste() async {
    setState(() => _busy = true);
    try {
      await _processImportText(_pasteController.text);
      _pasteController.clear();
    } catch (e) {
      _setStatus('文本导入失败：$e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _processImportText(String text) async {
    final store = AppScope.read(context);
    if (_targetDeckId.isEmpty && store.decks.isNotEmpty) {
      _targetDeckId = store.decks.first.id;
    }
    final targetDeck = store.deckById(_targetDeckId);
    final payload = ImportExportService.parseText(
      text,
      targetDeckId: _targetDeckId,
      fallbackDeckName: targetDeck?.name,
    );
    final resultMsg = await store.applyImportPayload(payload);
    _setStatus(resultMsg);
  }

  Future<void> _exportDeck(String format, {bool copyOnly = false}) async {
    final store = AppScope.read(context);
    final deck = widget.focusedDeck ?? store.deckById(_targetDeckId);
    if (deck == null) {
      _setStatus('请先选择一个词库', isError: true);
      return;
    }
    final cards = store.cardsInDeck(deck.id);
    final content = format == 'csv'
        ? ImportExportService.exportCardsToCsv(cards)
        : ImportExportService.exportDeckToJson(deck, cards);

    if (copyOnly) {
      await Clipboard.setData(ClipboardData(text: content));
      _setStatus('已复制《${deck.name}》的 ${format.toUpperCase()} 内容到剪贴板');
      return;
    }

    setState(() => _busy = true);
    try {
      final safeName = deck.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      await ImportExportService.shareExportedText(
        content: content,
        fileName: '$safeName.$format',
        subject: 'Memora - ${deck.name}',
      );
      _setStatus('已生成导出文件：$safeName.$format');
    } catch (e) {
      await Clipboard.setData(ClipboardData(text: content));
      _setStatus('系统分享不可用，已自动将内容复制到剪贴板');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportFullBackup({bool copyOnly = false}) async {
    final store = AppScope.read(context);
    final json = ImportExportService.exportFullBackupToJson(
      decks: store.decks,
      cards: store.cards,
      stats: store.stats,
    );

    if (copyOnly) {
      await Clipboard.setData(ClipboardData(text: json));
      _setStatus('已复制全量备份 JSON 到剪贴板');
      return;
    }

    setState(() => _busy = true);
    try {
      final stamp = DateTime.now().millisecondsSinceEpoch;
      await ImportExportService.shareExportedText(
        content: json,
        fileName: 'vocab_deck_backup_$stamp.json',
        subject: 'Memora 全量数据备份',
      );
      _setStatus('全量备份已准备好分享/保存');
    } catch (e) {
      await Clipboard.setData(ClipboardData(text: json));
      _setStatus('系统分享不可用，已自动复制全量备份到剪贴板');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '导入与导出词库',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              '支持标准 JSON（单个词库/全量备份）与 CSV 表格（支持中英文表头：word, phonetic, partOfSpeech, meaning, example...）。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (_statusIsError ? cs.errorContainer : cs.primaryContainer),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _statusMessage!,
                  style: TextStyle(
                    color: _statusIsError
                        ? cs.onErrorContainer
                        : cs.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (store.decks.isNotEmpty)
              DropdownButtonFormField<String>(
                initialValue: store.decks.any((d) => d.id == _targetDeckId)
                    ? _targetDeckId
                    : store.decks.first.id,
                decoration: const InputDecoration(
                  labelText: '目标词库（CSV / 卡片数组导入及单库导出用）',
                ),
                items: store.decks
                    .map(
                      (d) => DropdownMenuItem(
                        value: d.id,
                        child: Text('${d.name} (${d.language.label})'),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _targetDeckId = v);
                },
              ),
            const SizedBox(height: 16),
            Text(
              '批量导入',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _importFromFile,
                    icon: const Icon(Icons.upload_file_rounded),
                    label: const Text('选择 JSON / CSV 文件'),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(
                        text: ImportExportService.sampleCsvTemplate(),
                      ),
                    );
                    _setStatus('已复制 CSV 示例模板到剪贴板，可直接粘贴编辑');
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  label: const Text('复制模板'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pasteController,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: '或直接粘贴 CSV / JSON 文本',
                hintText: 'word,meaning\nserendipity,机缘巧合\nresilient,有韧性的',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                onPressed: _busy ? null : _importFromPaste,
                icon: const Icon(Icons.playlist_add_check_rounded),
                label: const Text('解析并导入粘贴内容'),
              ),
            ),
            const Divider(height: 28),
            Text(
              '导出与备份',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _exportDeck('csv'),
                  icon: const Icon(Icons.table_chart_outlined, size: 18),
                  label: const Text('导出词库 CSV'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _exportDeck('json'),
                  icon: const Icon(Icons.data_object_rounded, size: 18),
                  label: const Text('导出词库 JSON'),
                ),
                OutlinedButton.icon(
                  onPressed:
                      _busy ? null : () => _exportDeck('csv', copyOnly: true),
                  icon: const Icon(Icons.content_copy_rounded, size: 18),
                  label: const Text('复制词库 CSV'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : () => _exportFullBackup(),
                  icon: const Icon(Icons.backup_rounded, size: 18),
                  label: const Text('导出全量备份 JSON'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
