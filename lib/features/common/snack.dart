import 'package:flutter/material.dart';

/// Shows a short message at the bottom, replacing any that's showing.
void showSnack(
  BuildContext context,
  String text, {
  String? actionLabel,
  VoidCallback? onAction,
}) => showSnackOn(
  ScaffoldMessenger.of(context),
  text,
  actionLabel: actionLabel,
  onAction: onAction,
);

/// The same, for after the page that asked has closed: grab the messenger
/// with `ScaffoldMessenger.of(context)` before popping.
///
/// A SnackBar with an action stays up forever unless `persist: false`
/// (L-005).
void showSnackOn(
  ScaffoldMessengerState messenger,
  String text, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(text),
      persist: false,
      action: actionLabel == null
          ? null
          : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
    ),
  );
}
