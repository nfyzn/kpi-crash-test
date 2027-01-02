import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const sqlFont = 'IBMPlexMono';
const _fontSize = 14.0;
const _lineHeight = 24.0;
const _codeStyle = TextStyle(
  fontFamily: sqlFont,
  fontSize: _fontSize,
  height: _lineHeight / _fontSize,
  color: Color(0xFF252A33),
);

class SqlEditorController extends TextEditingController {
  SqlEditorController({super.text});

  String? _highlightedText;
  List<TextSpan> _highlighted = const [];

  static final _tokens = RegExp(
    r'''--[^\r\n]*|/\*[\s\S]*?\*/|'(?:''|[^'])*'|"(?:""|[^"])*"|\b\d+(?:\.\d+)?\b|\b[A-Za-z_][A-Za-z0-9_]*\b''',
  );

  static const _keywords = {
    'SELECT',
    'FROM',
    'AS',
    'JOIN',
    'LEFT',
    'RIGHT',
    'INNER',
    'OUTER',
    'FULL',
    'CROSS',
    'ON',
    'WHERE',
    'WITH',
    'RECURSIVE',
    'GROUP',
    'BY',
    'ORDER',
    'HAVING',
    'LIMIT',
    'OFFSET',
    'DISTINCT',
    'UNION',
    'ALL',
    'CASE',
    'WHEN',
    'THEN',
    'ELSE',
    'END',
    'AND',
    'OR',
    'NOT',
    'NULL',
    'IS',
    'IN',
    'BETWEEN',
    'LIKE',
    'ASC',
    'DESC',
    'OVER',
    'PARTITION',
    'CAST',
    'SUM',
    'COUNT',
    'AVG',
    'MAX',
    'MIN',
    'COALESCE',
    'ROUND',
    'FILTER',
    'VALUES',
    'TRUE',
    'FALSE',
  };

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (withComposing &&
        value.composing.isValid &&
        !value.composing.isCollapsed) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    if (_highlightedText == text)
      return TextSpan(style: style, children: _highlighted);
    final spans = <TextSpan>[];
    var offset = 0;
    for (final match in _tokens.allMatches(text)) {
      if (match.start > offset)
        spans.add(TextSpan(text: text.substring(offset, match.start)));
      final token = match.group(0)!;
      final color = token.startsWith('--') || token.startsWith('/*')
          ? const Color(0xFF78828A)
          : token.startsWith("'")
          ? const Color(0xFF177643)
          : _keywords.contains(token.toUpperCase())
          ? const Color(0xFF2554A7)
          : RegExp(r'^\d').hasMatch(token)
          ? const Color(0xFF8A4F9B)
          : null;
      spans.add(
        TextSpan(
          text: token,
          style: color == null ? null : TextStyle(color: color),
        ),
      );
      offset = match.end;
    }
    if (offset < text.length) spans.add(TextSpan(text: text.substring(offset)));
    _highlightedText = text;
    _highlighted = List.unmodifiable(spans);
    return TextSpan(style: style, children: _highlighted);
  }
}

class SqlEditor extends StatefulWidget {
  const SqlEditor({
    super.key,
    required this.controller,
    required this.readOnly,
    required this.onChanged,
  });
  final SqlEditorController controller;
  final bool readOnly;
  final ValueChanged<String> onChanged;

  @override
  State<SqlEditor> createState() => _SqlEditorState();
}

class _SqlEditorState extends State<SqlEditor> {
  final _vertical = ScrollController();
  final _horizontal = ScrollController();
  String? _measuredText;
  double _measuredWidth = 0;
  int _lineCount = 1;

  void _measure(String text) {
    if (_measuredText == text) return;
    final painter = TextPainter(
      text: TextSpan(text: text, style: _codeStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    _measuredWidth = painter.width;
    _lineCount = '\n'.allMatches(text).length + 1;
    _measuredText = text;
    painter.dispose();
  }

  @override
  void dispose() {
    _vertical.dispose();
    _horizontal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    color: Colors.white,
    child: LayoutBuilder(
      builder: (context, constraints) {
        return ValueListenableBuilder<TextEditingValue>(
          valueListenable: widget.controller,
          builder: (context, value, _) {
            _measure(value.text);
            final width = math.max(
              constraints.maxWidth - 52,
              _measuredWidth + 56,
            );
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 52,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFAFAFB),
                    border: Border(right: BorderSide(color: Color(0xFFE5E7EB))),
                  ),
                  child: CustomPaint(
                    painter: _LineNumbers(_lineCount, _vertical),
                  ),
                ),
                Expanded(
                  child: Scrollbar(
                    controller: _horizontal,
                    notificationPredicate: (notification) =>
                        notification.metrics.axis == Axis.horizontal,
                    child: SingleChildScrollView(
                      controller: _horizontal,
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: width,
                        height: constraints.maxHeight,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          child: Semantics(
                            label: 'SQL editor',
                            child: TextField(
                              controller: widget.controller,
                              readOnly: widget.readOnly,
                              scrollController: _vertical,
                              maxLines: null,
                              expands: true,
                              textAlignVertical: TextAlignVertical.top,
                              style: _codeStyle,
                              strutStyle: const StrutStyle(
                                fontFamily: sqlFont,
                                fontSize: _fontSize,
                                height: _lineHeight / _fontSize,
                                forceStrutHeight: true,
                              ),
                              keyboardType: TextInputType.multiline,
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(20000),
                              ],
                              autocorrect: false,
                              enableSuggestions: false,
                              decoration: const InputDecoration.collapsed(
                                hintText: 'SELECT …',
                              ),
                              onChanged: widget.onChanged,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    ),
  );
}

class _LineNumbers extends CustomPainter {
  _LineNumbers(this.count, this.scroll) : super(repaint: scroll);
  final int count;
  final ScrollController scroll;

  @override
  void paint(Canvas canvas, Size size) {
    final offset = scroll.hasClients ? scroll.offset : 0.0;
    final start = math.max(0, ((offset - 12) / _lineHeight).floor());
    final end = math.min(count, start + (size.height / _lineHeight).ceil() + 2);
    for (var index = start; index < end; index++) {
      final painter = TextPainter(
        text: TextSpan(
          text: '${index + 1}',
          style: const TextStyle(
            fontFamily: sqlFont,
            fontSize: 12,
            color: Color(0xFF9097A1),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(
        canvas,
        Offset(
          size.width - 12 - painter.width,
          12 +
              index * _lineHeight -
              offset +
              (_lineHeight - painter.height) / 2,
        ),
      );
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(_LineNumbers oldDelegate) =>
      oldDelegate.count != count || oldDelegate.scroll != scroll;
}
