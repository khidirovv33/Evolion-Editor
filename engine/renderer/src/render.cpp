// Software renderer (ADR-0008): document + time → draw list (contours and
// paint per layer) → coverage rasterizer → RGBA8 premultiplied sRGB.
//
// Conventions:
//  * z-order: composition/group `layers[0]` is the TOP layer (PROJECT_MODEL
//    §4.1), so lists are drawn from the end of the array to the start and
//    hit-tested from the start.
//  * Layer space: the origin is the centre of the content (transform anchor is
//    "relative to the content centre"): solids, shapes and the text block are
//    centred on (0, 0).
//  * Groups are isolated: children are composited into a group buffer, which
//    is then composited with the group's opacity and blend mode.
//  * Letterbox: pixels outside the composition are transparent (0,0,0,0).
#include "evo/render.h"

#include <algorithm>
#include <cmath>
#include <stdexcept>
#include <unordered_map>

#include "evo/load.h"
#include "internal.h"

namespace evo::render {

using namespace detail;

namespace {

// ------------------------------------------------- animated property reading

template <int N>
std::array<double, N> readValue(const json& j) {
  std::array<double, N> out{};
  if constexpr (N == 1) {
    out[0] = j.get<double>();
  } else {
    for (int i = 0; i < N; ++i) out[size_t(i)] = j.at(size_t(i)).get<double>();
  }
  return out;
}

/// Same rules as the transform tracks (evo/load.cpp): value or keys, hold /
/// linear / bezier, colours interpolated in linear light.
template <int N>
std::array<double, N> prop(const json& owner, const char* name, const std::array<double, N>& def, Ticks t,
                           bool color = false) {
  if (!owner.is_object()) return def;
  const auto it = owner.find(name);
  if (it == owner.end() || !it->is_object()) return def;
  const json& p = *it;
  Track<N> track;
  track.isColor = color;
  track.value = def;
  if (p.contains("value")) {
    track.value = readValue<N>(p.at("value"));
  } else if (p.contains("keys") && p.at("keys").is_array() && !p.at("keys").empty()) {
    for (const json& k : p.at("keys")) {
      const std::string interp = k.value("interp", "linear");
      Ease e;
      if (k.contains("ease")) {
        const json& ez = k.at("ease");
        e = {ez.at(0).get<double>(), ez.at(1).get<double>(), ez.at(2).get<double>(), ez.at(3).get<double>()};
      }
      track.addKey(k.at("t").get<Ticks>(), readValue<N>(k.at("v")),
                   interp == "hold" ? Interp::Hold : interp == "bezier" ? Interp::Bezier : Interp::Linear, e);
    }
  }
  track.finalize();
  return track.eval(t);
}

double scalar(const json& owner, const char* name, double def, Ticks t) {
  return prop<1>(owner, name, {def}, t)[0];
}

std::string stringProp(const json& p, Ticks t) {
  if (!p.is_object()) return {};
  if (p.contains("value")) return p.at("value").get<std::string>();
  const json& keys = p.at("keys");
  std::string out;
  for (const json& k : keys) {
    if (out.empty() || k.at("t").get<Ticks>() <= t) out = k.at("v").get<std::string>();
    if (k.at("t").get<Ticks>() > t) break;
  }
  return out;
}

struct PathValue {
  bool closed = false;
  std::vector<Vertex> v;  // tangents relative to the point
};

PathValue readPathValue(const json& j) {
  PathValue out;
  out.closed = j.value("closed", false);
  for (const json& v : j.at("vertices")) {
    const auto p = readValue<2>(v.at("p"));
    const auto in = v.contains("in") ? readValue<2>(v.at("in")) : std::array<double, 2>{0, 0};
    const auto o = v.contains("out") ? readValue<2>(v.at("out")) : std::array<double, 2>{0, 0};
    out.v.push_back({{p[0], p[1]}, {in[0], in[1]}, {o[0], o[1]}});
  }
  return out;
}

/// Path value at `t`: vertices interpolated when the vertex counts match,
/// otherwise held (PROJECT_MODEL §5). Returns absolute tangent handles.
PathValue pathProp(const json& p, Ticks t) {
  PathValue out;
  if (!p.is_object()) return out;
  if (p.contains("value")) {
    out = readPathValue(p.at("value"));
  } else {
    const json& keys = p.at("keys");
    const size_t n = keys.size();
    if (n == 0) return out;
    if (t <= keys[0].at("t").get<Ticks>()) {
      out = readPathValue(keys[0].at("v"));
    } else if (t >= keys[n - 1].at("t").get<Ticks>()) {
      out = readPathValue(keys[n - 1].at("v"));
    } else {
      size_t i = 0;
      while (i + 2 < n && keys[i + 1].at("t").get<Ticks>() <= t) ++i;
      const json& k0 = keys[i];
      const json& k1 = keys[i + 1];
      out = readPathValue(k0.at("v"));
      const std::string interp = k0.value("interp", "linear");
      const Ticks t0 = k0.at("t").get<Ticks>(), t1 = k1.at("t").get<Ticks>();
      if (interp != "hold" && t1 > t0) {
        double e = double(t - t0) / double(t1 - t0);
        if (interp == "bezier" && k0.contains("ease")) {
          const json& ez = k0.at("ease");
          e = Ease(ez.at(0).get<double>(), ez.at(1).get<double>(), ez.at(2).get<double>(), ez.at(3).get<double>())(e);
        }
        const PathValue b = readPathValue(k1.at("v"));
        if (b.v.size() == out.v.size()) {
          for (size_t j = 0; j < out.v.size(); ++j) {
            Vertex& a = out.v[j];
            const Vertex& c = b.v[j];
            a.p = a.p + (c.p - a.p) * e;
            a.in = a.in + (c.in - a.in) * e;
            a.out = a.out + (c.out - a.out) * e;
          }
        }
      }
    }
  }
  for (Vertex& v : out.v) {
    v.in = v.p + v.in;
    v.out = v.p + v.out;
  }
  return out;
}

// ------------------------------------------------------------------ paints

Px toBlendSpace(const Rgba& c, bool linear) {
  const double a = std::clamp(c[3], 0.0, 1.0);
  Px out;
  for (int i = 0; i < 3; ++i) {
    double v = std::clamp(c[size_t(i)], 0.0, 1.0);
    if (linear) v = srgbToLinear(v);
    out[size_t(i)] = float(v * a);
  }
  out[3] = float(a);
  return out;
}

Paint solidPaint(const Rgba& c, bool linear) {
  Paint p;
  p.color = toBlendSpace(c, linear);
  return p;
}

Paint fillPaint(const json& fill, Ticks t, const Affine& dev, bool linear) {
  const std::string type = fill.value("type", "solid");
  if (type != "linear" && type != "radial") {
    return solidPaint(prop<4>(fill, "color", {1, 1, 1, 1}, t, true), linear);
  }
  struct Stop {
    double at;
    Px c;
  };
  std::vector<Stop> stops;
  if (fill.contains("stops")) {
    for (const json& s : fill.at("stops")) {
      stops.push_back({std::clamp(s.value("at", 0.0), 0.0, 1.0),
                       toBlendSpace(prop<4>(s, "color", {1, 1, 1, 1}, t, true), linear)});
    }
  }
  if (stops.empty()) return solidPaint({0, 0, 0, 0}, linear);
  std::stable_sort(stops.begin(), stops.end(), [](const Stop& a, const Stop& b) { return a.at < b.at; });
  Paint p;
  if (!invert(dev, p.inv)) return solidPaint({0, 0, 0, 0}, linear);
  p.kind = type == "linear" ? Paint::Linear : Paint::Radial;
  const auto s = prop<2>(fill, "start", {0, 0}, t);
  const auto e = prop<2>(fill, "end", {100, 0}, t);
  p.start = {s[0], s[1]};
  p.end = {e[0], e[1]};
  p.color = stops[0].c;
  p.lut.resize(256);
  for (size_t i = 0; i < 256; ++i) {
    const double x = double(i) / 255;
    if (x <= stops.front().at) {
      p.lut[i] = stops.front().c;
      continue;
    }
    if (x >= stops.back().at) {
      p.lut[i] = stops.back().c;
      continue;
    }
    size_t j = 0;
    while (j + 2 < stops.size() && stops[j + 1].at <= x) ++j;
    const Stop& a = stops[j];
    const Stop& b = stops[j + 1];
    const double span = b.at - a.at;
    const float f = span > 1e-12 ? float((x - a.at) / span) : 1.f;
    for (size_t c = 0; c < 4; ++c) p.lut[i][c] = a.c[c] + (b.c[c] - a.c[c]) * f;
  }
  return p;
}

StrokeStyle strokeStyle(const json& st, Ticks t) {
  StrokeStyle s;
  s.width = scalar(st, "width", 0, t);
  const std::string join = st.value("join", "miter");
  s.join = join == "round" ? Join::Round : join == "bevel" ? Join::Bevel : Join::Miter;
  const std::string cap = st.value("cap", "butt");
  s.cap = cap == "round" ? Cap::Round : cap == "square" ? Cap::Square : Cap::Butt;
  if (st.contains("dash") && st.at("dash").is_array()) {
    for (const json& d : st.at("dash")) s.dash.push_back(d.get<double>());
  }
  return s;
}

Path geometryPath(const json& g, Ticks t, double tol) {
  PathBuilder b(tol);
  const std::string type = g.value("type", "");
  if (type == "rect") {
    const auto sz = prop<2>(g, "size", {0, 0}, t);
    const double w = std::abs(sz[0]) / 2, h = std::abs(sz[1]) / 2;
    if (w > 0 && h > 0) addRect(b, -w, -h, w, h, scalar(g, "radius", 0, t));
  } else if (type == "ellipse") {
    const auto sz = prop<2>(g, "size", {0, 0}, t);
    const double w = std::abs(sz[0]) / 2, h = std::abs(sz[1]) / 2;
    if (w > 0 && h > 0) addEllipse(b, 0, 0, w, h);
  } else if (type == "polygon") {
    const int n = std::clamp(g.value("points", 5), 3, 100);
    addPolygon(b, n, scalar(g, "radius", 0, t), scalar(g, "roundness", 0, t));
  } else if (type == "star") {
    const int n = std::clamp(g.value("points", 5), 3, 100);
    addStar(b, n, scalar(g, "outerRadius", 0, t), scalar(g, "innerRadius", 0, t), scalar(g, "roundness", 0, t));
  } else if (type == "path" && g.contains("path")) {
    const PathValue pv = pathProp(g.at("path"), t);
    addVertices(b, pv.v, pv.closed);
  }
  return b.take();
}

Blend blendOf(const json& l) {
  const auto it = l.find("blendMode");
  return it != l.end() && it->is_string() ? parseBlend(it->get<std::string>()) : Blend::Normal;
}

bool soloOf(const json& l) {
  const auto it = l.find("solo");
  return it != l.end() && it->is_boolean() && it->get<bool>();
}

/// Groups nested deeper than this are not drawn or hit-tested: untrusted
/// documents must not exhaust the stack or the scratch canvases (16 B/px each).
constexpr int kMaxGroupNesting = 32;

bool anySolo(const json& layers, int level = 0) {
  if (!layers.is_array() || level > kMaxGroupNesting) return false;
  for (const json& l : layers) {
    if (soloOf(l)) return true;
    if (l.contains("layers") && anySolo(l.at("layers"), level + 1)) return true;
  }
  return false;
}

const json* mainComposition(const json& doc) {
  const auto comps = doc.find("compositions");
  if (comps == doc.end() || !comps->is_array() || comps->empty()) return nullptr;
  const auto mainId = doc.find("mainCompositionId");
  if (mainId != doc.end() && mainId->is_string()) {
    for (const json& c : *comps) {
      const auto id = c.find("id");
      if (id != c.end() && *id == *mainId) return &c;
    }
  }
  return &(*comps)[0];
}

// ------------------------------------------------------------------- frame

struct Op {
  Shape shape;
  Paint paint;
};

class Frame {
 public:
  Frame(const json& doc, Ticks t, int width, int height, const FontRegistry::Impl& fonts, bool linear)
      : fonts_(fonts), linear_(linear), width_(width), height_(height) {
    comp_ = mainComposition(doc);
    if (!comp_) return;
    const auto num = [&](const char* key, double def) {
      const auto it = comp_->find(key);
      return it != comp_->end() && it->is_number() ? it->get<double>() : def;
    };
    cw_ = num("width", 1080);
    ch_ = num("height", 1920);
    if (!(cw_ > 0 && ch_ > 0 && cw_ < 1e6 && ch_ < 1e6)) {
      comp_ = nullptr;
      return;
    }
    k_ = std::min(double(width) / cw_, double(height) / ch_);
    ox_ = (width - cw_ * k_) / 2;
    oy_ = (height - ch_ * k_) / 2;
    dev_ = {k_, 0, 0, k_, ox_, oy_};
    clip_ = intersect({int(std::floor(ox_)), int(std::floor(oy_)), int(std::ceil(ox_ + cw_ * k_)),
                       int(std::ceil(oy_ + ch_ * k_))},
                      {0, 0, width, height});
    try {
      if (doc.contains("mainCompositionId")) {
        layers_ = loadMainComposition(doc);
      } else {
        layers_ = loadMainComposition(json{{"mainCompositionId", comp_->value("id", "")},
                                           {"compositions", json::array({*comp_})}});
      }
      ev_ = std::make_unique<Evaluator>(layers_);
      ev_->evaluate(t);
      for (int i = 0; i < int(ev_->layers().size()); ++i) index_[ev_->layers()[size_t(i)]->id] = i;
      solo_ = anySolo(comp_->value("layers", json::array()));
    } catch (...) {
      ev_.reset();  // malformed layers: background only
    }
  }

  bool valid() const { return comp_ != nullptr; }
  bool hasLayers() const { return ev_ != nullptr && comp_->contains("layers"); }
  const json& comp() const { return *comp_; }
  const IRect& clip() const { return clip_; }

  /// Coverage of the composition rectangle in output column x / row y.
  float coverageX(int x) const {
    return float(std::clamp(std::min(x + 1.0, ox_ + cw_ * k_) - std::max(double(x), ox_), 0.0, 1.0));
  }
  float coverageY(int y) const {
    return float(std::clamp(std::min(y + 1.0, oy_ + ch_ * k_) - std::max(double(y), oy_), 0.0, 1.0));
  }
  bool insideComp(double x, double y) const {
    return x >= ox_ && y >= oy_ && x < ox_ + cw_ * k_ && y < oy_ + ch_ * k_;
  }

  // ---- rendering

  void draw(Canvas& target) { drawList(comp_->at("layers"), target, 0, false); }

  // ---- hit testing

  std::string hit(Pt p) { return hitList(comp_->at("layers"), p, false); }

 private:
  const LayerResult* result(const json& l) const {
    const auto id = l.find("id");
    if (id == l.end() || !id->is_string()) return nullptr;
    const auto it = index_.find(id->get<std::string>());
    return it == index_.end() ? nullptr : &ev_->results()[size_t(it->second)];
  }

  /// Visible at `t` and allowed by solo; `opacity` receives the clamped opacity.
  bool visible(const json& l, bool inSolo, const LayerResult*& r) const {
    r = result(l);
    if (!r || !r->active) return false;
    if (solo_ && !inSolo && !soloOf(l)) {
      if (!(l.value("kind", "") == "group" && anySolo(l.value("layers", json::array())))) return false;
    }
    return true;
  }

  int level_ = 0;  // current group nesting (kMaxGroupNesting)

  Canvas& scratch(size_t depth) {
    while (pool_.size() <= depth) pool_.push_back(std::make_unique<Canvas>());
    Canvas& c = *pool_[depth];
    if (c.w != width_ || c.h != height_) c.init(width_, height_);
    return c;
  }

  void drawList(const json& layers, Canvas& target, size_t depth, bool inSolo) {
    if (!layers.is_array()) return;
    for (size_t i = layers.size(); i-- > 0;) drawLayer(layers[i], target, depth, inSolo);
  }

  void drawLayer(const json& l, Canvas& target, size_t depth, bool inSolo) {
    const LayerResult* r = nullptr;
    if (!visible(l, inSolo, r)) return;
    const float opacity = float(std::clamp(r->opacity, 0.0, 1.0));
    if (opacity <= 0) return;
    const Blend blend = blendOf(l);
    const bool solo = inSolo || soloOf(l);
    if (l.value("kind", "") == "group") {
      if (level_ >= kMaxGroupNesting) return;
      struct Nest {
        int& n;
        explicit Nest(int& v) : n(++v) {}
        ~Nest() { --n; }
      } nest(level_);
      static const json kNone = json::array();
      const auto it = l.find("layers");
      const json& children = it != l.end() ? *it : kNone;
      bool direct = opacity >= 1 && blend == Blend::Normal;
      if (direct && children.is_array()) {
        for (const json& c : children) direct = direct && blendOf(c) == Blend::Normal;
      }
      if (direct) {
        drawList(children, target, depth, solo);
      } else {
        Canvas& g = scratch(depth + 1);
        drawList(children, g, depth + 1, solo);
        composite(target, g, g.dirty, opacity, blend);
        g.clearDirty();
      }
      return;
    }
    ops_.clear();
    try {
      buildOps(l, *r, ops_);
    } catch (...) {
      ops_.clear();  // bad content: skip the layer
    }
    if (ops_.empty()) return;
    if (ops_.size() == 1 && blend == Blend::Normal) {
      rasterize(ops_[0].shape, clip_, mask_, acc_);
      fillMask(target, mask_, ops_[0].paint, opacity);
      return;
    }
    Canvas& lb = scratch(depth + 1);
    for (const Op& op : ops_) {
      rasterize(op.shape, clip_, mask_, acc_);
      fillMask(lb, mask_, op.paint, 1);
    }
    composite(target, lb, lb.dirty, opacity, blend);
    lb.clearDirty();
  }

  std::string hitList(const json& layers, Pt p, bool inSolo) {
    if (!layers.is_array()) return {};
    for (const json& l : layers) {
      std::string id = hitLayer(l, p, inSolo);
      if (!id.empty()) return id;
    }
    return {};
  }

  std::string hitLayer(const json& l, Pt p, bool inSolo) {
    const LayerResult* r = nullptr;
    if (!visible(l, inSolo, r) || r->opacity <= 0) return {};
    const bool solo = inSolo || soloOf(l);
    if (l.value("kind", "") == "group") {
      if (level_ >= kMaxGroupNesting || !l.contains("layers")) return {};
      ++level_;
      std::string id = hitList(l.at("layers"), p, solo);
      --level_;
      return id;
    }
    std::vector<Op> ops;
    try {
      buildOps(l, *r, ops);
    } catch (...) {
      return {};
    }
    for (const Op& op : ops) {
      if (containsPoint(op.shape, p)) return l.at("id").get<std::string>();
    }
    return {};
  }

  /// Content of one leaf layer as contours + paint, in device pixels.
  void buildOps(const json& l, const LayerResult& r, std::vector<Op>& ops) const {
    const Affine m = mul(dev_, r.world);
    const double sc = maxScale(m);
    if (!(sc > 1e-9) || !std::isfinite(sc)) return;
    const double tol = 0.2 / sc;
    const Ticks t = r.local;
    const std::string kind = l.value("kind", "");
    auto add = [&](const Path& path, Paint paint) {
      Shape s = toDevice(path, m);
      if (!s.empty()) ops.push_back({std::move(s), std::move(paint)});
    };
    if (kind == "solid") {
      const double w = std::abs(double(l.value("width", cw_))) / 2;
      const double h = std::abs(double(l.value("height", ch_))) / 2;
      PathBuilder b(tol);
      addRect(b, -w, -h, w, h, 0);
      add(b.take(), solidPaint(r.color, linear_));
    } else if (kind == "shape" && l.contains("shape")) {
      const json& sh = l.at("shape");
      if (!sh.contains("geometry")) return;
      const Path path = geometryPath(sh.at("geometry"), t, tol);
      if (path.empty()) return;
      if (sh.contains("fill") && sh.at("fill").is_object()) add(path, fillPaint(sh.at("fill"), t, m, linear_));
      if (sh.contains("stroke") && sh.at("stroke").is_object()) {
        const json& st = sh.at("stroke");
        add(strokePath(path, strokeStyle(st, t), tol),
            solidPaint(prop<4>(st, "color", {1, 1, 1, 1}, t, true), linear_));
      }
    } else if (kind == "text" && l.contains("text")) {
      const json& tx = l.at("text");
      TextStyle s;
      if (tx.contains("content")) s.content = stringProp(tx.at("content"), t);
      const json font = tx.value("font", json::object());
      s.family = font.value("family", "");
      s.weight = font.value("weight", 400);
      s.italic = font.value("italic", false);
      s.size = scalar(tx, "size", 48, t);
      s.tracking = scalar(tx, "tracking", 0, t);
      s.leading = scalar(tx, "leading", 0, t);
      const std::string align = tx.value("align", "center");
      s.align = align == "left" ? 0 : align == "right" ? 2 : 1;
      TextLayout lay;
      if (!layoutText(fonts_, s, tol, lay)) return;
      if (tx.contains("background") && tx.at("background").is_object()) {
        const json& bg = tx.at("background");
        const double pad = std::max(0.0, scalar(bg, "padding", 0, t));
        const double w = lay.width / 2 + pad, h = lay.height / 2 + pad;
        PathBuilder b(tol);
        addRect(b, -w, -h, w, h, scalar(bg, "radius", 0, t));
        add(b.take(), solidPaint(prop<4>(bg, "color", {0, 0, 0, 1}, t, true), linear_));
      }
      if (tx.contains("stroke") && tx.at("stroke").is_object()) {
        const json& st = tx.at("stroke");
        add(strokePath(lay.glyphs, strokeStyle(st, t), tol),
            solidPaint(prop<4>(st, "color", {0, 0, 0, 1}, t, true), linear_));
      }
      add(lay.glyphs, solidPaint(r.color, linear_));
    }
  }

  const FontRegistry::Impl& fonts_;
  bool linear_;
  int width_, height_;
  const json* comp_ = nullptr;
  double cw_ = 0, ch_ = 0, k_ = 1, ox_ = 0, oy_ = 0;
  Affine dev_ = kIdentity;
  IRect clip_;
  std::vector<Layer> layers_;
  std::unique_ptr<Evaluator> ev_;
  std::unordered_map<std::string, int> index_;
  bool solo_ = false;
  std::vector<std::unique_ptr<Canvas>> pool_;
  std::vector<Op> ops_;
  Mask mask_;
  std::vector<float> acc_;
};

/// linear → sRGB encode table (4096 steps, interpolated).
const std::vector<float>& encodeTable() {
  static const std::vector<float> table = [] {
    std::vector<float> t(4097);
    for (size_t i = 0; i < t.size(); ++i) t[i] = float(linearToSrgb(double(i) / 4096));
    return t;
  }();
  return table;
}

inline float encodeLinear(const std::vector<float>& table, float v) {
  const float f = std::clamp(v, 0.f, 1.f) * 4096;
  const int i = std::min(int(f), 4095);
  return table[size_t(i)] + (table[size_t(i) + 1] - table[size_t(i)]) * (f - float(i));
}

inline uint8_t to8(float v) { return uint8_t(int(std::clamp(v, 0.f, 1.f) * 255.f + 0.5f)); }

void checkSize(int width, int height) {
  if (width <= 0 || height <= 0 || width > 16384 || height > 16384) {
    throw std::invalid_argument("bad frame size");
  }
}

}  // namespace

void renderFrame(const json& doc, Ticks t, int width, int height, uint8_t* out, size_t stride,
                 const FontRegistry& fonts, const Settings& settings) {
  checkSize(width, height);
  if (out == nullptr || stride < size_t(width) * 4) throw std::invalid_argument("bad frame buffer");

  Canvas canvas;
  canvas.init(width, height);
  Frame frame(doc, t, width, height, fonts.impl(), settings.linear);
  if (frame.valid()) {
    const IRect clip = frame.clip();
    if (settings.background) {
      Rgba bg{0, 0, 0, 1};
      try {
        const json& b = frame.comp().at("background");
        bg = {b.at(0).get<double>(), b.at(1).get<double>(), b.at(2).get<double>(), b.at(3).get<double>()};
      } catch (...) {
      }
      const Px c = toBlendSpace(bg, settings.linear);
      for (int y = clip.y0; y < clip.y1; ++y) {
        std::fill(canvas.px.begin() + (size_t(y) * size_t(width) + size_t(clip.x0)),
                  canvas.px.begin() + (size_t(y) * size_t(width) + size_t(clip.x1)), c);
      }
    }
    if (frame.hasLayers()) frame.draw(canvas);
  }

  const auto& table = encodeTable();
  // Composition coverage is separable: column × row (edges of the letterbox).
  std::vector<float> colCov(size_t(width), 0.f), rowCov(size_t(height), 0.f);
  if (frame.valid()) {
    for (int x = 0; x < width; ++x) colCov[size_t(x)] = frame.coverageX(x);
    for (int y = 0; y < height; ++y) rowCov[size_t(y)] = frame.coverageY(y);
  }
  for (int y = 0; y < height; ++y) {
    uint8_t* row = out + size_t(y) * stride;
    const Px* src = canvas.px.data() + size_t(y) * size_t(width);
    const float rc = rowCov[size_t(y)];
    if (rc <= 0) {
      std::fill(row, row + size_t(width) * 4, uint8_t(0));
      continue;
    }
    for (int x = 0; x < width; ++x) {
      uint8_t* o = row + size_t(x) * 4;
      const float cov = std::min(1.f, rc * colCov[size_t(x)]);
      const Px& p = src[x];
      const float a = std::clamp(p[3] * cov, 0.f, 1.f);
      if (a <= 0) {
        o[0] = o[1] = o[2] = o[3] = 0;
        continue;
      }
      const uint8_t a8 = to8(a);
      for (int i = 0; i < 3; ++i) {
        float v = std::clamp(p[size_t(i)] * cov, 0.f, a);
        if (settings.linear) v = encodeLinear(table, v / a) * a;
        o[i] = std::min(to8(v), a8);
      }
      o[3] = a8;
    }
  }
}

std::string hitTest(const json& doc, Ticks t, int width, int height, double x, double y,
                    const FontRegistry& fonts) {
  checkSize(width, height);
  Frame frame(doc, t, width, height, fonts.impl(), false);
  if (!frame.valid() || !frame.hasLayers() || !frame.insideComp(x, y)) return {};
  return frame.hit({x, y});
}

}  // namespace evo::render
