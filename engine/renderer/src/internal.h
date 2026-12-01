// Internal pieces of the software renderer (ADR-0008): geometry, strokes,
// coverage rasterizer, paints and compositing. Not part of the contract.
#pragma once

#include <array>
#include <cstdint>
#include <memory>
#include <string>
#include <vector>

#include "evo/render.h"
#include "evo/scene.h"

namespace evo::render::detail {

// ---------------------------------------------------------------- geometry

struct Pt {
  double x = 0, y = 0;
};
inline Pt operator+(Pt a, Pt b) { return {a.x + b.x, a.y + b.y}; }
inline Pt operator-(Pt a, Pt b) { return {a.x - b.x, a.y - b.y}; }
inline Pt operator*(Pt a, double k) { return {a.x * k, a.y * k}; }
inline double dot(Pt a, Pt b) { return a.x * b.x + a.y * b.y; }
inline double cross(Pt a, Pt b) { return a.x * b.y - a.y * b.x; }
inline Pt apply(const Affine& m, Pt p) {
  return {m[0] * p.x + m[2] * p.y + m[4], m[1] * p.x + m[3] * p.y + m[5]};
}
bool invert(const Affine& m, Affine& out);
/// Largest stretch factor of the linear part (max singular value).
double maxScale(const Affine& m);

/// Flattened sub-path (polyline) in layer space.
struct Polyline {
  std::vector<Pt> pts;
  bool closed = false;
};
using Path = std::vector<Polyline>;

/// Builds flattened paths from lines and Bezier curves; `tol` is the maximum
/// distance between the curve and its polyline, in path units.
class PathBuilder {
 public:
  explicit PathBuilder(double tol) : tol_(tol > 1e-6 ? tol : 1e-6) {}
  void moveTo(Pt p);
  void lineTo(Pt p);
  void quadTo(Pt c, Pt p);
  void cubicTo(Pt c1, Pt c2, Pt p);
  void close();
  double tol() const { return tol_; }
  Path take();

 private:
  void flush(bool closed);
  double tol_;
  Polyline cur_;
  Path out_;
  Pt last_;
};

/// Bezier vertex: point and absolute tangent handles.
struct Vertex {
  Pt p, in, out;
};
void addVertices(PathBuilder& b, const std::vector<Vertex>& v, bool closed);
void addRect(PathBuilder& b, double x0, double y0, double x1, double y1, double radius);
void addEllipse(PathBuilder& b, double cx, double cy, double rx, double ry);
void addPolygon(PathBuilder& b, int points, double radius, double roundness);
void addStar(PathBuilder& b, int points, double outer, double inner, double roundness);

enum class Join { Miter, Round, Bevel };
enum class Cap { Butt, Round, Square };
struct StrokeStyle {
  double width = 0;
  Join join = Join::Miter;
  Cap cap = Cap::Butt;
  std::vector<double> dash;
  double miterLimit = 4;
};
/// Outline of the stroke as closed polygons, all with the same orientation,
/// so filling them with the non-zero rule paints their union.
Path strokePath(const Path& in, const StrokeStyle& s, double tol);

// -------------------------------------------------------------- raster

struct IRect {
  int x0 = 0, y0 = 0, x1 = 0, y1 = 0;
  bool empty() const { return x0 >= x1 || y0 >= y1; }
  int w() const { return x1 - x0; }
  int h() const { return y1 - y0; }
};
IRect unite(const IRect& a, const IRect& b);
IRect intersect(const IRect& a, const IRect& b);

/// Closed polygons in device pixels.
struct Shape {
  std::vector<std::vector<Pt>> rings;
  double minx = 1e300, miny = 1e300, maxx = -1e300, maxy = -1e300;
  bool empty() const { return rings.empty(); }
};
Shape toDevice(const Path& p, const Affine& m);
/// Non-zero winding test at a device point.
bool containsPoint(const Shape& s, Pt p);

/// Anti-aliased non-zero coverage of a shape, 0..1 per pixel of `r`.
struct Mask {
  IRect r;
  std::vector<float> cov;
};
void rasterize(const Shape& s, const IRect& clip, Mask& m, std::vector<float>& scratch);

// ------------------------------------------------------- paint, compositing

using Px = std::array<float, 4>;  // premultiplied, blend space (sRGB or linear)

struct Paint {
  enum Kind { Solid, Linear, Radial } kind = Solid;
  Px color{};
  Affine inv = kIdentity;  // device → gradient (layer) space
  Pt start, end;
  std::vector<Px> lut;  // 256 entries
  Px at(double x, double y) const;
};

enum class Blend {
  Normal, Multiply, Screen, Overlay, Add, Darken, Lighten, Difference, SoftLight, HardLight,
  ColorDodge, ColorBurn, Hue, Saturation, Color, Luminosity
};
Blend parseBlend(const std::string& s);

struct Canvas {
  int w = 0, h = 0;
  std::vector<Px> px;
  IRect dirty;  // area that may hold non-zero pixels
  void init(int width, int height);
  void clearDirty();
};

/// dst = paint·coverage·opacity over dst (source-over).
void fillMask(Canvas& dst, const Mask& m, const Paint& p, float opacity);
/// dst = blend(src·opacity, dst) over `r`.
void composite(Canvas& dst, const Canvas& src, const IRect& r, float opacity, Blend mode);

// ------------------------------------------------------------------- text

struct TextStyle {
  std::string content, family;
  int weight = 400;
  bool italic = false;
  double size = 48, tracking = 0, leading = 0;
  int align = 1;  // 0 left, 1 center, 2 right
};
struct TextLayout {
  Path glyphs;  // layer space, block centred on the origin
  double width = 0, height = 0;
};
/// Lays out text with the best matching font; false if no font is registered.
bool layoutText(const FontRegistry::Impl& fonts, const TextStyle& s, double tol, TextLayout& out);

}  // namespace evo::render::detail
