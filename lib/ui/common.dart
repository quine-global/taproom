import 'dart:io';

import 'package:flutter/material.dart';

import '../brew/brew_client.dart';
import '../brew/models.dart';
import '../state/app_state.dart';
import 'task_dialog.dart';

/// Makes the [AppState] available to the widget tree.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  /// Reads the state and rebuilds the caller when it changes.
  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Reads the state without subscribing, for use in callbacks.
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// Runs [task] in a dialog showing its live output, then refreshes the app
/// state. Returns whether the command succeeded.
///
/// If Homebrew refused because a tap isn't trusted, asks whether to trust
/// it (or just the package) and, if so, runs [task] again. A package can
/// need several (its dependencies' taps), so this repeats a few times.
Future<bool> runTask(
  BuildContext context,
  BrewTask task, {
  int trustRetries = 3,
}) async {
  final state = AppScope.read(context);
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => TaskDialog(task: task),
  );
  // Not awaited: the lists update in place once brew answers.
  state.refresh();
  if (task.succeeded || trustRetries == 0 || !context.mounted) {
    return task.succeeded;
  }
  final refusal = UntrustedRefusal.find(task.output);
  if (refusal == null || !await trustFor(context, refusal)) return false;
  if (!context.mounted) return false;
  return runTask(context, task.again(), trustRetries: trustRetries - 1);
}

/// Asks whether to trust what [refusal] names, or its whole tap, and runs
/// `brew trust` for the choice. Returns whether something was trusted.
Future<bool> trustFor(BuildContext context, UntrustedRefusal refusal) async {
  final kind = refusal.kind.name;
  final choice = await showDialog<(String, TrustKind)>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Trust ${refusal.tap}?'),
      content: SizedBox(
        width: 480,
        child: Text(
          '${refusal.tap} isn\'t trusted, so Homebrew won\'t load the '
          '$kind ${refusal.name} from it.\n\n'
          'Trusting lets Homebrew run code from the tap on this Mac, so '
          'only trust taps you know. Trusting the $kind covers only it; '
          'trusting the tap covers everything in it, now and later.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        OutlinedButton(
          onPressed: () =>
              Navigator.pop(context, (refusal.tap, TrustKind.tap)),
          child: const Text('Trust the tap'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(context, (refusal.name, refusal.kind)),
          child: Text('Trust this $kind'),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return false;
  final brew = AppScope.read(context).brew;
  return runTask(
    context,
    brew.trust(choice.$1, choice.$2),
    trustRetries: 0,
  );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  String action = 'OK',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

void openUrl(String url) => Process.run('open', [url]);

IconData kindIcon(PackageKind kind) =>
    kind == PackageKind.formula ? Icons.terminal : Icons.apps;

/// Title row + optional controls shown at the top of every page.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.actions = const [],
    this.bottom,
  });

  final String title;
  final List<Widget> actions;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(width: 12),
              if (state.loading)
                const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              const Spacer(),
              ...actions,
              IconButton(
                tooltip: 'Reload',
                onPressed: state.loading ? null : state.refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          if (state.error != null) ...[
            const SizedBox(height: 8),
            ErrorBanner(state.error!),
          ],
          if (bottom != null) ...[const SizedBox(height: 12), bottom!],
        ],
      ),
    );
  }
}

/// Shows an error. When it's Homebrew refusing an untrusted tap, it also
/// offers to trust it, then calls [onTrusted].
class ErrorBanner extends StatelessWidget {
  const ErrorBanner(this.error, {super.key, this.onTrusted});

  final Object error;
  final VoidCallback? onTrusted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final refusal = UntrustedRefusal.find('$error');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: SelectableText(
              '$error',
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
          if (refusal != null) ...[
            const SizedBox(width: 12),
            FilledButton.icon(
              icon: const Icon(Icons.verified_user_outlined),
              label: const Text('Trust…'),
              onPressed: () async {
                if (await trustFor(context, refusal)) onTrusted?.call();
              },
            ),
          ],
        ],
      ),
    );
  }
}

class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.secondary;
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: c),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key, this.icon = Icons.inbox});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.outline;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: color),
          const SizedBox(height: 12),
          Text(message, style: TextStyle(color: color)),
        ],
      ),
    );
  }
}

/// A search box used to filter lists.
class FilterField extends StatelessWidget {
  const FilterField({super.key, required this.onChanged, this.hint = 'Filter'});

  final ValueChanged<String> onChanged;
  final String hint;

  @override
  Widget build(BuildContext context) => TextField(
    onChanged: onChanged,
    decoration: InputDecoration(
      isDense: true,
      prefixIcon: const Icon(Icons.filter_list),
      hintText: hint,
      border: const OutlineInputBorder(),
    ),
  );
}
