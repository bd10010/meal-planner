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
/// [child] scrolling below it, at most 3/4 of the screen high.
class SheetScaffold extends StatelessWidget {
  const SheetScaffold({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
  });

  final String title;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.75,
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
        ],
      ),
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
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: keyboardType,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: hint, suffixText: suffix),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, controller.text),
          child: Text(action),
        ),
      ],
    ),
  );
  controller.dispose();
  final text = result?.trim();
  return (text == null || text.isEmpty) ? null : text;
}
