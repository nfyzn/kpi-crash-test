import 'package:flutter/material.dart';

class ScenarioChoice {
  const ScenarioChoice(this.title, this.asset, this.detail);
  final String title;
  final String asset;
  final String detail;
}

class ScenarioPicker extends StatefulWidget {
  const ScenarioPicker({
    super.key,
    required this.choices,
    required this.selected,
    required this.enabled,
    required this.onSelected,
  });

  final List<ScenarioChoice> choices;
  final int selected;
  final bool enabled;
  final ValueChanged<int> onSelected;

  @override
  State<ScenarioPicker> createState() => _ScenarioPickerState();
}

class _ScenarioPickerState extends State<ScenarioPicker> {
  final _menu = MenuController();
  final _focus = FocusNode();
  bool _open = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _toggle() {
    if (!widget.enabled) return;
    if (_menu.isOpen) {
      _menu.close();
    } else {
      _menu.open();
    }
  }

  @override
  Widget build(BuildContext context) {
    final choice = widget.choices[widget.selected];
    return LayoutBuilder(
      builder: (context, constraints) => MenuAnchor(
        controller: _menu,
        childFocusNode: _focus,
        alignmentOffset: const Offset(0, 5),
        crossAxisUnconstrained: false,
        style: MenuStyle(
          alignment: AlignmentDirectional.bottomStart,
          backgroundColor: const WidgetStatePropertyAll(Colors.white),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(7),
          padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
          fixedSize: WidgetStatePropertyAll(
            Size.fromWidth(constraints.maxWidth),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          ),
          side: const WidgetStatePropertyAll(
            BorderSide(color: Color(0xFFDCE0E5)),
          ),
        ),
        onOpen: () => setState(() => _open = true),
        onClose: () => setState(() => _open = false),
        menuChildren: [
          for (var index = 0; index < widget.choices.length; index++)
            MenuItemButton(
              semanticsLabel: widget.choices[index].title,
              onPressed: widget.enabled ? () => widget.onSelected(index) : null,
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                ),
                minimumSize: const WidgetStatePropertyAll(Size(0, 50)),
                backgroundColor: WidgetStateProperty.resolveWith(
                  (states) =>
                      states.contains(WidgetState.hovered) ||
                          states.contains(WidgetState.focused)
                      ? const Color(0xFFF0F4F4)
                      : index == widget.selected
                      ? const Color(0xFFF1F8F6)
                      : Colors.transparent,
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              leadingIcon: SizedBox(
                width: 18,
                child: index == widget.selected
                    ? const Icon(
                        Icons.check,
                        color: Color(0xFF087F72),
                        size: 18,
                      )
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.choices[index].title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    widget.choices[index].detail,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF69717D),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
        ],
        builder: (context, controller, child) => Semantics(
          label: 'Scenario ${choice.title}',
          button: true,
          expanded: _open,
          enabled: widget.enabled,
          onTap: widget.enabled ? _toggle : null,
          excludeSemantics: true,
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              focusNode: _focus,
              onPressed: widget.enabled ? _toggle : null,
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1E293B),
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                minimumSize: const Size(0, 48),
                side: BorderSide(
                  color: _open
                      ? const Color(0xFF087F72)
                      : const Color(0xFFDCE0E5),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Scenario',
                          style: TextStyle(
                            color: Color(0xFF69717D),
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          choice.title,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    _open ? Icons.expand_less : Icons.expand_more,
                    size: 19,
                    color: const Color(0xFF69717D),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
