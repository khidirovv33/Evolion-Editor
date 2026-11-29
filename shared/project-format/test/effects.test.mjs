// The effect catalog must be well-formed, and every effect used in example
// projects must exist in it with parameters of the right kind.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const catalog = JSON.parse(readFileSync(join(root, '../effects/catalog.json'), 'utf8'));
const byType = new Map(catalog.effects.map((e) => [e.type, e]));

const KINDS = new Set(['scalar', 'int', 'vec2', 'color', 'bool', 'enum']);

test('catalog: unique types, valid params and defaults', () => {
  assert.equal(byType.size, catalog.effects.length, 'duplicate effect type');
  for (const e of catalog.effects) {
    assert.match(e.type, /^evolion\.[a-z]+\.[a-zA-Z]+$/, e.type);
    assert.ok(e.name?.ru && e.name?.en, `${e.type}: name ru/en`);
    const names = new Set();
    for (const p of e.params) {
      const where = `${e.type}.${p.name}`;
      assert.ok(!names.has(p.name), `${where}: duplicate`);
      names.add(p.name);
      assert.ok(KINDS.has(p.kind), `${where}: kind ${p.kind}`);
      assert.ok(p.label?.ru && p.label?.en, `${where}: label ru/en`);
      if (p.kind === 'scalar' || p.kind === 'int') {
        assert.ok(p.min <= p.default && p.default <= p.max, `${where}: default within [min, max]`);
      }
      if (p.kind === 'vec2') assert.equal(p.default.length, 2, where);
      if (p.kind === 'color') {
        assert.equal(p.default.length, 4, where);
        assert.ok(p.default.every((c) => c >= 0 && c <= 1), `${where}: colour in 0..1`);
      }
      if (p.kind === 'enum') assert.ok(p.values.includes(p.default), `${where}: default in values`);
      if (p.kind === 'bool' || p.kind === 'enum') assert.equal(p.animatable, false, `${where}: not animatable`);
    }
  }
});

const valueKind = (v) =>
  typeof v === 'number' ? 'number' : typeof v === 'string' ? 'string' : typeof v === 'boolean' ? 'bool' : Array.isArray(v) ? `array${v.length}` : 'other';

const expected = { scalar: 'number', int: 'number', vec2: 'array2', color: 'array4', bool: 'bool', enum: 'string' };

test('example project uses only catalog effects with matching params', () => {
  const project = JSON.parse(readFileSync(join(root, 'examples/trailer.evproj/project.json'), 'utf8'));
  const effects = [];
  const walk = (layers) => {
    for (const l of layers) {
      effects.push(...(l.effects ?? []));
      if (l.layers) walk(l.layers);
    }
  };
  for (const c of project.compositions) walk(c.layers);
  assert.ok(effects.length > 0);
  for (const fx of effects) {
    const def = byType.get(fx.type);
    assert.ok(def, `unknown effect ${fx.type}`);
    for (const [name, prop] of Object.entries(fx.params)) {
      const p = def.params.find((x) => x.name === name);
      assert.ok(p, `${fx.type}: unknown param ${name}`);
      const sample = 'value' in prop ? prop.value : prop.keys[0].v;
      assert.equal(valueKind(sample), expected[p.kind], `${fx.type}.${name}`);
    }
  }
});
