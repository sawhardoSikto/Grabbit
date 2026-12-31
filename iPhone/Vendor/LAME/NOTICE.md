# LAME MP3 encoder 3.100

Grabbit uses the LAME project's MP3 encoder. https://lame.sourceforge.io/

The upstream encoder C sources and headers used by this build are included here with their notices. The original archive is https://deb.debian.org/debian/pool/main/l/lame/lame_3.100.orig.tar.gz (SHA-256 ddfe36cab873794038ae2c1210557ad34857a4b6bdc515785d1da9e175b1da1e). See COPYING and LICENSE. No decoder, command-line frontend, assembly or optional SIMD objects are linked. The build uses a portable LP64 configuration in config.h, a local GBEncoder.c wrapper and Public/GBEncoderBridge.h. The upstream encoder .c and .h files are unchanged.

Both Xcode targets compile the included source. To rebuild with a modified encoder, replace or edit the corresponding files under libmp3lame and include, keep the wrapper interface compatible, and build both targets again with Xcode. Tests/Run.sh in the project root runs a standalone encoder check. Preserve notices, source and relinking materials when distributing builds.
