import 'package:evolion_ux_proto/editor_state.dart';
import 'package:evolion_ux_proto/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CubicBezier', () {
    test('linear is identity', () {
      for (final x in [0.0, 0.25, 0.5, 0.9, 1.0]) {
        expect(CubicBezier.linear.transform(x), closeTo(x, 1e-4));
      }
    });

    test('ease-in starts slow, ease-out starts fast', () {
      expect(CubicBezier.easeIn.transform(0.25), lessThan(0.25));
      expect(CubicBezier.easeOut.transform(0.25), greaterThan(0.25));
    });

    test('ease-in-out is symmetric', () {
      final a = CubicBezier.easeInOut.transform(0.3);
      final b = CubicBezier.easeInOut.transform(0.7);
      expect(a + b, closeTo(1, 1e-3));
    });

    test('overshoot curve exceeds 1', () {
      const c = CubicBezier(0.2, 1.6, 0.4, 1);
      expect(c.transform(0.5), greaterThan(1));
    });
  });

  group('AnimProp', () {
    test('static property returns base', () {
      expect(AnimProp(5).valueAt(123), 5);
    });

    test('linear interpolation and clamping outside keys', () {
      final p = AnimProp(0, [Keyframe(0, 0), Keyframe(1000, 100)]);
      expect(p.valueAt(-50), 0);
      expect(p.valueAt(500), closeTo(50, 1e-6));
      expect(p.valueAt(2000), 100);
    });

    test('hold keeps previous value until next key', () {
      final p = AnimProp(0, [
        Keyframe(0, 10, interp: Interp.hold),
        Keyframe(1000, 20),
      ]);
      expect(p.valueAt(999), 10);
      expect(p.valueAt(1000), 20);
    });

    test('setAt writes base when static, keyframe when animated', () {
      final p = AnimProp(1)..setAt(500, 3);
      expect(p.base, 3);
      expect(p.animated, isFalse);

      p.insertKey(Keyframe(0, 3));
      p.setAt(1000, 9);
      expect(p.keys.length, 2);
      expect(p.valueAt(1000), 9);
    });

    test('inserted key inherits the interpolation of the split segment', () {
      final p = AnimProp(0, [
        Keyframe(0, 0, interp: Interp.easeOut),
        Keyframe(1000, 1),
      ]);
      p.insertKey(Keyframe(500, 0.5));
      expect(p.keys[1].interp, Interp.easeOut);
    });

    test('removing the last key makes the property static with its value', () {
      final p = AnimProp(0, [Keyframe(100, 42)]);
      p.removeKeyAt(100);
      expect(p.animated, isFalse);
      expect(p.base, 42);
    });
  });

  group('timecode', () {
    test('formats HH:MM:SS:FF', () {
      expect(timecode(0, 30), '00:00:00:00');
      expect(
        timecode(12 * usPerSecond + 18 * usPerSecond ~/ 30, 30),
        '00:00:12:18',
      );
      expect(timecode(3661 * usPerSecond, 25), '01:01:01:00');
    });
  });

  group('EditorState', () {
    test('split keeps animation anchored in project time', () {
      final st = EditorState(Project(name: 't'));
      st.addShape(ShapeKind.rect);
      final l = st.selected!;
      l.props[Prop.posX]!
        ..insertKey(Keyframe(0, 0))
        ..insertKey(Keyframe(2 * usPerSecond, 200));
      final before = l.valueAt(Prop.posX, (1.5 * usPerSecond).round());

      st.seek(usPerSecond);
      st.splitSelected();
      final right = st.selected!;
      expect(right.start, usPerSecond);
      expect(
        right.valueAt(Prop.posX, (1.5 * usPerSecond).round()),
        closeTo(before, 1e-6),
      );
      expect(st.project.layers.length, 2);
    });

    test('trimming the in-point does not move the animation', () {
      final st = EditorState(Project(name: 't'));
      st.addShape(ShapeKind.rect);
      final l = st.selected!;
      l.props[Prop.opacity]!
        ..insertKey(Keyframe(0, 0))
        ..insertKey(Keyframe(2 * usPerSecond, 1));
      final at = (1.5 * usPerSecond).round();
      final before = l.valueAt(Prop.opacity, at);
      st.trimStartLive(l, usPerSecond);
      expect(l.start, usPerSecond);
      expect(l.valueAt(Prop.opacity, at), closeTo(before, 1e-6));
    });

    test('undo and redo restore project state', () {
      final st = EditorState(Project(name: 't'));
      st.addText();
      expect(st.project.layers.length, 1);
      st.undo();
      expect(st.project.layers, isEmpty);
      st.redo();
      expect(st.project.layers.length, 1);
    });

    test('segmentKey picks first segment before and last segment after', () {
      final st = EditorState(Project(name: 't'));
      st.addShape(ShapeKind.rect);
      final l = st.selected!..start = usPerSecond;
      final k0 = Keyframe(0, 0),
          k1 = Keyframe(500000, 1),
          k2 = Keyframe(900000, 2);
      l.props[Prop.scale] = AnimProp(1, [k0, k1, k2]);
      st.seek(0); // before the layer starts
      expect(st.segmentKey(l, Prop.scale), same(k0));
      st.seek(usPerSecond + 600000);
      expect(st.segmentKey(l, Prop.scale), same(k1));
      st.seek(3 * usPerSecond); // after the last key
      expect(st.segmentKey(l, Prop.scale), same(k1));
    });

    test('toggleKey animates, then removes', () {
      final st = EditorState(Project(name: 't'));
      st.addShape(ShapeKind.star);
      expect(st.keyState(Prop.rotation), KeyState.notAnimated);
      st.toggleKey(Prop.rotation);
      expect(st.keyState(Prop.rotation), KeyState.onKey);
      st.seek(usPerSecond);
      expect(st.keyState(Prop.rotation), KeyState.animated);
      st.seek(0);
      st.toggleKey(Prop.rotation);
      expect(st.keyState(Prop.rotation), KeyState.notAnimated);
    });
  });
}
