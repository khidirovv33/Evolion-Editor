import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  bezierEase,
  evalProp,
  evaluateComposition,
  localMatrix,
  TICKS_PER_SECOND as S,
} from '../reference/evaluate.mjs';

const close = (a, b, eps = 1e-9) => assert.ok(Math.abs(a - b) <= eps, `${a} != ${b}`);

test('bezier ease: linear identity, ease-in slow start, overshoot', () => {
  for (const p of [0, 0.1, 0.5, 0.9, 1]) close(bezierEase([0, 0, 1, 1], p), p, 1e-12);
  assert.ok(bezierEase([0.42, 0, 1, 1], 0.25) < 0.25);
  assert.ok(bezierEase([0.2, 1.6, 0.4, 1], 0.5) > 1);
  close(bezierEase([0.42, 0, 0.58, 1], 0.3) + bezierEase([0.42, 0, 0.58, 1], 0.7), 1, 1e-9);
});

test('evalProp: static, clamping, hold, linear', () => {
  assert.equal(evalProp({ value: 3 }, 10), 3);
  const p = { keys: [{ t: 0, v: 0, interp: 'linear' }, { t: 100, v: 10, interp: 'hold' }, { t: 200, v: 20 }] };
  assert.equal(evalProp(p, -5), 0);
  close(evalProp(p, 50), 5);
  assert.equal(evalProp(p, 150), 10); // hold
  assert.equal(evalProp(p, 999), 20);
});

test('colour interpolates RGB in linear light, alpha linearly', () => {
  const p = { keys: [{ t: 0, v: [0, 0, 0, 0] }, { t: 2, v: [1, 1, 1, 1] }] };
  const mid = evalProp(p, 1, 'color');
  close(mid[3], 0.5);
  // 50% linear light is ~0.735 in sRGB, not 0.5.
  close(mid[0], 0.7353569830524495, 1e-12);
});

test('local matrix: position, rotation clockwise, scale, anchor', () => {
  const m = localMatrix({ anchor: [10, 0], position: [100, 50], scale: [2, 2], rotation: 90, skew: 0, skewAxis: 0 });
  // Anchor point maps to position; +x axis rotates to +y (clockwise on screen).
  close(m[0] * 10 + m[2] * 0 + m[4], 100);
  close(m[1] * 10 + m[3] * 0 + m[5], 50);
  close(m[1], 2);
  close(m[0], 0, 1e-12);
});

const layer = (id, time, extra = {}) => ({
  id,
  kind: 'shape',
  visible: true,
  time,
  transform: {
    anchor: { value: [0, 0] },
    position: { value: [0, 0] },
    scale: { value: [1, 1] },
    rotation: { value: 0 },
    opacity: { value: 1 },
  },
  ...extra,
});

test('hierarchical time: children live in group time; group range clips children', () => {
  const child = layer('c', { offset: S, in: 0, out: 10 * S });
  const group = { ...layer('g', { offset: 2 * S, in: 0, out: 4 * S }), kind: 'group', layers: [child] };
  const at = (T) => evaluateComposition({ layers: [group] }, T);
  assert.equal(at(3 * S).get('c').local, 0); // 3 − 2 − 1
  assert.equal(at(3 * S).get('c').active, true);
  assert.equal(at(7 * S).get('c').active, false); // group ended at 6 s
});

test('parenting inherits transform only, also through a later sibling', () => {
  const child = layer('c', { offset: 0, in: 0, out: S }, { parentId: 'p' });
  child.transform.position = { value: [10, 0] };
  child.transform.opacity = { value: 0.5 };
  const parent = layer('p', { offset: 0, in: 0, out: S });
  parent.transform.position = { value: [100, 0] };
  parent.transform.opacity = { value: 0.2 };
  const r = evaluateComposition({ layers: [child, parent] }, 0);
  close(r.get('c').world[4], 110);
  close(r.get('c').opacity, 0.5);
});
