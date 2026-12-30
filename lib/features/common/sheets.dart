import 'package:flutter/material.dart';

/// Ends any typing, so the keyboard doesn't come back when a sheet or
/// dialog closes and focus returns to the text box (L-010).
void unfocus() => FocusManager.instance.primaryFocus?.unfocus();

/// Every bottom sheet in the app goes through here (L-012).
///
/// `useSafeArea` on its own only keeps a sheet clear of the status bar:
/// Flutter leaves the bottom inset (the phone's 3-button bar) to the sheet's
/// content, so the content is wrapped in a bottom SafeArea. Sheets open on
/// the root navigator, so they cover the bottom tabs.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool scrollControlled = false,
}) {
  unfocus();
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: scrollControlled,
    useRootNavigator: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(top: false, child: builder(ctx)),
  );
}

/// A sheet whose content can be taller than the screen: a title row, then
/// [child] scrolling below it, at most 3/4 of the screen high. With
/// [avoidKeyboard] (a sheet with a text box), it sits above the keyboard
/// and gets shorter by its height, so the box stays in sight.
class SheetScaffold extends StatelessWidget {
  const SheetScaffold({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.footer,
    this.avoidKeyboard = false,
  });

  final String title;
  final Widget child;

  /// Stays in view below [child], which scrolls: the button that finishes a
  /// sheet too tall to fit above the keyboard.
  final Widget? footer;
  final List<Widget> actions;
  final bool avoidKeyboard;

  @override
  Widget build(BuildContext context) {
    final keyboard = avoidKeyboard
        ? MediaQuery.viewInsetsOf(context).bottom
        : 0.0;
    final sheet = ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.75 - keyboard,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                ...actions,
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: child,
            ),
          ),
          if (footer case final footer?)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: footer,
            ),
        ],
      ),
    );
    // Always wrapped: adding the Padding only with the keyboard up would
    // rebuild the sheet, and its text box would lose focus and close the
    // keyboard again (L-127).
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: sheet,
    );
  }
}

/// Asks for one line of text. Returns null when cancelled or left blank.
Future<String?> askText(
  BuildContext context, {
  required String title,
  String hint = '',
  String initial = '',
  String action = 'Add',
  TextInputType? keyboardType,
  String? suffix,
}) async {
  unfocus();
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => _TextDialog(
      title: title,
      hint: hint,
      initial: initial,
      action: action,
      keyboardType: keyboardType,
      suffix: suffix,
    ),
  );
  final text = result?.trim();
  return (text == null || text.isEmpty) ? null : text;
}

/// [askText]'s dialog. It owns its text controller: the dialog is still on
/// screen during its closing animation, so disposing the controller as soon
/// as `showDialog` returns broke the box (L-023).
class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.hint,
    required this.initial,
    required this.action,
    required this.keyboardType,
    required this.suffix,
  });

  final String title;
  final String hint;
  final String initial;
  final String action;
  final TextInputType? keyboardType;
  final String? suffix;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: widget.keyboardType,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          hintText: widget.hint,
          suffixText: widget.suffix,
        ),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(widget.action),
        ),
      ],
    );
  }
}
