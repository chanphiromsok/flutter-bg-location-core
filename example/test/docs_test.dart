import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the complete app in the docs is the one that compiles', () {
    final code = File('lib/minimal.dart').readAsStringSync();
    final docs = File('../doc/usage.md').readAsStringSync();
    expect(docs, contains(code.substring(code.indexOf("import 'dart:async'"))));
  });
}
