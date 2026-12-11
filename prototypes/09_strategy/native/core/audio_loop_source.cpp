// 短い境界のサンプルを混ぜ、B→A のフレーム数を保つ。
#include "audio_loop_source.h"

#include <algorithm>
#include <cmath>

namespace vx {
namespace {
constexpr ma_uint64 NO_END = ~ma_uint64(0);

// 正の秒を素材のPCMフレームに丸める。巨大な入力も整数範囲に収める。
ma_uint64 frame_at(double seconds, ma_uint32 rate) {
	if (!std::isfinite(seconds) || seconds <= 0.0) return 0;
	const double frames = seconds * rate;
	return frames >= double(NO_END) ? NO_END - 1 : static_cast<ma_uint64>(frames);
}
} // namespace

AudioLoopSource::AudioLoopSource(ma_decoder &decoder, const std::vector<uint8_t> &encoded, double seconds)
		: decoder_(decoder), encoded_(encoded) {
	ma_format format = ma_format_unknown;
	if (ma_decoder_get_data_format(&decoder_, &format, &channels_, &rate_, nullptr, 0) != MA_SUCCESS
			|| format != ma_format_f32 || channels_ == 0 || rate_ == 0) return;
	ma_decoder_get_length_in_pcm_frames(&decoder_, &length_);
	// 境界だけに使うため、素材が長くても各バッファの幅は100ミリ秒まで。
	max_width_ = frame_at(std::min(seconds, 0.1), rate_);
	endpoint_.owner = this;
	static const ma_data_source_vtable callbacks{
		on_read, on_seek, on_format, on_cursor, on_length, nullptr,
		MA_DATA_SOURCE_SELF_MANAGED_RANGE_AND_LOOP_POINT
	};
	auto config = ma_data_source_config_init();
	config.vtable = &callbacks;
	initialized_ = ma_data_source_init(&config, &endpoint_.base) == MA_SUCCESS;
}

AudioLoopSource::~AudioLoopSource() {
	if (initialized_) ma_data_source_uninit(&endpoint_.base);
}

ma_data_source *AudioLoopSource::source() {
	return initialized_ ? &endpoint_.base : nullptr;
}

void AudioLoopSource::configure(bool loop, double begin, double end) {
	Range &range = ranges_[writer_];
	range.loop = loop;
	range.begin = frame_at(begin, rate_);
	range.end = end > 0.0 && std::isfinite(end) ? frame_at(end, rate_) : (length_ > 0 ? length_ : NO_END);
	if (length_ > 0) range.end = std::min(range.end, length_);
	const bool valid = std::isfinite(begin) && std::isfinite(end) && (begin >= 0.0 || end >= 0.0)
		&& end != 0.0 && range.begin < range.end;
	if (range.begin >= range.end) range.begin = 0;
	range.revision = ++revision_;
	range.width = 0;
	range.blend = Blend::none;
	if (loop && valid && length_ > 0) {
		const ma_uint64 width = std::min(max_width_, (range.end - range.begin) / 2);
		if (range.begin > 0) {
			range.width = std::min(width, range.begin);
			if (range.width >= 2 && read_boundary(range, range.begin - range.width)) {
				range.blend = Blend::pre_roll;
			}
		} else if (range.end < length_) {
			range.width = std::min(width, length_ - range.end);
			if (range.width >= 2 && read_boundary(range, range.end)) {
				range.blend = Blend::post_roll;
			}
		}
		if (range.blend == Blend::none) {
			range.width = std::min(width, frame_at(0.003, rate_));
			if (range.width >= 2) range.blend = Blend::silence;
		}
	}
	writer_ = pending_.exchange(writer_ | READY, std::memory_order_acq_rel) & ~READY;
}

bool AudioLoopSource::read_boundary(Range &range, ma_uint64 start) {
	ma_decoder extra;
	const auto config = ma_decoder_config_init(ma_format_f32, 0, 0);
	if (ma_decoder_init_memory(encoded_.data(), encoded_.size(), &config, &extra) != MA_SUCCESS) return false;
	range.samples.resize(static_cast<size_t>(range.width) * channels_);
	ma_uint64 got = 0;
	if (ma_decoder_seek_to_pcm_frame(&extra, start) == MA_SUCCESS) {
		ma_decoder_read_pcm_frames(&extra, range.samples.data(), range.width, &got);
	}
	ma_decoder_uninit(&extra);
	return got == range.width;
}

const AudioLoopSource::Range &AudioLoopSource::current_range() {
	if (pending_.load(std::memory_order_acquire) & READY) {
		reader_ = pending_.exchange(reader_, std::memory_order_acq_rel) & ~READY;
	}
	return ranges_[reader_];
}

AudioLoopSource &AudioLoopSource::owner(ma_data_source *source) {
	return *reinterpret_cast<Endpoint *>(source)->owner;
}

ma_result AudioLoopSource::on_read(ma_data_source *source, void *out, ma_uint64 count, ma_uint64 *frames_read) {
	return owner(source).read(static_cast<float *>(out), count, frames_read);
}

ma_result AudioLoopSource::on_seek(ma_data_source *source, ma_uint64 frame) {
	auto &self = owner(source);
	self.wrapped_revision_ = 0;
	const auto result = ma_decoder_seek_to_pcm_frame(&self.decoder_, frame);
	if (result == MA_SUCCESS) self.cursor_.store(frame, std::memory_order_relaxed);
	return result;
}

ma_result AudioLoopSource::on_format(ma_data_source *source, ma_format *format, ma_uint32 *channels,
		ma_uint32 *rate, ma_channel *map, size_t map_size) {
	return ma_decoder_get_data_format(&owner(source).decoder_, format, channels, rate, map, map_size);
}

ma_result AudioLoopSource::on_cursor(ma_data_source *source, ma_uint64 *cursor) {
	*cursor = owner(source).cursor_.load(std::memory_order_relaxed);
	return MA_SUCCESS;
}

ma_result AudioLoopSource::on_length(ma_data_source *source, ma_uint64 *length) {
	*length = owner(source).length_;
	return *length > 0 ? MA_SUCCESS : MA_NOT_IMPLEMENTED;
}

ma_result AudioLoopSource::read(float *out, ma_uint64 count, ma_uint64 *frames_read) {
	const Range &range = current_range();
	ma_uint64 position = cursor_.load(std::memory_order_relaxed);
	ma_uint64 total = 0;
	ma_result result = MA_SUCCESS;
	bool awaiting_data_after_wrap = false;
	while (total < count) {
		// 区間末尾を過ぎた位置へ明示的に移動したときは、素材の末尾までそのまま進む。
		const auto end = range.loop && position <= range.end ? range.end : NO_END;
		const auto wanted = std::min(count - total, end - position);
		ma_uint64 got = 0;
		if (wanted > 0) {
			float *output = out ? out + total * channels_ : nullptr;
			result = ma_decoder_read_pcm_frames(&decoder_, output, wanted, &got);
			if (output && got > 0) mix(range, output, position, got);
			position += got;
			total += got;
		} else {
			result = MA_AT_END;
		}
		if (total == count) {
			result = MA_SUCCESS;
			break;
		}
		if (got > 0) awaiting_data_after_wrap = false;
		if (result == MA_SUCCESS && got < wanted && got > 0) continue;
		if (result != MA_SUCCESS && result != MA_AT_END) break;
		if (!range.loop || (awaiting_data_after_wrap && got == 0)) {
			result = MA_AT_END;
			break;
		}
		const bool crossed_boundary = position == range.end;
		result = ma_decoder_seek_to_pcm_frame(&decoder_, range.begin);
		if (result != MA_SUCCESS) break;
		position = range.begin;
		wrapped_revision_ = crossed_boundary ? range.revision : 0;
		awaiting_data_after_wrap = true;
	}
	cursor_.store(position, std::memory_order_relaxed);
	if (frames_read) *frames_read = total;
	return result;
}

void AudioLoopSource::mix(const Range &range, float *out, ma_uint64 position, ma_uint64 count) const {
	if (range.blend == Blend::none) return;
	auto blend = [&](ma_uint64 start, bool incoming, bool use_samples) {
		const ma_uint64 first = std::max(start, position);
		const ma_uint64 last = std::min(start + range.width, position + count);
		for (ma_uint64 frame = first; frame < last; ++frame) {
			const ma_uint64 index = frame - start;
			const float t = float(index) / float(range.width - 1);
			const float dry = incoming ? t : 1.0f - t;
			float *sample = out + (frame - position) * channels_;
			for (ma_uint32 channel = 0; channel < channels_; ++channel) {
				const float extra = use_samples ? range.samples[index * channels_ + channel] : 0.0f;
				sample[channel] = sample[channel] * dry + extra * (1.0f - dry);
			}
		}
	};
	if (range.blend == Blend::pre_roll || range.blend == Blend::silence) {
		blend(range.end - range.width, false, range.blend == Blend::pre_roll);
	}
	if (wrapped_revision_ == range.revision && (range.blend == Blend::post_roll || range.blend == Blend::silence)) {
		blend(range.begin, true, range.blend == Blend::post_roll);
	}
}

} // namespace vx
