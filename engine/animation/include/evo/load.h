#pragma once

#include <string>
#include <vector>

#include "evo/scene.h"
#include "nlohmann/json.hpp"

namespace evo {

/// Layers of the project's main composition (schema v1, PROJECT_MODEL.md).
std::vector<Layer> loadMainComposition(const nlohmann::json& project);

nlohmann::json readJsonFile(const std::string& path);

}  // namespace evo
