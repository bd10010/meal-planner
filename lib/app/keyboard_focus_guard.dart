import 'package:flutter/widgets.dart';

/// Drops a text box's focus when the keyboard closes under it (L-010).
///
/// Android's back button hides the keyboard but leaves the box focused.
/// Flutter then hands focus back to that box whenever a sheet, dialog or
/// page above it closes, and the keyboard pops up again uninvited.
/// Unfocusing as soon as the keyboard goes away prevents that.
/// (Copied from the Reminders app, where it was found and fixed.)
class KeyboardFocusGuard extends StatefulWidget {
  const KeyboardFocusGuard({super.key, required this.child});

  final Widget child;

  @override
  State<KeyboardFocusGuard> createState() => _KeyboardFocusGuardState();
}

class _KeyboardFocusGuardState extends State<KeyboardFocusGuard>
    with WidgetsBindingObserver {
  double _inset = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    // If a crash skipped dispose(), this observer outlives its widget
    // (L-020). Never touch a dead context.
    if (!mounted) return;
    final inset = View.maybeOf(context)?.viewInsets.bottom ?? 0;
    final keyboardClosed = _inset > 0 && inset == 0;
    _inset = inset;
    if (!keyboardClosed) return;
    // Only a text box: when a sheet opens over a box, focus has already
    // moved to the sheet.
    final focus = FocusManager.instance.primaryFocus;
    final inTextBox =
        focus?.context?.findAncestorWidgetOfExactType<EditableText>() != null;
    if (inTextBox) focus!.unfocus();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
