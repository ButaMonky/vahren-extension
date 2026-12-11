// ループ境界だけを混ぜるストリーム用の PCM 入力。
// PCM の読み出しと制御スレッドからの区間設定を分ける。
#pragma once

#include <array>
#include <atomic>
#include <vector>

#include "../third_party/miniaudio/miniaudio.h"

namespace vx {

class AudioLoopSource {
public:
	AudioLoopSource(ma_decoder &decoder, const std::vector<uint8_t> &encoded, double seconds);
	~AudioLoopSource();

	ma_data_source *source();
	void configure(bool loop, double begin, double end);

private:
	enum class Blend { none, pre_roll, post_roll, silence };

	struct Range {
		bool loop = false;
		ma_uint64 begin = 0;
		ma_uint64 end = ~ma_uint64(0);
		ma_uint64 revision = 0;
		ma_uint64 width = 0;
		Blend blend = Blend::none;
		std::vector<float> samples;
	};

	struct Endpoint {
		ma_data_source_base base{};
		AudioLoopSource *owner = nullptr;
	};

	static AudioLoopSource &owner(ma_data_source *source);
	static ma_result on_read(ma_data_source *source, void *out, ma_uint64 count, ma_uint64 *read);
	static ma_result on_seek(ma_data_source *source, ma_uint64 frame);
	static ma_result on_format(ma_data_source *source, ma_format *format, ma_uint32 *channels,
			ma_uint32 *rate, ma_channel *map, size_t map_size);
	static ma_result on_cursor(ma_data_source *source, ma_uint64 *cursor);
	static ma_result on_length(ma_data_source *source, ma_uint64 *length);

	const Range &current_range();
	bool read_boundary(Range &range, ma_uint64 start);
	ma_result read(float *out, ma_uint64 count, ma_uint64 *frames_read);
	void mix(const Range &range, float *out, ma_uint64 position, ma_uint64 count) const;

	ma_decoder &decoder_;
	const std::vector<uint8_t> &encoded_;
	Endpoint endpoint_;
	bool initialized_ = false;
	ma_uint32 channels_ = 0;
	ma_uint32 rate_ = 0;
	ma_uint64 length_ = 0;
	ma_uint64 max_width_ = 0;

	// バッファを制御側、受け渡し用、再生側で一つずつ占有する。
	// 交換が終わるまで、再生側が参照するサンプルは書き換えない。
	static constexpr unsigned READY = 4;
	std::array<Range, 3> ranges_;
	unsigned writer_ = 0;
	std::atomic<unsigned> pending_{1};
	unsigned reader_ = 2;
	ma_uint64 revision_ = 0;
	ma_uint64 wrapped_revision_ = 0;
	std::atomic<ma_uint64> cursor_{0};
};

} // namespace vx
