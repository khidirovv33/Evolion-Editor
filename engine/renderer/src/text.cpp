// Fonts (stb_truetype) and text layout: glyph outlines as paths.
#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstring>
#include <cstdlib>
#include <mutex>

#include "internal.h"
#include "stb/stb_truetype.h"

namespace evo::render {

struct FontRegistry::Impl {
  struct Font {
    std::string family;  // lower case
    int weight = 400;
    bool italic = false;
    std::vector<uint8_t> data;
    stbtt_fontinfo info{};
  };
  // Fonts are only appended; a Font never moves (unique_ptr), so a pointer
  // from pick() stays valid while another thread registers more fonts.
  mutable std::mutex mu;
  std::vector<std::unique_ptr<Font>> fonts;

  /// Family match (case-insensitive) → closest weight → italic; otherwise
  /// the first registered font.
  const Font* pick(const std::string& family, int weight, bool italic) const {
    std::string f = family;
    for (char& c : f) c = char(std::tolower(static_cast<unsigned char>(c)));
    const Font* best = nullptr;
    long bestKey = 0;
    std::lock_guard<std::mutex> lock(mu);
    for (const auto& font : fonts) {
      if (font->family != f) continue;
      const long key = long(std::abs(font->weight - weight)) * 2 + (font->italic != italic ? 1 : 0);
      if (!best || key < bestKey) {
        best = font.get();
        bestKey = key;
      }
    }
    if (!best && !fonts.empty()) best = fonts.front().get();
    return best;
  }
};

FontRegistry::FontRegistry() : impl_(std::make_unique<Impl>()) {}
FontRegistry::~FontRegistry() = default;

bool FontRegistry::add(const std::string& family, int weight, bool italic, const uint8_t* data, size_t size) {
  if (data == nullptr || size < 12 || size > (size_t(1) << 30)) return false;
  auto font = std::make_unique<Impl::Font>();
  font->data.assign(data, data + size);
  const uint8_t* d = font->data.data();
  // TrueType (0x00010000, 'true'), OpenType CFF ('OTTO'); collections use the first face.
  const bool known = std::memcmp(d, "\0\1\0\0", 4) == 0 || std::memcmp(d, "true", 4) == 0 ||
                     std::memcmp(d, "OTTO", 4) == 0 || std::memcmp(d, "ttcf", 4) == 0;
  if (!known) return false;
  if (std::memcmp(d, "ttcf", 4) == 0 && size < 16) return false;
  const int offset = stbtt_GetFontOffsetForIndex(d, 0);
  if (offset < 0 || size_t(offset) + 12 > size) return false;
  // stb_truetype trusts the table directory and never sees the buffer size:
  // every table must lie inside the data (truncated / malformed fonts).
  const auto u16 = [d](size_t at) { return uint32_t(d[at]) << 8 | d[at + 1]; };
  const auto u32 = [d](size_t at) {
    return uint32_t(d[at]) << 24 | uint32_t(d[at + 1]) << 16 | uint32_t(d[at + 2]) << 8 | d[at + 3];
  };
  const size_t numTables = u16(size_t(offset) + 4);
  if (numTables == 0 || size_t(offset) + 12 + numTables * 16 > size) return false;
  for (size_t i = 0; i < numTables; ++i) {
    const size_t rec = size_t(offset) + 12 + i * 16;
    const uint64_t at = u32(rec + 8), len = u32(rec + 12);
    if (at + len > size) return false;
  }
  if (!stbtt_InitFont(&font->info, d, offset)) return false;
  if (font->info.numGlyphs <= 0) return false;
  font->family = family;
  for (char& c : font->family) c = char(std::tolower(static_cast<unsigned char>(c)));
  font->weight = weight;
  font->italic = italic;
  std::lock_guard<std::mutex> lock(impl_->mu);
  impl_->fonts.push_back(std::move(font));
  return true;
}

bool FontRegistry::empty() const {
  std::lock_guard<std::mutex> lock(impl_->mu);
  return impl_->fonts.empty();
}

namespace detail {

namespace {

std::vector<std::vector<uint32_t>> splitLines(const std::string& s) {
  std::vector<std::vector<uint32_t>> lines(1);
  for (size_t i = 0; i < s.size();) {
    const auto c = static_cast<unsigned char>(s[i]);
    uint32_t cp = 0xFFFD;
    int len = 1;
    if (c < 0x80) {
      cp = c;
    } else if ((c >> 5) == 6 && i + 1 < s.size()) {
      cp = ((c & 0x1Fu) << 6) | (static_cast<unsigned char>(s[i + 1]) & 0x3Fu);
      len = 2;
    } else if ((c >> 4) == 14 && i + 2 < s.size()) {
      cp = ((c & 0x0Fu) << 12) | ((static_cast<unsigned char>(s[i + 1]) & 0x3Fu) << 6) |
           (static_cast<unsigned char>(s[i + 2]) & 0x3Fu);
      len = 3;
    } else if ((c >> 3) == 30 && i + 3 < s.size()) {
      cp = ((c & 0x07u) << 18) | ((static_cast<unsigned char>(s[i + 1]) & 0x3Fu) << 12) |
           ((static_cast<unsigned char>(s[i + 2]) & 0x3Fu) << 6) | (static_cast<unsigned char>(s[i + 3]) & 0x3Fu);
      len = 4;
    }
    i += size_t(len);
    if (cp == '\n') {
      lines.emplace_back();
    } else if (cp != '\r') {
      lines.back().push_back(cp == '\t' ? uint32_t(' ') : cp);
    }
  }
  return lines;
}

}  // namespace

bool layoutText(const FontRegistry::Impl& fonts, const TextStyle& s, double tol, TextLayout& out) {
  const auto* font = fonts.pick(s.family, s.weight, s.italic);
  if (!font || !(s.size > 0)) return false;
  const stbtt_fontinfo* info = &font->info;
  const double scale = stbtt_ScaleForMappingEmToPixels(info, float(s.size));
  int asc = 0, desc = 0, gap = 0;
  stbtt_GetFontVMetrics(info, &asc, &desc, &gap);
  if (asc - desc <= 0) {
    asc = 800;
    desc = -200;
  }

  struct Line {
    std::vector<int> glyphs;
    std::vector<double> x;  // pen position of each glyph
    double width = 0;
  };
  const auto cps = splitLines(s.content);
  std::vector<Line> lines(cps.size());
  double blockW = 0;
  for (size_t li = 0; li < cps.size(); ++li) {
    Line& L = lines[li];
    double pen = 0;
    int prev = -1;
    for (const uint32_t cp : cps[li]) {
      const int g = stbtt_FindGlyphIndex(info, int(cp));
      if (prev >= 0) pen += stbtt_GetGlyphKernAdvance(info, prev, g) * scale + s.tracking;
      int adv = 0, lsb = 0;
      stbtt_GetGlyphHMetrics(info, g, &adv, &lsb);
      L.glyphs.push_back(g);
      L.x.push_back(pen);
      pen += adv * scale;
      prev = g;
    }
    L.width = pen;
    blockW = std::max(blockW, pen);
  }

  // Flutter-like line box: height 1.2·size (+ leading in px), ascent and
  // descent scaled to fill it; the whole block is centred on the origin.
  const double lineH = 1.2 * s.size + s.leading;
  const double blockH = lineH * double(lines.size());
  const double baseline0 = -blockH / 2 + s.leading / 2 + 1.2 * s.size * double(asc) / double(asc - desc);

  PathBuilder b(tol);
  for (size_t li = 0; li < lines.size(); ++li) {
    const Line& L = lines[li];
    const double x0 = s.align == 0 ? -blockW / 2 : s.align == 2 ? blockW / 2 - L.width : -L.width / 2;
    const double by = baseline0 + double(li) * lineH;
    for (size_t gi = 0; gi < L.glyphs.size(); ++gi) {
      stbtt_vertex* v = nullptr;
      const int n = stbtt_GetGlyphShape(info, L.glyphs[gi], &v);
      const double ox = x0 + L.x[gi];
      auto P = [&](double x, double y) { return Pt{ox + x * scale, by - y * scale}; };
      bool open = false;
      for (int i = 0; i < n; ++i) {
        const stbtt_vertex& q = v[i];
        switch (q.type) {
          case STBTT_vmove:
            if (open) b.close();
            b.moveTo(P(q.x, q.y));
            open = true;
            break;
          case STBTT_vline: b.lineTo(P(q.x, q.y)); break;
          case STBTT_vcurve: b.quadTo(P(q.cx, q.cy), P(q.x, q.y)); break;
          case STBTT_vcubic: b.cubicTo(P(q.cx, q.cy), P(q.cx1, q.cy1), P(q.x, q.y)); break;
          default: break;
        }
      }
      if (open) b.close();
      stbtt_FreeShape(info, v);
    }
  }
  out.glyphs = b.take();
  out.width = blockW;
  out.height = blockH;
  return true;
}

}  // namespace detail
}  // namespace evo::render
