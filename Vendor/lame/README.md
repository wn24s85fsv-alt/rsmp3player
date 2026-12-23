# LAME 3.100 (MP3 encoder)

iOS can play MP3 but not write it, so the formatter's M4A → MP3 converter uses LAME.

- Source: `lame-3.100.tar.gz` from sourceforge.net/projects/lame,
  SHA-256 `ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e`.
- Unmodified `libmp3lame` files and `lame.h`. `config.h` is ours. The MP3 decoder and SIMD parts are left out.
- Licence: LGPL, see `COPYING` and `LICENSE`.
