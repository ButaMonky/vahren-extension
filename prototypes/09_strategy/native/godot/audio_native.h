// 音の部品（native/core/audio_engine.*、miniaudio を使う）を Godot につなぐ役。
// GDScript からは AudioNative として使う（scripts/audio/audio.gd が窓口。オートロード「Audio」）。
#pragma once

#include "../core/audio_engine.h"

#include <godot_cpp/classes/audio_effect.hpp>
#include <godot_cpp/classes/audio_effect_instance.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/string.hpp>

namespace godot {

class AudioNative : public RefCounted {
	GDCLASS(AudioNative, RefCounted)
	vx::AudioEngine eng;

protected:
	static void _bind_methods();

public:
	bool init(bool offline, int sample_rate);
	void shutdown();
	bool load_bytes(const String &key, const PackedByteArray &bytes);
	bool has_data(const String &key) const;
	void unload(const String &key);
	Dictionary data_stats(const String &key);
	int bus(const String &name, const String &parent);
	int find_bus(const String &name) const;
	void bus_volume(int b, double vol, double seconds, int curve);
	int bus_duck(int b, double level, double attack, double hold, double release, int curve);
	void bus_unduck(int id, double release);
	void bus_effects(int b, const Array &fx);
	void bus_speed(int b, double speed);
	int play(const String &key, int b, const Dictionary &opts);
	void voice_fade(int v, double to, double seconds, int curve, int64_t at, bool stop_after);
	void voice_stop(int v, int64_t at, double fade);
	void voice_loop(int v, bool loop, double begin, double end);
	void voice_speed(int v, double speed);
	void voice_seek(int v, double seconds);
	double voice_position(int v);
	double voice_length(int v);
	bool voice_playing(int v);
	double voice_level(int v);
	int64_t time() const;
	int sample_rate() const;
	void update();
	PackedFloat32Array render(int frames);
};

// 音声帯のバスごとにDSPの履歴を持つ。
class CutsceneAudioEffectInstanceNative : public AudioEffectInstance {
	GDCLASS(CutsceneAudioEffectInstanceNative, AudioEffectInstance)
	vx::AudioEffectChain chain;

protected:
	static void _bind_methods() {}

public:
	void init(int sample_rate, const std::vector<vx::Effect> &effects);
	void _process(const void *input, AudioFrame *output, int32_t frames) override;
	bool _process_silence() const override;
};

class CutsceneAudioEffectNative : public AudioEffect {
	GDCLASS(CutsceneAudioEffectNative, AudioEffect)
	std::vector<vx::Effect> effects;
	int sample_rate = 0;

protected:
	static void _bind_methods();

public:
	bool configure(const Array &chain, int rate);
	Ref<AudioEffectInstance> _instantiate() override;
};

} // namespace godot
