import 'package:flutter/material.dart';

import '../brew/models.dart';
import 'common.dart';

/// The tap a package with [fullName] comes from: `user/tap/name` names its
/// tap; a bare name is from homebrew/core or homebrew/cask.
String tapOfName(String fullName, PackageKind kind) {
  final parts = fullName.split('/');
  if (parts.length == 3) return '${parts[0]}/${parts[1]}';
  return kind == PackageKind.formula ? 'homebrew/core' : 'homebrew/cask';
}

/// The list/tree switch in a page's header: one flat list, or one row per
/// tap with its packages under it. The choice is shared by every page.
class GroupByTapToggle extends StatelessWidget {
  const GroupByTapToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return SegmentedButton<bool>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(
          value: false,
          icon: Icon(Icons.view_list),
          tooltip: 'One list',
        ),
        ButtonSegment(
          value: true,
          icon: Icon(Icons.account_tree_outlined),
          tooltip: 'By tap',
        ),
      ],
      selected: {state.groupByTap},
      onSelectionChanged: (s) => state.setGroupByTap(s.first),
    );
  }
}

/// [items] grouped under their taps, each tap a row that opens and closes.
/// Taps start closed; [expandAll] opens every one (while filtering, so
/// matches aren't hidden). Right-clicking a tap offers to trust it.
class TapTree<T> extends StatefulWidget {
  const TapTree({
    super.key,
    required this.items,
    required this.tapOf,
    required this.itemBuilder,
    this.expandAll = false,
    this.shrinkWrap = false,
  });

  final List<T> items;
  final String Function(T) tapOf;
  final Widget Function(BuildContext, T) itemBuilder;
  final bool expandAll;

  /// For a tree inside another list.
  final bool shrinkWrap;

  @override
  State<TapTree<T>> createState() => _TapTreeState<T>();
}

class _TapTreeState<T> extends State<TapTree<T>> {
  final _open = <String>{};

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<T>>{};
    for (final item in widget.items) {
      groups.putIfAbsent(widget.tapOf(item), () => []).add(item);
    }
    // Official taps first, then by name.
    final taps = groups.keys.toList()
      ..sort((a, b) {
        final oa = a.startsWith('homebrew/') ? 0 : 1;
        final ob = b.startsWith('homebrew/') ? 0 : 1;
        return oa != ob ? oa - ob : a.compareTo(b);
      });

    // One flat list of rows, so long taps scroll lazily.
    final rows = <Object>[];
    for (final t in taps) {
      rows.add(t);
      if (widget.expandAll || _open.contains(t)) rows.addAll(groups[t]!.cast<Object>());
    }
    return ListView.builder(
      shrinkWrap: widget.shrinkWrap,
      physics: widget.shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      itemCount: rows.length,
      itemBuilder: (context, i) {
        final row = rows[i];
        if (row is String) {
          final open = widget.expandAll || _open.contains(row);
          return TapRow(
            tapName: row,
            count: groups[row]!.length,
            open: open,
            onToggle: widget.expandAll
                ? null
                : () => setState(
                    () => open ? _open.remove(row) : _open.add(row),
                  ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(left: 24),
          child: widget.itemBuilder(context, row as T),
        );
      },
    );
  }
}

/// A tap's row in a [TapTree].
class TapRow extends StatelessWidget {
  const TapRow({
    super.key,
    required this.tapName,
    required this.count,
    required this.open,
    this.onToggle,
  });

  final String tapName;
  final int count;
  final bool open;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final tap = state.tap(tapName);
    return TapContextMenu(
      tap: tap,
      child: ListTile(
        dense: true,
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(open ? Icons.expand_more : Icons.chevron_right),
            const SizedBox(width: 4),
            Icon(tap?.official ?? tapName.startsWith('homebrew/')
                ? Icons.verified
                : Icons.source),
          ],
        ),
        title: Row(
          children: [
            Text(tapName, style: const TextStyle(fontWeight: FontWeight.w600)),
            if (tap != null && !tap.trusted)
              Tag('not trusted', color: scheme.error),
          ],
        ),
        trailing: Text('$count', style: TextStyle(color: scheme.outline)),
        onTap: onToggle,
      ),
    );
  }
}

/// Right-click (or long-press) on [child] for a menu to trust [tap] or stop
/// trusting it. Official taps, and taps we don't know, get no menu.
class TapContextMenu extends StatelessWidget {
  const TapContextMenu({super.key, required this.tap, required this.child});

  final Tap? tap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = tap;
    if (t == null || t.official) return child;
    return GestureDetector(
      onSecondaryTapUp: (d) => _show(context, t, d.globalPosition),
      onLongPressStart: (d) => _show(context, t, d.globalPosition),
      child: child,
    );
  }

  Future<void> _show(BuildContext context, Tap t, Offset at) async {
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        at & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem(
          value: 'trust',
          child: ListTile(
            dense: true,
            leading: Icon(
              t.trusted ? Icons.remove_moderator_outlined : Icons.verified_user,
            ),
            title: Text(t.trusted ? 'Stop trusting' : 'Trust'),
          ),
        ),
      ],
    );
    if (choice == 'trust' && context.mounted) {
      await toggleTapTrust(context, t);
    }
  }
}

/// Asks, then trusts [t] as a whole, or stops trusting it.
Future<void> toggleTapTrust(BuildContext context, Tap t) async {
  final ok = await confirm(
    context,
    title: t.trusted ? 'Stop trusting ${t.name}?' : 'Trust ${t.name}?',
    message: t.trusted
        ? 'Homebrew will refuse to load its formulae, casks and '
              'commands, except any you trust one by one.'
        : 'Homebrew may then run code from every formula, cask and '
              'command in it, now and later. Only trust taps you '
              'know.',
    action: t.trusted ? 'Stop trusting' : 'Trust',
  );
  if (!ok || !context.mounted) return;
  final brew = AppScope.read(context).brew;
  await runTask(
    context,
    t.trusted
        ? brew.untrust(t.name, TrustKind.tap)
        : brew.trust(t.name, TrustKind.tap),
    trustRetries: 0,
  );
}
