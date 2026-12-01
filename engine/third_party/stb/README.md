# stb (vendored)

Single-file public-domain / MIT libraries by Sean Barrett.

- Source: https://github.com/nothings/stb
- Commit: `6b5799bae8a1fe3792691ef4b72ae26434c3e799` (2026-11-19)
- Files (unmodified, license text at the end of each file — MIT or public domain, your choice):
  - `stb_truetype.h` v1.28 — glyph outlines, metrics, kerning (text rendering, ADR-0008)
  - `stb_image.h` v2.34 — PNG decoding (golden-image tests)
  - `stb_image_write.h` v1.19 — PNG encoding (golden-image tests)

The implementations are compiled once in `engine/renderer/src/stb_impl.cpp`, the only translation unit
where compiler warnings are silenced.

To update: download the three files from the new commit, update the commit and versions above, rebuild and run
`evo_tests` (goldens must still match).
