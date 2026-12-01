// The Dart evaluator behind FakeEngine.evaluate must match the reference
// vectors (shared/project-format/vectors) like the C++ engine does.
import 'dart:convert';
import 'dart:io';

import 'package:engine_bridge/src/fake_evaluator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final dir = Directory('../../../../shared/project-format/vectors');

  test('fake evaluator matches reference vectors within 1e-6', () {
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .toList();
    expect(files.length, greaterThanOrEqualTo(9));
    var checks = 0;
    bool close(num got, num want) =>
        (got - want).abs() <= 1e-6 * (want.abs() > 1 ? want.abs() : 1);
    void list(List<double> got, Object? want, String where) {
      final w = want! as List;
      for (var i = 0; i < w.length; i++) {
        expect(
          close(got[i], w[i] as num),
          isTrue,
          reason: '$where[$i]: ${got[i]} vs ${w[i]}',
        );
      }
    }

    for (final f in files) {
      final doc = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      final project = doc['project'] as Map<String, dynamic>;
      for (final s in (doc['samples'] as List).cast<Map<String, dynamic>>()) {
        final t = (s['t'] as num).toInt();
        final got = evaluateDocument(project, t);
        for (final e in (s['layers'] as Map<String, dynamic>).entries) {
          final where = '${f.uri.pathSegments.last} t=$t ${e.key}';
          final want = e.value as Map<String, dynamic>;
          final r = got[e.key];
          expect(r, isNotNull, reason: where);
          expect(r!.active, want['active'], reason: '$where active');
          expect(r.local, want['local'], reason: '$where local');
          list(r.position, want['position'], '$where position');
          list(r.scale, want['scale'], '$where scale');
          list(r.anchor, want['anchor'], '$where anchor');
          list(r.world, want['world'], '$where world');
          expect(
            close(r.rotation, want['rotation'] as num),
            isTrue,
            reason: '$where rotation',
          );
          expect(
            close(r.opacity, want['opacity'] as num),
            isTrue,
            reason: '$where opacity',
          );
          if (want['color'] != null) {
            list(r.color!, want['color'], '$where color');
          }
          checks++;
        }
      }
    }
    expect(checks, greaterThan(1000));
  });
}
