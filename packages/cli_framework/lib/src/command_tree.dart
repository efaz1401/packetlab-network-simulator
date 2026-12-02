import 'arg_types.dart';

/// Execution context passed to command handlers.
class CommandContext {
  const CommandContext({
    required this.rawInput,
    required this.tokens,
    this.userData,
  });

  final String rawInput;
  final List<String> tokens;
  final Object? userData;
}

typedef CommandHandler = Object? Function(
  CommandContext context,
  Map<String, String> args,
);

/// A single node in a CLI [CommandTree].
class CommandNode {
  const CommandNode._({
    required this.isKeyword,
    required this.name,
    required this.help,
    required this.children,
    this.handler,
    this.argKind = ArgKind.word,
    this.minInt,
    this.maxInt,
    this.validator,
    this.displayToken,
  });

  factory CommandNode.keyword(
    String keyword, {
    String help = '',
    List<CommandNode> children = const [],
    CommandHandler? handler,
  }) => CommandNode._(
    isKeyword: true,
    name: keyword,
    help: help,
    children: children,
    handler: handler,
    displayToken: keyword,
  );

  factory CommandNode.arg(
    String name, {
    ArgKind kind = ArgKind.word,
    String help = '',
    int? minInt,
    int? maxInt,
    bool Function(String token)? validator,
    List<CommandNode> children = const [],
    CommandHandler? handler,
    String? displayToken,
  }) => CommandNode._(
    isKeyword: false,
    name: name,
    help: help,
    children: children,
    handler: handler,
    argKind: kind,
    minInt: minInt,
    maxInt: maxInt,
    validator: validator,
    displayToken: displayToken ?? defaultDisplayToken(name, kind),
  );

  factory CommandNode.rest(
    String name, {
    String help = '',
    CommandHandler? handler,
    String? displayToken,
  }) => CommandNode._(
    isKeyword: false,
    name: name,
    help: help,
    children: const [],
    handler: handler,
    argKind: ArgKind.restOfLine,
    displayToken: displayToken ?? '<$name>',
  );

  final bool isKeyword;
  final String name;
  final String help;
  final List<CommandNode> children;
  final CommandHandler? handler;
  final ArgKind argKind;
  final int? minInt;
  final int? maxInt;
  final bool Function(String token)? validator;
  final String? displayToken;

  String get helpToken => displayToken ?? name;

  bool matchesArg(String token) => validateArgToken(
    token,
    kind: argKind,
    minInt: minInt,
    maxInt: maxInt,
    customValidator: validator,
  );
}

enum MatchStatus { exact, ambiguous, invalid, incomplete }

class CommandMatchResult {
  const CommandMatchResult({
    required this.status,
    this.handler,
    this.args = const {},
    this.matchedTokens = const [],
    this.errorTokenIndex = 0,
    this.ambiguousCandidates = const [],
  });

  final MatchStatus status;
  final CommandHandler? handler;
  final Map<String, String> args;
  final List<String> matchedTokens;
  final int errorTokenIndex;
  final List<String> ambiguousCandidates;

  /// Formats an error message matching Cisco IOS CLI conventions.
  String errorMessage(String rawInput, {int promptLength = 0}) {
    switch (status) {
      case MatchStatus.exact:
        return '';
      case MatchStatus.ambiguous:
        return '% Ambiguous command: "$rawInput"';
      case MatchStatus.incomplete:
        return '% Incomplete command.';
      case MatchStatus.invalid:
        return formatInvalidCaret(rawInput, promptLength: promptLength);
    }
  }

  /// Aligns the `^` marker directly under the offending token in [input].
  String formatInvalidCaret(String input, {required int promptLength}) {
    final matches = RegExp(r'\S+').allMatches(input).toList();
    final offset = errorTokenIndex < matches.length
        ? matches[errorTokenIndex].start
        : input.length;
    final spaces = promptLength + offset;
    return "${' ' * spaces}^\n% Invalid input detected at '^' marker.";
  }
}

class TabCompleteResult {
  const TabCompleteResult({
    required this.completedText,
    this.candidates = const [],
    this.ambiguous = false,
  });

  final String completedText;
  final List<String> candidates;
  final bool ambiguous;
}

class CliHelpItem {
  const CliHelpItem(this.token, this.help);

  final String token;
  final String help;
}

/// Prefix-matching CLI command parser supporting `Tab` completion, `?` help,
/// ambiguity detection, and exact `^` caret error alignment.
class CommandTree {
  CommandTree(this.roots);

  final List<CommandNode> roots;

  /// Splits raw command text into whitespace-delimited tokens.
  static List<String> tokenize(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return const [];
    return trimmed.split(RegExp(r'\s+'));
  }

  /// Matches [tokens] against this command tree.
  CommandMatchResult match(List<String> tokens) {
    if (tokens.isEmpty) {
      return const CommandMatchResult(status: MatchStatus.incomplete);
    }
    return _matchLevel(roots, tokens, 0, const {}, const []);
  }

  CommandMatchResult _matchLevel(
    List<CommandNode> nodes,
    List<String> tokens,
    int index,
    Map<String, String> args,
    List<String> matched,
  ) {
    final token = tokens[index];
    final lower = token.toLowerCase();

    // 1. Check keyword nodes first: exact match beats prefix match.
    final keywordNodes = nodes.where((n) => n.isKeyword).toList();
    CommandNode? exactKeyword;
    for (final n in keywordNodes) {
      if (n.name.toLowerCase() == lower) {
        exactKeyword = n;
        break;
      }
    }
    if (exactKeyword != null) {
      return _advanceNode(exactKeyword, tokens, index, args, [
        ...matched,
        exactKeyword.name,
      ]);
    }

    final prefixMatches = keywordNodes
        .where((n) => n.name.toLowerCase().startsWith(lower))
        .toList();
    if (prefixMatches.length == 1) {
      final chosen = prefixMatches.single;
      return _advanceNode(chosen, tokens, index, args, [
        ...matched,
        chosen.name,
      ]);
    }
    if (prefixMatches.length > 1) {
      return CommandMatchResult(
        status: MatchStatus.ambiguous,
        matchedTokens: matched,
        errorTokenIndex: index,
        ambiguousCandidates: prefixMatches.map((n) => n.name).toList(),
      );
    }

    // 2. Check non-keyword argument / restOfLine nodes (with backtracking).
    CommandMatchResult? bestFailure;
    for (final node in nodes.where((n) => !n.isKeyword)) {
      if (node.argKind == ArgKind.restOfLine) {
        final restValue = tokens.sublist(index).join(' ');
        final nextArgs = {...args, node.name: restValue};
        if (node.handler != null) {
          return CommandMatchResult(
            status: MatchStatus.exact,
            handler: node.handler,
            args: nextArgs,
            matchedTokens: [...matched, restValue],
          );
        }
        return CommandMatchResult(
          status: MatchStatus.incomplete,
          args: nextArgs,
          matchedTokens: [...matched, restValue],
          errorTokenIndex: tokens.length,
        );
      }

      if (node.matchesArg(token)) {
        final nextArgs = {...args, node.name: token};
        final result = _advanceNode(node, tokens, index, nextArgs, [
          ...matched,
          token,
        ]);
        if (result.status == MatchStatus.exact) return result;
        if (bestFailure == null ||
            result.errorTokenIndex > bestFailure.errorTokenIndex ||
            (result.errorTokenIndex == bestFailure.errorTokenIndex &&
                result.status == MatchStatus.incomplete &&
                bestFailure.status == MatchStatus.invalid)) {
          bestFailure = result;
        }
      }
    }

    return bestFailure ??
        CommandMatchResult(
          status: MatchStatus.invalid,
          matchedTokens: matched,
          errorTokenIndex: index,
        );
  }

  CommandMatchResult _advanceNode(
    CommandNode node,
    List<String> tokens,
    int index,
    Map<String, String> args,
    List<String> matched,
  ) {
    if (index == tokens.length - 1) {
      if (node.handler != null) {
        return CommandMatchResult(
          status: MatchStatus.exact,
          handler: node.handler,
          args: args,
          matchedTokens: matched,
        );
      }
      return CommandMatchResult(
        status: MatchStatus.incomplete,
        args: args,
        matchedTokens: matched,
        errorTokenIndex: tokens.length,
      );
    }

    if (node.children.isEmpty) {
      return CommandMatchResult(
        status: MatchStatus.invalid,
        args: args,
        matchedTokens: matched,
        errorTokenIndex: index + 1,
      );
    }
    return _matchLevel(node.children, tokens, index + 1, args, matched);
  }

  /// Tab-completes [input], expanding unambiguous keyword abbreviations.
  TabCompleteResult complete(String input) {
    final trailingSpace =
        input.isNotEmpty && RegExp(r'\s$').hasMatch(input);
    final tokens = tokenize(input);
    if (tokens.isEmpty) {
      return TabCompleteResult(
        completedText: input,
        candidates: roots.where((n) => n.isKeyword).map((n) => n.name).toList(),
      );
    }

    var currentNodes = roots;
    final expanded = <String>[];

    final limit = trailingSpace ? tokens.length : tokens.length - 1;
    for (var i = 0; i < limit; i++) {
      final step = _stepSingleToken(currentNodes, tokens[i]);
      if (step == null) {
        return TabCompleteResult(completedText: input);
      }
      expanded.add(step.expandedToken);
      if (step.node.argKind == ArgKind.restOfLine) {
        return TabCompleteResult(completedText: input);
      }
      currentNodes = step.node.children;
    }

    if (trailingSpace) {
      final prefix = '${expanded.join(' ')} ';
      return TabCompleteResult(
        completedText: prefix,
        candidates: currentNodes.map((n) => n.helpToken).toList(),
      );
    }

    // Complete the final partial token.
    final last = tokens.last;
    final lower = last.toLowerCase();
    final kwNodes = currentNodes.where((n) => n.isKeyword).toList();
    final exact = kwNodes.where((n) => n.name.toLowerCase() == lower).toList();
    if (exact.length == 1) {
      expanded.add(exact.single.name);
      return TabCompleteResult(
        completedText: '${expanded.join(' ')} ',
        candidates: [exact.single.name],
      );
    }

    final matches = kwNodes
        .where((n) => n.name.toLowerCase().startsWith(lower))
        .toList();
    if (matches.length == 1) {
      expanded.add(matches.single.name);
      return TabCompleteResult(
        completedText: '${expanded.join(' ')} ',
        candidates: [matches.single.name],
      );
    }
    if (matches.length > 1) {
      final lcp = _longestCommonPrefix(matches.map((m) => m.name).toList());
      expanded.add(lcp);
      return TabCompleteResult(
        completedText: expanded.join(' '),
        candidates: matches.map((m) => m.name).toList(),
        ambiguous: true,
      );
    }

    // Otherwise keep partial token (may be an argument).
    expanded.add(last);
    return TabCompleteResult(completedText: expanded.join(' '));
  }

  /// Returns context-sensitive `?` help items for [input].
  List<CliHelpItem> helpFor(String input) {
    final tokens = tokenize(input);
    final trailingSpace =
        tokens.isEmpty || RegExp(r'\s$').hasMatch(input);
    var currentNodes = roots;
    CommandNode? currentParent;

    final limit = trailingSpace ? tokens.length : tokens.length - 1;
    for (var i = 0; i < limit; i++) {
      final step = _stepSingleToken(currentNodes, tokens[i]);
      if (step == null) return const [];
      currentParent = step.node;
      if (step.node.argKind == ArgKind.restOfLine) {
        return [
          CliHelpItem(step.node.helpToken, step.node.help),
          if (step.node.handler != null) const CliHelpItem('<cr>', ''),
        ];
      }
      currentNodes = step.node.children;
    }

    if (trailingSpace || tokens.isEmpty) {
      final items = <CliHelpItem>[
        for (final node in currentNodes) CliHelpItem(node.helpToken, node.help),
      ];
      if (currentParent?.handler != null) {
        items.add(const CliHelpItem('<cr>', ''));
      }
      return items;
    }

    final partial = tokens.last.toLowerCase();
    final items = <CliHelpItem>[];
    for (final node in currentNodes) {
      if (node.isKeyword && node.name.toLowerCase().startsWith(partial)) {
        items.add(CliHelpItem(node.name, node.help));
      } else if (!node.isKeyword && node.matchesArg(tokens.last)) {
        items.add(CliHelpItem(node.helpToken, node.help));
      }
    }
    return items;
  }

  _TokenStep? _stepSingleToken(List<CommandNode> nodes, String token) {
    final lower = token.toLowerCase();
    final kwNodes = nodes.where((n) => n.isKeyword).toList();
    for (final n in kwNodes) {
      if (n.name.toLowerCase() == lower) {
        return _TokenStep(n, n.name);
      }
    }
    final prefix = kwNodes
        .where((n) => n.name.toLowerCase().startsWith(lower))
        .toList();
    if (prefix.length == 1) {
      return _TokenStep(prefix.single, prefix.single.name);
    }
    if (prefix.length > 1) return null;

    for (final n in nodes.where((n) => !n.isKeyword)) {
      if (n.argKind == ArgKind.restOfLine || n.matchesArg(token)) {
        return _TokenStep(n, token);
      }
    }
    return null;
  }

  static String _longestCommonPrefix(List<String> strings) {
    if (strings.isEmpty) return '';
    var prefix = strings.first;
    for (var i = 1; i < strings.length; i++) {
      final s = strings[i];
      var j = 0;
      while (j < prefix.length &&
          j < s.length &&
          prefix[j].toLowerCase() == s[j].toLowerCase()) {
        j++;
      }
      prefix = prefix.substring(0, j);
    }
    return prefix;
  }
}

class _TokenStep {
  const _TokenStep(this.node, this.expandedToken);
  final CommandNode node;
  final String expandedToken;
}
