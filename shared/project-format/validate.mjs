#!/usr/bin/env node
// Reference validator for Evolion project files (schema v1).
// 1) structural check against schema/project.schema.json (JSON Schema 2020-12);
// 2) semantic integrity rules from docs/architecture/PROJECT_MODEL.md §7.
// The production validator lives in the C++ core; this one is the executable
// specification and is used in CI and for AI-generated projects.

import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import Ajv2020 from 'ajv/dist/2020.js';
import addFormats from 'ajv-formats';

const here = dirname(fileURLToPath(import.meta.url));
const schema = JSON.parse(readFileSync(join(here, 'schema/project.schema.json'), 'utf8'));

const ajv = new Ajv2020({ allErrors: true, strict: false });
addFormats(ajv);
const validateSchema = ajv.compile(schema);

export const TICKS_PER_SECOND = 705_600_000;

const ASSET_FOR_KIND = { video: 'video', image: 'image', audio: 'audio' };

/** Returns { errors: string[], warnings: string[] }. */
export function validateProject(project) {
  const errors = [];
  const warnings = [];

  if (!validateSchema(project)) {
    for (const e of validateSchema.errors) {
      errors.push(`schema ${e.instancePath || '/'} ${e.message}`);
    }
    return { errors, warnings };
  }

  // --- unique ids -----------------------------------------------------------
  const ids = new Map();
  const seen = (id, where) => {
    if (ids.has(id)) errors.push(`duplicate id ${id} at ${where} (first at ${ids.get(id)})`);
    else ids.set(id, where);
  };
  seen(project.id, '/');
  const assets = new Map();
  project.assets.forEach((a, i) => {
    seen(a.id, `/assets/${i}`);
    assets.set(a.id, a);
  });

  const visitAnim = (prop, where) => {
    if (!prop || !prop.keys) return;
    let prev = -Infinity;
    prop.keys.forEach((k, i) => {
      seen(k.id, `${where}/keys/${i}`);
      if (k.t <= prev) errors.push(`${where}: keyframe times must be strictly increasing (key ${i})`);
      prev = k.t;
    });
  };
  const visitAnimTree = (obj, where) => {
    if (obj === null || typeof obj !== 'object') return;
    if (Array.isArray(obj.keys) || 'value' in obj) visitAnim(obj, where);
    for (const [k, v] of Object.entries(obj)) {
      if (k === 'keys' || k === 'layers') continue;
      if (v && typeof v === 'object') visitAnimTree(v, `${where}/${k}`);
    }
  };

  const visitLayers = (layers, where, compDuration) => {
    const siblings = new Map(layers.map((l) => [l.id, l]));
    layers.forEach((l, i) => {
      const at = `${where}/layers/${i}`;
      seen(l.id, at);
      const { offset, in: tin, out } = l.time;
      if (!(tin < out)) errors.push(`${at}: time.in must be < time.out`);
      if (compDuration !== undefined && offset + out <= 0) {
        warnings.push(`${at}: layer ends before time 0`);
      }

      if (l.source) {
        const a = assets.get(l.source.assetId);
        if (!a) errors.push(`${at}: source.assetId ${l.source.assetId} not found`);
        else if (ASSET_FOR_KIND[l.kind] !== a.kind) {
          errors.push(`${at}: ${l.kind} layer cannot use ${a.kind} asset`);
        }
      }
      if (l.text?.font?.assetId) {
        const a = assets.get(l.text.font.assetId);
        if (!a || a.kind !== 'font') errors.push(`${at}: font asset ${l.text.font.assetId} not found`);
      }
      if (l.parentId !== undefined) {
        if (l.parentId === l.id) errors.push(`${at}: layer cannot be its own parent`);
        else if (!siblings.has(l.parentId)) {
          errors.push(`${at}: parentId ${l.parentId} must reference a layer in the same composition or group`);
        }
      }

      (l.effects ?? []).forEach((e, j) => seen(e.id, `${at}/effects/${j}`));
      (l.masks ?? []).forEach((m, j) => seen(m.id, `${at}/masks/${j}`));
      visitAnimTree(l, at);

      if (l.kind === 'group') visitLayers(l.layers, at);
    });

    // parenting cycles
    for (const l of layers) {
      const chain = new Set([l.id]);
      let p = l.parentId;
      while (p !== undefined && siblings.has(p)) {
        if (chain.has(p)) {
          errors.push(`${where}: parenting cycle through ${[...chain].join(' -> ')} -> ${p}`);
          break;
        }
        chain.add(p);
        p = siblings.get(p).parentId;
      }
    }
  };

  const comps = new Set();
  project.compositions.forEach((c, i) => {
    const at = `/compositions/${i}`;
    seen(c.id, at);
    comps.add(c.id);
    c.markers.forEach((m, j) => seen(m.id, `${at}/markers/${j}`));
    visitLayers(c.layers, at, c.duration);
  });
  if (!comps.has(project.mainCompositionId)) {
    errors.push(`mainCompositionId ${project.mainCompositionId} not found`);
  }

  return { errors, warnings };
}

// CLI
if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  const files = process.argv.slice(2);
  if (files.length === 0) {
    console.error('usage: validate.mjs <project.json>...');
    process.exit(2);
  }
  let failed = false;
  for (const f of files) {
    const { errors, warnings } = validateProject(JSON.parse(readFileSync(f, 'utf8')));
    for (const w of warnings) console.log(`warn  ${f}: ${w}`);
    for (const e of errors) console.log(`error ${f}: ${e}`);
    if (errors.length) failed = true;
    else console.log(`ok    ${f}`);
  }
  process.exit(failed ? 1 : 0);
}
