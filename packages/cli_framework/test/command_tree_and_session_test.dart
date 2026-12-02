import 'package:cli_framework/cli_framework.dart';
import 'package:test/test.dart';

void main() {
  test(
    'matches shortest prefix, flags ambiguity, aligns ^ caret, and provides Tab/? help',
    () {
      final tree = CommandTree([
        CommandNode.keyword(
          'show',
          help: 'Show system info',
          children: [
            CommandNode.keyword(
              'ip',
              help: 'IP status',
              children: [
                CommandNode.keyword(
                  'interface',
                  help: 'Interface IP',
                  children: [
                    CommandNode.keyword(
                      'brief',
                      help: 'Brief summary',
                      handler: (_, _) => 'BRIEF',
                    ),
                  ],
                ),
              ],
            ),
            CommandNode.keyword(
              'interfaces',
              help: 'All interfaces',
              handler: (_, _) => 'ALL',
            ),
          ],
        ),
      ]);
      expect(tree.match(['sh', 'ip', 'int', 'br']).status, MatchStatus.exact);
      expect(
        tree.complete('sh ip int br').completedText,
        'show ip interface brief ',
      );
      expect(
        tree.helpFor('sh ').map((h) => h.token),
        containsAll(['ip', 'interfaces']),
      );

      final ambig = tree.match(['sh', 'i']);
      expect(ambig.status, MatchStatus.ambiguous);
      expect(ambig.errorMessage('sh i'), '% Ambiguous command: "sh i"');

      final inv = tree.match(['sh', 'zebra']);
      expect(inv.status, MatchStatus.invalid);
      final caretOut = inv.formatInvalidCaret(
        'sh zebra',
        promptLength: 7,
      ); // 'Router#' + 'sh ' = 10 spaces
      expect(caretOut.split('\n').first.indexOf('^'), 10);
      expect(caretOut, contains("% Invalid input detected at '^' marker."));
    },
  );

  test('scrollback_capped_at_2000_lines', () {
    final session = TerminalSession.forTesting();
    for (var i = 0; i < 2500; i++) {
      session.appendOutput('line $i');
    }
    expect(session.outputLines.length, 2000);
    expect(session.outputLines.last, 'line 2499');
    session.dispose();
  });

  test('pasteLines splits multiline input, skips blanks, and stops on job or password prompt', () {
    final linesSeen = <String>[];
    final session = TerminalSession.forTesting(
      onExecute: (line, s) {
        linesSeen.add(line);
        if (line == 'start-job') {
          s.startJob(CliJob(onCancel: () {}));
        }
        return 'ok:$line';
      },
    );
    session.pasteLines('one\n\n  two  \r\nstart-job\nshould-not-run');
    expect(linesSeen, ['one', 'two', 'start-job']);
    expect(session.isJobRunning, isTrue);
    session.ctrlC();
    expect(session.isJobRunning, isFalse);
    session.dispose();
  });

  test('helpFor and complete handle pure whitespace, tabs, and trailing tabs safely', () {
    final tree = CommandTree([
      CommandNode.keyword(
        'show',
        help: 'Show info',
        children: [
          CommandNode.keyword('version', help: 'Version', handler: (_, _) => 'v1'),
        ],
      ),
    ]);
    for (final raw in ['', ' ', '\t', '\r\n', '   \t  ']) {
      expect(() => tree.helpFor(raw), returnsNormally);
      expect(() => tree.complete(raw), returnsNormally);
      expect(tree.helpFor(raw).map((h) => h.token), contains('show'));
    }
    expect(tree.helpFor('show \t').map((h) => h.token), contains('version'));
    expect(tree.complete('show \t').candidates, contains('version'));
  });
}
