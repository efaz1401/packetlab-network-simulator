/// Represents an asynchronous CLI operation (such as `ping` or `traceroute`)
/// that streams output over simulated engine time and can be cancelled with Ctrl+C.
class CliJob {
  CliJob({void Function()? onCancel}) : _onCancel = onCancel;

  final void Function()? _onCancel;
  final List<String> _bufferedLines = [];
  bool _isDone = false;
  bool _isCancelled = false;

  void Function(String line)? onLine;
  void Function(String fragment)? onInline;
  void Function()? onDone;

  bool get isDone => _isDone;
  bool get isCancelled => _isCancelled;
  List<String> get bufferedLines => List.unmodifiable(_bufferedLines);

  /// Emits a complete output line.
  void emitLine(String line) {
    if (_isDone) return;
    _bufferedLines.add(line);
    onLine?.call(line);
  }

  /// Appends an inline fragment (e.g. `!` or `.`) to the current output line.
  void emitInline(String fragment) {
    if (_isDone) return;
    if (_bufferedLines.isEmpty) {
      _bufferedLines.add(fragment);
    } else {
      _bufferedLines[_bufferedLines.length - 1] += fragment;
    }
    onInline?.call(fragment);
  }

  /// Marks this job complete and notifies listeners.
  void complete() {
    if (_isDone) return;
    _isDone = true;
    onDone?.call();
  }

  /// Cancels the running job (e.g. on Ctrl+C).
  void cancel() {
    if (_isDone) return;
    _isCancelled = true;
    _isDone = true;
    _onCancel?.call();
    onDone?.call();
  }
}
