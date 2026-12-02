import 'dart:async';
import 'dart:math' as math;

import 'package:cli_framework/cli_framework.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sim_core/sim_core.dart';

import '../state/workspace_controller.dart';

/// Touch-optimized Cisco IOS CLI sheet with dark monospace scrollback,
/// keyboard-safe inset padding, multi-line paste, and a pinned accessory bar.
class IosTerminalSheet extends StatefulWidget {
  const IosTerminalSheet({
    super.key,
    required this.controller,
    required this.device,
    this.session,
    this.embedded = false,
    this.autoFocus = true,
  });

  final WorkspaceController controller;
  final DeviceNode device;
  final TerminalSession? session;
  final bool embedded;
  final bool autoFocus;

  @override
  State<IosTerminalSheet> createState() => _IosTerminalSheetState();
}

class _IosTerminalSheetState extends State<IosTerminalSheet> {
  static const double _minFontSize = 9.0;
  static const double _maxFontSize = 16.0;

  late final TerminalSession _session;
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final FocusNode _focus = FocusNode();
  StreamSubscription<void>? _sub;
  double _fontSize = 11.5;
  bool _wrapLines = false;
  bool _copiedNotice = false;
  Timer? _copiedTimer;

  @override
  void initState() {
    super.initState();
    _session = widget.session ?? widget.controller.terminalFor(widget.device.id);
    _sub = _session.onChanged.listen((_) {
      if (!mounted) return;
      setState(() {});
      _scrollToBottom();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollToBottom();
      if (!widget.embedded && widget.autoFocus) {
        _focus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    _sub?.cancel();
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _adjustFontSize(double delta) {
    setState(() {
      _fontSize = (_fontSize + delta).clamp(_minFontSize, _maxFontSize);
    });
  }

  Future<void> _copyOutput() async {
    await Clipboard.setData(
      ClipboardData(text: _session.outputLines.join('\n')),
    );
    if (!mounted) return;
    _copiedTimer?.cancel();
    setState(() => _copiedNotice = true);
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _copiedNotice = false);
      }
    });
  }

  void _scrollToBottom() {
    if (!_scroll.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _submit(String line) {
    if (_session.isJobRunning) return;
    _session.executeLine(line);
    _input.clear();
    widget.controller.markDirty();
    setState(() {});
    _scrollToBottom();
    _focus.requestFocus();
  }

  void _runMacro(String cmd) {
    if (_session.isJobRunning) return;
    _session.executeLine(cmd);
    widget.controller.markDirty();
    setState(() {});
    _scrollToBottom();
  }

  void _handleTab() {
    final res = _session.tabComplete(_input.text);
    _input.value = TextEditingValue(
      text: res.completedText,
      selection: TextSelection.collapsed(offset: res.completedText.length),
    );
    setState(() {});
    _scrollToBottom();
  }

  void _handleQuestion() {
    _session.contextHelp(_input.text);
    setState(() {});
    _scrollToBottom();
  }

  void _insertChar(String ch) {
    final text = _input.text;
    final sel = _input.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final next = text.replaceRange(start, end, ch);
    _input.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + ch.length),
    );
  }

  void _historyUp() {
    final prev = _session.historyUp();
    if (prev != null) {
      _input.value = TextEditingValue(
        text: prev,
        selection: TextSelection.collapsed(offset: prev.length),
      );
    }
  }

  void _historyDown() {
    final next = _session.historyDown();
    if (next != null) {
      _input.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    }
  }

  Future<void> _showPasteDialog() async {
    final pasteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paste Multi-Line IOS Config'),
        content: TextField(
          controller: pasteCtrl,
          maxLines: 8,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          decoration: const InputDecoration(
            hintText: 'enable\nconf t\nhostname R1\n...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Run'),
          ),
        ],
      ),
    );
    if (ok == true && pasteCtrl.text.trim().isNotEmpty) {
      _session.pasteLines(pasteCtrl.text);
      widget.controller.markDirty();
      setState(() {});
      _scrollToBottom();
    }
    pasteCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insetBottom = MediaQuery.viewInsetsOf(context).bottom;
    final jobRunning = _session.isJobRunning;

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxHeight;
        final effectiveBottom = available.isFinite
            ? math.min(insetBottom, math.max(0.0, available - 180.0))
            : insetBottom;
        final usableHeight =
            available.isFinite ? (available - effectiveBottom) : double.infinity;
        final compact = usableHeight < 210.0;
        final narrowHeader = constraints.maxWidth < 430.0;
        final scaledAccessoryText = MediaQuery.textScalerOf(context).scale(12.0);
        final accessoryHeight = math.max(
          compact ? 38.0 : 48.0,
          scaledAccessoryText + (compact ? 16.0 : 22.0),
        );
        return Padding(
          padding: EdgeInsets.only(bottom: effectiveBottom),
          child: Material(
            color: const Color(0xFF0D1117),
            borderRadius: widget.embedded
                ? BorderRadius.zero
                : const BorderRadius.vertical(top: Radius.circular(20)),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: !widget.embedded,
              bottom: false,
              child: Column(
                children: [
                  // Compact header (hidden automatically in cramped landscape + keyboard)
                  if (!compact)
                    Container(
                      color: const Color(0xFF161B22),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.terminal,
                            color: Color(0xFF58A6FF),
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${WorkspaceController.friendlyNameOf(widget.device)} — IOS CLI',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Tooltip(
                            message: 'Decrease font size',
                            child: TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(28, 32),
                                padding: const EdgeInsets.symmetric(horizontal: 5),
                                foregroundColor: Colors.white70,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: _fontSize > _minFontSize
                                  ? () => _adjustFontSize(-1.0)
                                  : null,
                              child: const Text(
                                'A-',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          Tooltip(
                            message: 'Increase font size',
                            child: TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(28, 32),
                                padding: const EdgeInsets.symmetric(horizontal: 5),
                                foregroundColor: Colors.white70,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: _fontSize < _maxFontSize
                                  ? () => _adjustFontSize(1.0)
                                  : null,
                              child: const Text(
                                'A+',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: _wrapLines
                                ? 'Disable line wrap'
                                : 'Wrap long lines',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            padding: EdgeInsets.zero,
                            icon: Icon(
                              _wrapLines ? Icons.wrap_text : Icons.subject,
                              size: 18,
                              color: _wrapLines
                                  ? const Color(0xFF58A6FF)
                                  : Colors.white70,
                            ),
                            onPressed: () =>
                                setState(() => _wrapLines = !_wrapLines),
                          ),
                          IconButton(
                            tooltip: 'Copy output',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            padding: EdgeInsets.zero,
                            icon: Icon(
                              _copiedNotice ? Icons.check : Icons.copy,
                              size: 17,
                              color: _copiedNotice
                                  ? const Color(0xFF7EE787)
                                  : Colors.white70,
                            ),
                            onPressed: _copyOutput,
                          ),
                          if (narrowHeader)
                            IconButton(
                              tooltip: 'Paste',
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              padding: EdgeInsets.zero,
                              icon: Icon(
                                Icons.paste,
                                size: 17,
                                color: jobRunning
                                    ? Colors.white24
                                    : Colors.white70,
                              ),
                              onPressed: jobRunning ? null : _showPasteDialog,
                            )
                          else
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                minimumSize: const Size(0, 32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: jobRunning ? null : _showPasteDialog,
                              icon: const Icon(Icons.paste, size: 15),
                              label: const Text('Paste'),
                            ),
                          if (!widget.embedded)
                            IconButton(
                              tooltip: 'Close CLI',
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              padding: EdgeInsets.zero,
                              icon: const Icon(
                                Icons.close,
                                color: Colors.white70,
                                size: 20,
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                        ],
                      ),
                    ),
              // Scrollback output
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: SelectionArea(
                        child: _buildScrollback(context),
                      ),
                    ),
                    if (_copiedNotice)
                      Positioned(
                        top: 8,
                        right: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF238636),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'Copied',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Prompt + command input row
              Container(
                color: const Color(0xFF161B22),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Row(
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * 0.45,
                      ),
                      child: Text(
                        _session.prompt,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF7EE787),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('cli_input_field'),
                        controller: _input,
                        focusNode: _focus,
                        enabled: !jobRunning,
                        obscureText: _session.isAwaitingPassword,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.done,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          color: Colors.white,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: jobRunning
                              ? 'Running command (tap Ctrl+C to abort)...'
                              : 'Enter IOS command',
                          hintStyle: const TextStyle(color: Colors.white38),
                        ),
                        onSubmitted: _submit,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Send command',
                      visualDensity: compact
                          ? VisualDensity.compact
                          : VisualDensity.standard,
                      icon: const Icon(Icons.keyboard_return, color: Color(0xFF58A6FF)),
                      onPressed: jobRunning ? null : () => _submit(_input.text),
                    ),
                  ],
                ),
              ),
              // Pinned mobile CLI accessory bar
              Container(
                color: const Color(0xFF21262D),
                child: SafeArea(
                  top: false,
                  bottom: !widget.embedded && effectiveBottom == 0,
                  child: SizedBox(
                    height: accessoryHeight,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: compact ? 3 : 6,
                      ),
                      children: [
                        _AccessoryKey(
                          label: 'Tab',
                          onTap: jobRunning ? null : _handleTab,
                        ),
                        _AccessoryKey(
                          label: '?',
                          onTap: jobRunning ? null : _handleQuestion,
                        ),
                        _AccessoryKey(
                          label: '/',
                          onTap: jobRunning ? null : () => _insertChar('/'),
                        ),
                        _AccessoryKey(
                          label: '↑',
                          onTap: jobRunning ? null : _historyUp,
                        ),
                        _AccessoryKey(
                          label: '↓',
                          onTap: jobRunning ? null : _historyDown,
                        ),
                        _AccessoryKey(
                          label: 'Ctrl+C',
                          danger: true,
                          onTap: () {
                            _session.ctrlC();
                            setState(() {});
                          },
                        ),
                        _AccessoryKey(
                          label: 'Ctrl+Z',
                          onTap: () {
                            _session.ctrlZ();
                            setState(() {});
                          },
                        ),
                        _AccessoryKey(
                          label: 'conf t',
                          onTap: jobRunning ? null : () => _runMacro('conf t'),
                        ),
                        _AccessoryKey(
                          label: 'no shut',
                          onTap: jobRunning ? null : () => _runMacro('no shut'),
                        ),
                        _AccessoryKey(
                          label: 'sh ip int br',
                          onTap: jobRunning ? null : () => _runMacro('sh ip int br'),
                        ),
                        _AccessoryKey(
                          label: 'do wr',
                          onTap: jobRunning ? null : () => _runMacro('do wr'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
        );
      },
    );
  }

  Widget _buildScrollback(BuildContext context) {
    final outputStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: _fontSize,
      height: 1.32,
      color: const Color(0xFFE6EDF3),
    );
    if (_wrapLines) {
      return ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.all(10),
        itemCount: _session.outputLines.length,
        itemBuilder: (_, idx) => Text(
          _session.outputLines[idx],
          softWrap: true,
          style: outputStyle,
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, outConstraints) => SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.all(10),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: math.max(0.0, outConstraints.maxWidth - 20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in _session.outputLines)
                  Text(
                    line,
                    softWrap: false,
                    style: outputStyle,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AccessoryKey extends StatelessWidget {
  const _AccessoryKey({
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(38, 34),
          foregroundColor: danger ? const Color(0xFFFF7B72) : Colors.white,
          side: BorderSide(
            color: danger ? const Color(0xFFFF7B72) : Colors.white24,
          ),
        ),
        onPressed: onTap,
        child: Text(
          label,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
        ),
      ),
    );
  }
}
