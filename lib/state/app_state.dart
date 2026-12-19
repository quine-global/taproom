import 'package:flutter/foundation.dart';

import '../brew/brew_client.dart';
import '../brew/models.dart';

/// Everything the app knows about the local Homebrew install. Pages read
/// from here; anything that changes the install calls [refresh] afterwards.
class AppState extends ChangeNotifier {
  AppState(this.brew);

  final BrewClient brew;

  List<Package> installed = const [];
  List<OutdatedEntry> outdated = const [];
  List<Tap> taps = const [];
  TrustList trust = TrustList.empty;

  /// Also report casks that update themselves or have version :latest.
  bool greedy = false;

  /// Show lists grouped under their taps (a tree) instead of flat.
  bool groupByTap = false;
  bool loading = false;
  Object? error;

  Future<void> refresh() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        brew.installed(),
        brew.outdated(greedy: greedy),
        brew.taps(),
        brew.trustList(),
      ]);
      installed = results[0] as List<Package>;
      outdated = results[1] as List<OutdatedEntry>;
      taps = results[2] as List<Tap>;
      trust = results[3] as TrustList;
    } catch (e) {
      error = e;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> setGreedy(bool value) async {
    greedy = value;
    await refresh();
  }

  void setGroupByTap(bool value) {
    groupByTap = value;
    notifyListeners();
  }

  Tap? tap(String name) => taps.where((t) => t.name == name).firstOrNull;

  /// Whether Homebrew may load [p]: it's from an official or trusted tap,
  /// or trusted on its own. A tap we don't know of counts as trusted, so
  /// nothing is flagged on a guess.
  bool isTrusted(Package p) {
    final t = p.tap == null ? null : tap(p.tap!);
    return t == null || t.trusted || trust.contains(p.fullName, p.kind);
  }

  Package? installedPackage(String name, PackageKind kind) {
    for (final p in installed) {
      if (p.kind == kind && (p.name == name || p.fullName == name)) return p;
    }
    return null;
  }
}
