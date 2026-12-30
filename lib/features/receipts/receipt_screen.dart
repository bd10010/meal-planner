import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/providers.dart';
import '../../domain/ingredients/scaler.dart';
import '../../domain/ingredients/units.dart';
import '../../domain/planner/day.dart';
import '../../domain/receipts/receipt_match.dart';
import '../../domain/receipts/receipt_ocr.dart';
import '../../domain/receipts/receipt_parser.dart';
import '../../domain/receipts/receipt_review.dart';
import '../../domain/receipts/receipt_rows.dart';
import '../common/money.dart';
import '../common/sheets.dart';
import '../account/share_prices.dart';
import '../common/snack.dart';
import '../pantry/pantry_add.dart';
import '../pantry/pantry_format.dart';
import '../pantry/pantry_providers.dart';
import '../plan/plan_format.dart';
import 'receipt_providers.dart';

/// A scanned receipt's review (2b, D-067): reads the [photos], then shows
/// each line as food (into the pantry), "What's this?" or not food, for the
/// owner to fix before anything is saved (D-004).
class ReceiptScreen extends ConsumerStatefulWidget {
  const ReceiptScreen({super.key, required this.photos});

  final List<String> photos;

  @override
  ConsumerState<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends ConsumerState<ReceiptScreen> {
  ReviewedReceipt? _receipt;

  /// Why there's nothing to review.
  String? _problem;

  /// What the shopping list wanted, offered when saying what a line is.
  List<String> _wanted = const [];

  bool _saving = false;

  /// The owner has changed something (a line, the store, the day), so
  /// leaving asks first.
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    // Taken before the first wait: the owner may leave while it reads.
    final scanner = ref.read(receiptScannerProvider);
    final log = ref.read(receiptTextLogProvider);
    final repo = ref.read(receiptRepositoryProvider);
    final now = ref.read(clockProvider)();
    final pages = <OcrPage>[];
    try {
      for (final p in widget.photos) {
        pages.add(await scanner.read(p));
      }
    } on Object catch (e) {
      if (mounted) {
        setState(() => _problem = "The photo couldn't be read ($e).");
      }
      return;
    } finally {
      unawaited(scanner.discard(widget.photos));
    }
    // Saved or not, for calibrating the rules (D-068).
    unawaited(log.keep(pages, now));
    final today = Day.of(now);
    final draft = const RuleReceiptParser().parse(
      rowsOfPages(pages),
      today: today,
    );
    final answers = await repo.answers(draft.store);
    if (!mounted) return;
    final wanted = await _shoppingNames();
    if (!mounted) return;
    if (draft.items.isEmpty) {
      setState(() => _problem = 'No prices found on this receipt.');
      return;
    }
    setState(() {
      _wanted = wanted;
      _receipt = ReviewedReceipt(
        store: draft.store,
        day: draft.date ?? today,
        totalCents: draft.totalCents,
        subtotalCents: draft.subtotalCents,
        pages: pages,
        lines: [
          for (final item in draft.items)
            ReviewedLine.guessed(
              item,
              guessItem(
                item,
                answer: answers[receiptTextKey(item.text)],
                wanted: wanted,
                store: draft.store,
              ),
            ),
        ],
      );
    });
  }

  /// The shopping list's names (the list the Shopping tab shows), held
  /// while waiting so the provider runs (L-028).
  Future<List<String>> _shoppingNames() async {
    final done = Completer<List<String>>();
    final sub = ref.listenManual(pantryChipsProvider, (_, rows) {
      if (rows != null && !done.isCompleted) {
        done.complete([for (final r in rows) r.name]);
      }
    }, fireImmediately: true);
    try {
      return await done.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () => const [],
      );
    } finally {
      sub.close();
    }
  }

  void _update(ReviewedReceipt r) => setState(() {
    _receipt = r;
    _changed = true;
  });

  /// Back, or the ✕: leaves at once unless the owner changed something.
  Future<void> _onBack() async {
    if (_changed && !_saving) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Leave without saving?'),
          content: const Text(
            "Nothing from this receipt goes into the pantry, and what you "
            "said about its lines isn't kept.",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep reviewing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Leave'),
            ),
          ],
        ),
      );
      if (leave != true) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _openLine(int index) async {
    final receipt = _receipt!;
    final line = receipt.lines[index];
    final answer = await showAppSheet<_Answer>(
      context,
      scrollControlled: true,
      builder: (_) => _LineSheet(line: line, wanted: _wanted),
    );
    if (answer == null || !mounted) return;
    final changed = switch (answer) {
      _Food(:final text) => switch (typedItem(text)) {
        null => line.answered(ReceiptKind.unknown, name: ''),
        final t => line.answered(
          ReceiptKind.food,
          name: t.name,
          quantity: t.quantity,
          unit: t.unit,
        ),
      },
      _NotFood() => line.answered(ReceiptKind.notFood),
      _Skip() => line.answered(ReceiptKind.unknown),
    };
    _update(receipt.copyWith(lines: [...receipt.lines]..[index] = changed));
  }

  Future<void> _pickStore() async {
    final store = await showAppSheet<String>(
      context,
      scrollControlled: true,
      builder: (_) => _StoreSheet(store: _receipt!.store),
    );
    if (store != null && mounted) {
      _update(_receipt!.copyWith(store: store));
    }
  }

  Future<void> _pickDay(Day today) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _receipt!.day.localMidnight,
      firstDate: today.add(-365).localMidnight,
      lastDate: today.localMidnight,
      helpText: 'Day shopped',
    );
    if (picked != null && mounted) {
      _update(_receipt!.copyWith(day: Day.of(picked)));
    }
  }

  Future<void> _save() async {
    final receipt = _receipt!;
    if (_saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final repo = ref.read(receiptRepositoryProvider);
    final pantry = ref.read(shownPantryProvider);
    final saved = await repo.save(receipt, pantryId: pantry?.id);
    final n = saved.pantryItemIds.length;
    navigator.pop();
    showSnackOn(
      messenger,
      n == 0
          ? 'Receipt saved'
          : 'Added ${plural(n, 'item')} to ${pantry?.name ?? 'the pantry'}',
      actionLabel: 'Undo',
      onAction: () => repo.undo(saved),
    );
  }

  @override
  Widget build(BuildContext context) {
    final receipt = _receipt;
    final today = Day.of(ref.watch(clockProvider)());
    // Keeps the shopping list's names loaded while reading.
    ref.watch(pantryChipsProvider);
    final food = receipt?.of(ReceiptKind.food).length ?? 0;
    final pantry = ref.watch(shownPantryProvider)?.name ?? 'the pantry';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: const CloseButton(),
          title: const Text('Receipt'),
        ),
        body: switch ((receipt, _problem)) {
          (_, final problem?) => _Problem(problem),
          (final r?, _) => _review(r, today),
          _ => const _Reading(),
        },
        // Pinned at the foot, above any snack (L-073).
        bottomNavigationBar: receipt == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(
                      food == 0
                          ? 'Save receipt'
                          : 'Add ${plural(food, 'item')} to $pantry',
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _review(ReviewedReceipt r, Day today) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final indexed = r.lines.indexed.toList();
    List<Widget> tiles(ReceiptKind kind) => [
      for (final (i, l) in indexed)
        if (l.kind == kind) _LineTile(line: l, onTap: () => _openLine(i)),
    ];
    final unknown = tiles(ReceiptKind.unknown);
    final food = tiles(ReceiptKind.food);
    final notFood = tiles(ReceiptKind.notFood);
    final unread = r.unreadCents;

    Widget heading(String text, [String? help]) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: theme.textTheme.titleSmall),
          if (help != null) Text(help, style: muted),
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        ListTile(
          leading: const Icon(Icons.storefront_outlined),
          title: Text(r.store ?? 'Which store?'),
          subtitle: const Text('Store'),
          onTap: _pickStore,
        ),
        ListTile(
          leading: const Icon(Icons.event_outlined),
          title: Text(
            r.day == today ? 'Today · ${shortDate(r.day)}' : shortDate(r.day),
          ),
          subtitle: const Text('Day shopped'),
          onTap: () => _pickDay(today),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            [
              plural(r.lines.length, 'line'),
              formatCents(r.linesCents),
              if (r.totalCents case final t?) 'total ${formatCents(t)}',
            ].join(' · '),
            style: muted,
          ),
        ),
        const SharedPricesNote(),
        if (unread != null && unread > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              'Some lines may not have been read: the subtotal is '
              '${formatCents(r.subtotalCents!)}, the lines come to '
              '${formatCents(r.linesCents)}.',
              style: muted?.copyWith(color: theme.colorScheme.error),
            ),
          ),
        if (unknown.isNotEmpty) ...[
          heading(
            "What's this? (${unknown.length})",
            'Tap one to say what it is. Left as it is, it\'s skipped.',
          ),
          ...unknown,
        ],
        if (food.isNotEmpty) ...[
          heading('Food (${food.length})', 'Goes into the pantry'),
          ...food,
        ],
        if (notFood.isNotEmpty)
          ExpansionTile(
            title: Text('Not food (${notFood.length})'),
            subtitle: const Text('Left out of the pantry'),
            children: notFood,
          ),
      ],
    );
  }
}

class _Reading extends StatelessWidget {
  const _Reading();

  @override
  Widget build(BuildContext context) => const Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircularProgressIndicator(),
        SizedBox(height: 16),
        Text('Reading the receipt…'),
      ],
    ),
  );
}

class _Problem extends StatelessWidget {
  const _Problem(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Lay the receipt flat in good light, with its whole width in '
              'the photo. A long one can take several photos, top to bottom.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.document_scanner_outlined),
              label: const Text('Scan again'),
              onPressed: () => _scanAgain(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _scanAgain(BuildContext context) async {
    final container = ProviderScope.containerOf(context);
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    await scanReceiptInteractive(
      container.read(receiptScannerProvider),
      router,
      messenger,
    );
  }
}

/// One line: food as the pantry will call it, with its amount; otherwise
/// as printed. The price on the right.
class _LineTile extends StatelessWidget {
  const _LineTile({required this.line, required this.onTap});

  final ReviewedLine line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final printed = line.item.text.isEmpty
        ? "Can't read this line"
        : line.item.text;
    final amount = receiptAmount(line);
    final (title, subtitle) = switch (line.kind) {
      ReceiptKind.food => (
        [capitalized(line.name), if (amount.isNotEmpty) amount].join(' · '),
        printed,
      ),
      ReceiptKind.unknown => (printed, 'Tap to say what it is'),
      ReceiptKind.notFood => (printed, null),
    };
    return ListTile(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: Text(formatCents(line.item.cents)),
      onTap: onTap,
    );
  }
}

/// How much a line bought: "1 gallon", "12"; a weight from the store's
/// scale as printed ("2.31 lb", not the kitchen's "2⅓ lb"), so editing the
/// line keeps it.
@visibleForTesting
String receiptAmount(ReviewedLine line) {
  final (q, unit) = (line.quantity, unitByKey(line.unit));
  if (q != null && unit != null && q == line.item.weight) {
    final n = q.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    return '$n ${unit.label(q)}';
  }
  return formatAmount(quantity: q, unitKey: line.unit);
}

/// What the owner said a line is.
sealed class _Answer {
  const _Answer();
}

/// Food, as typed ("8 oz mozzarella").
class _Food extends _Answer {
  const _Food(this.text);
  final String text;
}

class _NotFood extends _Answer {
  const _NotFood();
}

class _Skip extends _Answer {
  const _Skip();
}

/// One line's sheet: what it is, typed as on the pantry's "+" (an amount
/// and a name), or one of the shopping list's names; or not food; or skip.
class _LineSheet extends StatefulWidget {
  const _LineSheet({required this.line, required this.wanted});

  final ReviewedLine line;
  final List<String> wanted;

  @override
  State<_LineSheet> createState() => _LineSheetState();
}

class _LineSheetState extends State<_LineSheet> {
  // The sheet's own (L-023).
  late final TextEditingController _text;

  ReviewedLine get _line => widget.line;

  /// "1 gallon whole milk", or the name alone.
  String _typed(String name) {
    final amount = receiptAmount(_line);
    return [if (amount.isNotEmpty) amount, name].join(' ');
  }

  @override
  void initState() {
    super.initState();
    final start = _line.kind == ReceiptKind.notFood ? '' : _typed(_line.name);
    // Selected, so typing replaces the app's reading; a tap edits it.
    _text = TextEditingController(text: start)
      ..selection = TextSelection(baseOffset: 0, extentOffset: start.length);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _answer(_Answer a) {
    unfocus(); // L-010
    Navigator.pop(context, a);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final printed = _line.item.text.isEmpty
        ? "Can't read this line"
        : _line.item.text;
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SheetScaffold(
        title: printed,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              formatCents(_line.item.cents) +
                  (_line.item.saved > 0
                      ? ' (${formatCents(_line.item.saved)} off)'
                      : ''),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              autofocus: _line.kind == ReceiptKind.unknown,
              textInputAction: TextInputAction.done,
              onSubmitted: (t) => _answer(_Food(t)),
              decoration: const InputDecoration(
                labelText: 'What is it?',
                hintText: '8 oz mozzarella',
                helperText: 'With how much, if you like',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (widget.wanted.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('On the shopping list', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final w in widget.wanted)
                    ActionChip(
                      label: Text(w),
                      onPressed: () => _answer(_Food(_typed(w.toLowerCase()))),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                if (_line.kind != ReceiptKind.notFood)
                  TextButton(
                    onPressed: () => _answer(const _NotFood()),
                    child: const Text('Not food'),
                  ),
                if (_line.kind != ReceiptKind.unknown)
                  TextButton(
                    onPressed: () => _answer(const _Skip()),
                    child: const Text('Skip'),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: () => _answer(_Food(_text.text)),
                  child: Text(
                    _line.kind == ReceiptKind.food ? 'Done' : "It's food",
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The store: one the app knows, or another typed in.
class _StoreSheet extends StatefulWidget {
  const _StoreSheet({required this.store});

  final String? store;

  @override
  State<_StoreSheet> createState() => _StoreSheetState();
}

class _StoreSheetState extends State<_StoreSheet> {
  final _other = TextEditingController(); // L-023

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  void _done(String store) {
    unfocus();
    if (store.trim().isNotEmpty) Navigator.pop(context, store.trim());
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SheetScaffold(
        title: 'Store',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final s in receiptStores.keys)
                  ChoiceChip(
                    label: Text(s),
                    selected: s == widget.store,
                    onSelected: (_) => _done(s),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _other,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.words,
              onSubmitted: _done,
              decoration: const InputDecoration(
                labelText: 'Another store',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
