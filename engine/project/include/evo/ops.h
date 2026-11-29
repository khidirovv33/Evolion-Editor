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
/// `prop` is a dotted path inside the layer: "transform.position", "text.color", "color".
json applyOp(json& project, const json& op);

/// Applies a transaction { label, ops:[...] } atomically and returns the
/// inverse transaction. On failure every applied op is rolled back and the
/// error is rethrown.
json applyTx(json& project, const json& tx);

}  // namespace evo
