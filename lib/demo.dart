// The app on a made-up Homebrew, for a browser: CI builds this for the web
// and takes a screenshot of it (ci/screenshot.dagger). A browser can't run
// brew, so every query is answered from the data below.
import 'dart:convert';
import 'dart:io' show ProcessResult;

import 'package:flutter/material.dart';

import 'brew/brew_client.dart';
import 'main.dart';
import 'state/app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(
    BrewClient(brewPath: '/opt/homebrew/bin/brew', runner: _fakeBrew),
  );
  state.refresh();
  runApp(HomebrewExplorerApp(state: state));
}

Future<ProcessResult> _fakeBrew(
  String exe,
  List<String> args,
  Map<String, String> env,
) async {
  final out = switch (args.first) {
    'info' => _info,
    'outdated' => _outdated,
    'tap-info' => _taps,
    'trust' => const {
      'taps': [],
      'formulae': [],
      'casks': [],
      'commands': [],
    },
    _ => null,
  };
  return out == null
      ? ProcessResult(0, 1, '', 'Not in the demo: brew ${args.join(' ')}')
      : ProcessResult(0, 0, jsonEncode(out), '');
}

Map<String, Object> _formula(
  String name,
  String version,
  String desc, {
  bool requested = true,
  bool outdated = false,
  String tap = 'homebrew/core',
}) => {
  'name': name,
  'full_name': tap == 'homebrew/core' ? name : '$tap/$name',
  'tap': tap,
  'desc': desc,
  'versions': {'stable': version},
  'installed': [
    {'version': version, 'installed_on_request': requested},
  ],
  'outdated': outdated,
};

final _info = {
  'formulae': [
    _formula('dagger', '0.20.6', 'Portable devkit for CI/CD pipelines',
        tap: 'dagger/tap'),
    _formula('git', '2.53.0', 'Distributed revision control system'),
    _formula('go-task', '3.46.3', 'Task runner/build tool that aims to be '
        'simpler and easier to use'),
    _formula('jq', '1.8.1', 'Lightweight and flexible command-line JSON '
        'processor', outdated: true),
    _formula('oniguruma', '6.9.10', 'Regular expressions library',
        requested: false),
    _formula('ripgrep', '15.1.0', 'Search tool like grep and The Silver '
        'Searcher'),
  ],
  'casks': [
    {
      'token': 'firefox',
      'tap': 'homebrew/cask',
      'name': ['Mozilla Firefox'],
      'desc': 'Web browser',
      'version': '146.0',
      'installed': '146.0',
    },
  ],
};

final _outdated = {
  'formulae': [
    {
      'name': 'jq',
      'installed_versions': ['1.8.1'],
      'current_version': '1.8.2',
    },
  ],
  'casks': [],
};

final _taps = [
  {
    'name': 'homebrew/core',
    'official': true,
    'installed': true,
    'formula_names': ['git', 'go-task', 'jq', 'oniguruma', 'ripgrep'],
  },
  {
    'name': 'dagger/tap',
    'official': false,
    'installed': true,
    'trusted': false,
    'remote': 'https://github.com/dagger/homebrew-tap',
    'formula_names': ['dagger/tap/dagger'],
  },
];
