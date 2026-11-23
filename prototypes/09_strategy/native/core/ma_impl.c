/* miniaudio（音の部品）と、OGG の読み込み（stb_vorbis）・リバーブ（verblib）の本体をここで1回だけ組み立てる */
#define STB_VORBIS_HEADER_ONLY
#include "../third_party/miniaudio/stb_vorbis.c"
#define MA_NO_GENERATION
#define MA_NO_ENCODING
#define MINIAUDIO_IMPLEMENTATION
#include "../third_party/miniaudio/miniaudio.h"
#undef STB_VORBIS_HEADER_ONLY
#include "../third_party/miniaudio/stb_vorbis.c"
#include "../third_party/miniaudio/ma_reverb_node.c"
