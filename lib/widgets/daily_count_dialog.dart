import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 自由设置每日学习词数的返回结果
class DailyCountResult {
  final int count;
  final bool syncToAutoUpdateDecks;

  const DailyCountResult({
    required this.count,
    this.syncToAutoUpdateDecks = true,
  });
}

/// 自由设置每日学习/更新单词数量的交互对话框（支持任意正整数输入、加减微调与快捷预设）
Future<DailyCountResult?> showDailyCountDialog(
  BuildContext context, {
  required String title,
  String? subtitle,
  required int initialValue,
  int minValue = 1,
  int maxValue = 500,
  bool showSyncPoolsOption = false,
  List<int> presets = const [10, 15, 20, 30, 50, 100],
}) {
  return showDialog<DailyCountResult>(
    context: context,
    builder: (ctx) => _DailyCountDialog(
      title: title,
      subtitle: subtitle,
      initialValue: initialValue,
      minValue: minValue,
      maxValue: maxValue,
      showSyncPoolsOption: showSyncPoolsOption,
      presets: presets,
    ),
  );
}

class _DailyCountDialog extends StatefulWidget {
  final String title;
  final String? subtitle;
  final int initialValue;
  final int minValue;
  final int maxValue;
  final bool showSyncPoolsOption;
  final List<int> presets;

  const _DailyCountDialog({
    required this.title,
    this.subtitle,
    required this.initialValue,
    required this.minValue,
    required this.maxValue,
    required this.showSyncPoolsOption,
    required this.presets,
  });

  @override
  State<_DailyCountDialog> createState() => _DailyCountDialogState();
}

class _DailyCountDialogState extends State<_DailyCountDialog> {
  late final TextEditingController _controller;
  late int _value;
  bool _syncPools = true;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _value = widget.initialValue.clamp(widget.minValue, widget.maxValue);
    _controller = TextEditingController(text: '$_value');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setValue(int next) {
    final clamped = next.clamp(widget.minValue, widget.maxValue);
    setState(() {
      _value = clamped;
      _errorText = null;
      _controller.text = '$clamped';
      _controller.selection = TextSelection.collapsed(
        offset: _controller.text.length,
      );
    });
  }

  void _onTextChanged(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null) {
      setState(() => _errorText = '请输入 ${widget.minValue}–${widget.maxValue} 之间的整数');
      return;
    }
    if (parsed < widget.minValue || parsed > widget.maxValue) {
      setState(() => _errorText = '范围需在 ${widget.minValue} 到 ${widget.maxValue} 词之间');
      return;
    }
    setState(() {
      _value = parsed;
      _errorText = null;
    });
  }

  void _confirm() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed < widget.minValue || parsed > widget.maxValue) {
      setState(
        () => _errorText = '请输入 ${widget.minValue} 到 ${widget.maxValue} 之间的整数',
      );
      return;
    }
    Navigator.of(context).pop(
      DailyCountResult(
        count: parsed,
        syncToAutoUpdateDecks: _syncPools,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return AlertDialog(
      title: Text(
        widget.title,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.subtitle != null) ...[
              Text(
                widget.subtitle!,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 14),
            ],

            // 步进按钮 + 自由数字输入框
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: '减少 5 词',
                  onPressed: _value <= widget.minValue
                      ? null
                      : () => _setValue(_value - 5),
                  icon: const Icon(Icons.remove_rounded),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                    decoration: InputDecoration(
                      suffixText: '词/天',
                      errorText: _errorText,
                      isDense: true,
                    ),
                    onChanged: _onTextChanged,
                    onSubmitted: (_) => _confirm(),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton.filledTonal(
                  tooltip: '增加 5 词',
                  onPressed: _value >= widget.maxValue
                      ? null
                      : () => _setValue(_value + 5),
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),

            const SizedBox(height: 14),
            Text(
              '快捷选择',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: widget.presets
                  .where((n) => n >= widget.minValue && n <= widget.maxValue)
                  .map(
                    (n) => ChoiceChip(
                      label: Text('$n 词'),
                      selected: _value == n && _errorText == null,
                      onSelected: (_) => _setValue(n),
                    ),
                  )
                  .toList(),
            ),

            if (widget.showSyncPoolsOption) ...[
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                value: _syncPools,
                title: const Text(
                  '同步应用到每日自动更新词库',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  '同时更新英语 6,000 / 日语 3,000 词池每次释放的新词数量',
                  style: TextStyle(fontSize: 11),
                ),
                onChanged: (v) => setState(() => _syncPools = v ?? true),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: _confirm,
          child: const Text('确定保存'),
        ),
      ],
    );
  }
}
