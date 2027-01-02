import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The divider owns layout state so resizing does not rebuild the playground.
class SplitPane extends StatefulWidget {
  const SplitPane({
    super.key,
    required this.axis,
    required this.first,
    required this.second,
    required this.initialFraction,
    required this.minFirst,
    required this.minSecond,
    required this.label,
  });

  final Axis axis;
  final Widget first;
  final Widget second;
  final double initialFraction;
  final double minFirst;
  final double minSecond;
  final String label;

  @override
  State<SplitPane> createState() => _SplitPaneState();
}

class _SplitPaneState extends State<SplitPane> {
  static const _handleSize = 12.0;
  late double _fraction = widget.initialFraction;
  final _focus = FocusNode();
  bool _hovering = false;
  int? _pointer;
  double _origin = 0;
  double _originSize = 0;

  bool get _horizontal => widget.axis == Axis.horizontal;

  double _coordinate(Offset position) =>
      _horizontal ? position.dx : position.dy;

  void _resize(double desired, double total, double min, double max) {
    final size = desired.clamp(min, max).toDouble();
    if (total <= 0 || (_fraction * total - size).abs() < 0.1) return;
    setState(() => _fraction = size / total);
  }

  void _reset() => setState(() => _fraction = widget.initialFraction);

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final extent = _horizontal ? constraints.maxWidth : constraints.maxHeight;
      final total = math.max(0.0, extent - _handleSize);
      // If the viewport becomes temporarily undersized, keep both panes visible.
      final min = math.min(widget.minFirst, total / 2);
      final max = math.max(min, total - math.min(widget.minSecond, total / 2));
      final size = (_fraction * total).clamp(min, max).toDouble();
      void step(double delta) => _resize(size + delta, total, min, max);
      final active = _hovering || _pointer != null || _focus.hasFocus;

      final handle = Semantics(
        container: true,
        label: widget.label,
        enabled: true,
        focusable: true,
        focused: _focus.hasFocus,
        value: '${size.round()} pixels',
        increasedValue: '${math.min(max, size + 24).round()} pixels',
        decreasedValue: '${math.max(min, size - 24).round()} pixels',
        onIncrease: size < max ? () => step(24) : null,
        onDecrease: size > min ? () => step(-24) : null,
        child: Focus(
          focusNode: _focus,
          onFocusChange: (_) => setState(() {}),
          onKeyEvent: (_, event) {
            if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
              return KeyEventResult.ignored;
            }
            final key = event.logicalKey;
            if (key == LogicalKeyboardKey.home) {
              _reset();
            } else if (key ==
                (_horizontal
                    ? LogicalKeyboardKey.arrowLeft
                    : LogicalKeyboardKey.arrowUp)) {
              step(-24);
            } else if (key ==
                (_horizontal
                    ? LogicalKeyboardKey.arrowRight
                    : LogicalKeyboardKey.arrowDown)) {
              step(24);
            } else {
              return KeyEventResult.ignored;
            }
            return KeyEventResult.handled;
          },
          child: MouseRegion(
            cursor: _horizontal
                ? SystemMouseCursors.resizeColumn
                : SystemMouseCursors.resizeRow,
            onEnter: (_) => setState(() => _hovering = true),
            onExit: (_) => setState(() => _hovering = false),
            child: Tooltip(
              message: 'Drag to resize · double-click to reset',
              waitDuration: const Duration(milliseconds: 650),
              child: GestureDetector(
                onDoubleTap: _reset,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) {
                    if (_pointer != null ||
                        (event.kind == PointerDeviceKind.mouse &&
                            event.buttons != kPrimaryMouseButton))
                      return;
                    _focus.requestFocus();
                    setState(() {
                      _pointer = event.pointer;
                      _origin = _coordinate(event.position);
                      _originSize = size;
                    });
                  },
                  onPointerMove: (event) {
                    if (_pointer != event.pointer) return;
                    _resize(
                      _originSize + _coordinate(event.position) - _origin,
                      total,
                      min,
                      max,
                    );
                  },
                  onPointerUp: (event) {
                    if (_pointer == event.pointer)
                      setState(() => _pointer = null);
                  },
                  onPointerCancel: (event) {
                    if (_pointer == event.pointer)
                      setState(() => _pointer = null);
                  },
                  child: Container(
                    width: _horizontal ? _handleSize : double.infinity,
                    height: _horizontal ? double.infinity : _handleSize,
                    color: active
                        ? const Color(0xFFE0EEEB)
                        : Colors.transparent,
                    child: Center(
                      child: Container(
                        width: _horizontal ? 3 : 38,
                        height: _horizontal ? 38 : 3,
                        decoration: BoxDecoration(
                          color: active
                              ? const Color(0xFF087F72)
                              : const Color(0xFFBBC1C8),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return Flex(
        direction: widget.axis,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: _horizontal ? size : null,
            height: _horizontal ? null : size,
            child: widget.first,
          ),
          handle,
          Expanded(child: widget.second),
        ],
      );
    },
  );
}
