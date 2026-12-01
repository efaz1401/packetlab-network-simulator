import 'dart:async';
import 'dart:collection';

import 'cli_job.dart';
import 'command_tree.dart';
import 'vendor_plugin.dart';

/// Manages scrollback, command history, active [CliJob], and interaction with a
/// vendor [CliDialect].
class TerminalSession {
  TerminalSession({required CliDialect dialect, bool includeBootBanner = true})
    : _dialect = dialect {
    if (includeBootBanner && dialect.bootBanner.isNotEmpty) {
      appendOutput(dialect.bootBanner);
    }
  }

  /// Minimal session constructor for unit tests without a full vendor dialect.
  factory TerminalSession.forTesting({
    String prompt = 'Test>',
    String Function(String line, TerminalSession session)? onExecute,
  }) => TerminalSession(
    dialect: _TestDialect(prompt: prompt, onExecute: onExecute),
    includeBootBanner: false,
  );

  static const int maxScrollbackLines = 2000;

  final CliDialect _dialect;
  final ListQueue<String> _outputLines = ListQueue<String>();
  final List<String> _history = [];
  final StreamController<void> _changes = StreamController<void>.broadcast();

  int _historyCursor = 0;
  CliJob? _activeJob;
  bool _disposed = false;

  CliDialect get dialect => _dialect;
  String get prompt => _dialect.prompt;
  bool get isAwaitingPassword => _dialect.isAwaitingPassword;
  bool get isJobRunning => _activeJob != null && !_activeJob!.isDone;
  CliJob? get activeJob => _activeJob;
  List<String> get outputLines => List.unmodifiable(_outputLines);
  List<String> get history => List.unmodifiable(_history);
  Stream<void> get onChanged => _changes.stream;

  void _notify() {
    if (!_disposed && !_changes.isClosed) {
      _changes.add(null);
    }
  }

  /// Appends [text] (splitting on `\n`) while enforcing the 2,000-line cap.
  void appendOutput(String text) {
    final lines = text.split('\n');
    for (final line in lines) {
      _outputLines.addLast(line);
      while (_outputLines.length > maxScrollbackLines) {
        _outputLines.removeFirst();
      }
    }
    _notify();
  }

  /// Appends an inline fragment (such as `!` or `.`) to the last scrollback line.
  void appendInline(String fragment) {
    if (_outputLines.isEmpty) {
      _outputLines.addLast(fragment);
    } else {
      final last = _outputLines.removeLast();
      _outputLines.addLast('$last$fragment');
    }
    _notify();
  }

  /// Clears scrollback buffer.
  void clearOutput() {
    _outputLines.clear();
    _notify();
  }

  /// Attaches an asynchronous [CliJob] so its streamed output appears in the
  /// terminal and input is locked until completion or `Ctrl+C`.
  void startJob(CliJob job) {
    _activeJob = job;
    // Replay any lines emitted synchronously before attachment.
    for (final line in job.bufferedLines) {
      appendOutput(line);
    }
    job.onLine = appendOutput;
    job.onInline = appendInline;
    job.onDone = () {
      if (identical(_activeJob, job)) {
        _activeJob = null;
      }
      _notify();
    };
    if (job.isDone) {
      _activeJob = null;
    }
    _notify();
  }

  /// Executes a single line of user input and returns the command output.
  String executeLine(String rawLine) {
    if (isJobRunning) return '';

    final hidingSecret = isAwaitingPassword;
    final currentPrompt = prompt;
    final line = rawLine.trimRight();

    if (hidingSecret) {
      appendOutput(currentPrompt);
    } else {
      appendOutput('$currentPrompt$line');
      final trimmed = line.trim();
      if (trimmed.isNotEmpty && (_history.isEmpty || _history.last != trimmed)) {
        _history.add(trimmed);
      }
      _historyCursor = _history.length;
    }

    final output = _dialect.execute(line, this);
    if (output.isNotEmpty) {
      appendOutput(output);
    } else {
      _notify();
    }
    return output;
  }

  /// Pastes multi-line configuration commands, skipping empty lines and stopping
  /// cleanly if an interactive password prompt or async [CliJob] starts.
  List<String> pasteLines(String multiline) {
    final outputs = <String>[];
    final lines = multiline.split(RegExp(r'\r?\n'));
    for (final raw in lines) {
      if (isJobRunning || isAwaitingPassword) break;
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      outputs.add(executeLine(trimmed));
      if (isJobRunning || isAwaitingPassword) break;
    }
    return outputs;
  }

  /// Performs `Tab` completion for [currentInput].
  TabCompleteResult tabComplete(String currentInput) {
    if (isJobRunning || isAwaitingPassword) {
      return TabCompleteResult(completedText: currentInput);
    }
    final res = _dialect.tabComplete(currentInput);
    if (res.ambiguous && res.candidates.isNotEmpty) {
      appendOutput('$prompt$currentInput');
      appendOutput(res.candidates.join('  '));
    }
    return res;
  }

  /// Performs `?` context help for [currentInput] and prints help to scrollback.
  List<CliHelpItem> contextHelp(String currentInput) {
    if (isJobRunning || isAwaitingPassword) return const [];
    appendOutput('$prompt$currentInput?');
    final items = _dialect.contextHelp(currentInput);
    if (items.isEmpty) {
      appendOutput('% Unrecognized command');
    } else {
      final width = items
          .map((i) => i.token.length)
          .fold<int>(10, (a, b) => a > b ? a : b) +
          2;
      for (final item in items) {
        appendOutput('  ${item.token.padRight(width)}${item.help}'.trimRight());
      }
    }
    return items;
  }

  /// Handles `Ctrl+Z` (cancels active job or drops out of config mode to Priv EXEC).
  void ctrlZ() {
    if (isJobRunning) {
      _activeJob!.cancel();
      appendOutput('^Z');
      return;
    }
    _dialect.ctrlZ(this);
    _notify();
  }

  /// Handles `Ctrl+C` (cancels active job or aborts current line/prompt).
  void ctrlC() {
    if (isJobRunning) {
      _activeJob!.cancel();
      appendOutput('^C');
      return;
    }
    _dialect.ctrlC(this);
    _notify();
  }

  /// Navigates backward through command history.
  String? historyUp() {
    if (_history.isEmpty) return null;
    if (_historyCursor > 0) {
      _historyCursor--;
    }
    return _history[_historyCursor];
  }

  /// Navigates forward through command history (returns empty string at bottom).
  String? historyDown() {
    if (_history.isEmpty) return null;
    if (_historyCursor < _history.length - 1) {
      _historyCursor++;
      return _history[_historyCursor];
    }
    _historyCursor = _history.length;
    return '';
  }

  /// Resets the dialect state (for example on device reload / power cycle).
  void reset() {
    if (isJobRunning) {
      _activeJob!.cancel();
    }
    _dialect.reset();
    _notify();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (isJobRunning) {
      _activeJob!.cancel();
    }
    _changes.close();
  }
}

class _TestDialect implements CliDialect {
  _TestDialect({required this.prompt, this.onExecute});

  @override
  final String prompt;
  final String Function(String line, TerminalSession session)? onExecute;

  @override
  bool get isAwaitingPassword => false;

  @override
  String get bootBanner => '';

  @override
  String execute(String line, TerminalSession session) =>
      onExecute?.call(line, session) ?? '';

  @override
  TabCompleteResult tabComplete(String input) =>
      TabCompleteResult(completedText: input);

  @override
  List<CliHelpItem> contextHelp(String input) => const [];

  @override
  void ctrlZ(TerminalSession session) {}

  @override
  void ctrlC(TerminalSession session) {}

  @override
  void reset() {}
}
