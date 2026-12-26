#!/bin/bash
# Invoked in the verified FFmpeg source tree. No network protocols in this build.
set -euo pipefail
./configure --prefix="$1" "${@:2}" --disable-autodetect --disable-gpl --disable-nonfree --disable-version3 \
  --disable-network --disable-doc --disable-debug --disable-x86asm --disable-everything \
  --disable-ffplay --enable-ffmpeg --enable-ffprobe --enable-protocol=file,pipe \
  --enable-demuxer=mov,matroska,mpegts,aac,mp3,ogg,flv,avi,wav,hevc,h264,av1,flac \
  --enable-muxer=mp4,matroska,webm,mov,ipod,ogg,opus,mp3,adts,flac \
  --enable-bsf=aac_adtstoasc,extract_extradata,h264_mp4toannexb,hevc_mp4toannexb,av1_metadata,vp9_superframe \
  --enable-parser=aac,h264,hevc,opus,vp9,av1,mpegaudio,vorbis,flac \
  --enable-decoder=aac,h264,hevc,opus,vp9,av1,mp3,vorbis,flac
make -j 4 ffmpeg ffprobe
mkdir -p "$1"
cp ffmpeg ffprobe "$1/"
