// Project Operations API (PROJECT_MODEL.md §9). Origin: spike SP-7.
//
// The project is kept as a JSON document so unknown fields survive a
// load/save round trip (forward compatibility, §8.4). The product engine will
// use a typed model; this spike validates the operation semantics, inverses,
// transactions and persistence.
#pragma once

#include <stdexcept>
#include <string>
#include <vector>

#include "nlohmann/json.hpp"

namespace evo {

using json = nlohmann::json;

/// Thrown when an operation is invalid; the project is left unchanged.
struct OpError : std::runtime_error {
  using std::runtime_error::runtime_error;
};

/// The operation is valid but conflicts with current state (EVO_ERR_BUSY),
/// e.g. a gesture is already open.
struct BusyError : OpError {
  using OpError::OpError;
};

/// Applies one operation and returns its inverse.
///
/// Supported operations:
///   layer.add     { compositionId, groupId?, index, layer }
///   layer.remove  { layerId }
///   layer.move    { layerId, offset }
///   layer.trim    { layerId, in?, out? }
///   prop.set      { layerId, prop, value }          replaces the property with a static value
///   prop.replace  { layerId, prop, json }           restores a property verbatim (used by inverses)
///   key.set       { layerId, prop, keyId, t, v, interp?, ease? }  creates or updates the key at t
///   key.remove    { layerId, prop, t }
///   layer.split   { layerId, at, newIds }   in < at < out; the original gets out = at, a copy with
///                 in = at is inserted directly above it. Inverse:
///                 ops.batch [layer.remove copy, layer.trim original]
///   layer.duplicate { layerId, newIds, index? }  copy in the same container, by default directly
///                 above the original (index in [0, size]); it keeps the original's parentId.
///                 Inverse: layer.remove copy
///   layer.reorder { layerId, index }        index in [0, size - 1] of the same container (no clamping)
///   layer.update  { layerId, set: { name?, visible?, locked?, label?, blendMode?, parentId? } }
///                 null clears label / blendMode / parentId; parentId must name a sibling without
///                 creating a cycle; unknown fields are rejected. Inverse: layer.update with the old
///                 values, null for fields that were absent
///   ops.batch     { ops: [...] }            applied in order, atomically (may nest). Inverse:
///                 ops.batch of the inverses in reverse order
/// `prop` is a dotted path inside the layer: "transform.position", "text.color", "color".
/// `newIds` maps every id inside the copied layer (the layer, nested group layers, keyframes,
/// effects, masks) to a new ULID; unmapped or extra ids, invalid, repeated or already used new
/// ids are rejected. Nested parentIds are remapped with the ids.
/// Locked layers reject layer.move, layer.trim and layer.split; layer.update (incl. unlocking),
/// layer.duplicate and layer.reorder are allowed.
json applyOp(json& project, const json& op);

/// Applies a transaction { label, ops:[...] } atomically and returns the
/// inverse transaction. On failure every applied op is rolled back and the
/// error is rethrown.
json applyTx(json& project, const json& tx);

}  // namespace evo
