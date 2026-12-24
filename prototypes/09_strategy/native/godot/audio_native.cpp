#include "audio_native.h"

#include <godot_cpp/classes/audio_frame.hpp>
#include <godot_cpp/core/class_db.hpp>

#include <cmath>

using namespace godot;

static std::string S(const String &s) {
	CharString c = s.utf8();
	return std::string(c.get_data(), c.length());
}

bool AudioNative::init(bool offline, int sample_rate) { return eng.init(offline, sample_rate); }
void AudioNative::shutdown() { eng.shutdown(); }
bool AudioNative::load_bytes(const String &key, const PackedByteArray &bytes) { return eng.load_data(S(key), bytes.ptr(), (size_t)bytes.size()); }
bool AudioNative::has_data(const String &key) const { return eng.has_data(S(key)); }
void AudioNative::unload(const String &key) { eng.unload_data(S(key)); }

// 音の長さ・大きさ（#1872）。{"length": 秒, "rms": 0〜1, "peak": 0〜1}。読めなければ空。
Dictionary AudioNative::data_stats(const String &key) {
	Dictionary d;
	vx::AudioEngine::DataStats st;
	if (!eng.data_stats(S(key), st)) return d;
	d["length"] = st.length;
	d["rms"] = st.rms;
	d["peak"] = st.peak;
	return d;
}
int AudioNative::bus(const String &name, const String &parent) { return eng.bus(S(name), S(parent)); }
int AudioNative::find_bus(const String &name) const { return eng.find_bus(S(name)); }
void AudioNative::bus_volume(int b, double vol, double seconds, int curve) { eng.bus_volume(b, vol, seconds, curve); }
int AudioNative::bus_duck(int b, double level, double attack, double hold, double release, int curve) { return eng.bus_duck(b, level, attack, hold, release, curve); }
void AudioNative::bus_unduck(int id, double release) { eng.bus_unduck(id, release); }

// fx：[{"type":"reverb","room":0.8,"wet":0.3}, ...]
void AudioNative::bus_effects(int b, const Array &fx) {
	std::vector<vx::Effect> list;
	for (int i = 0; i < fx.size(); i++) {
		Dictionary d = fx[i];
		vx::Effect e;
		e.type = S(String(d.get("type", "")));
		Array keys = d.keys();
		for (int k = 0; k < keys.size(); k++) {
			String key = keys[k];
			if (key == "type") continue;
			Variant v = d[key];
			if (v.get_type() == Variant::FLOAT || v.get_type() == Variant::INT) e.p[S(key)] = double(v);
		}
		list.push_back(e);
	}
	eng.bus_effects(b, list);
}

void AudioNative::bus_speed(int b, double speed) { eng.bus_speed(b, speed); }

int AudioNative::play(const String &key, int b, const Dictionary &o) {
	vx::PlayOpts p;
	p.volume = double(o.get("volume", 1.0));
	p.speed = double(o.get("speed", 1.0));
	p.pan = double(o.get("pan", 0.0));
	p.loop = bool(o.get("loop", false));
	p.loop_begin = double(o.get("loop_begin", -1.0));
	p.loop_end = double(o.get("loop_end", -1.0));
	const Variant crossfade = o.get("loop_crossfade", 0.0);
	if (crossfade.get_type() == Variant::FLOAT || crossfade.get_type() == Variant::INT) {
		p.loop_crossfade = double(crossfade);
	}
	p.start_at = (uint64_t)int64_t(o.get("start_at", 0));
	p.start_pos = double(o.get("start_pos", 0.0));
	p.fade_in = double(o.get("fade_in", 0.0));
	p.curve = int(o.get("curve", 1));
	p.stream = bool(o.get("stream", true));
	return eng.play(S(key), b, p);
}

void AudioNative::voice_fade(int v, double to, double seconds, int curve, int64_t at, bool stop_after) { eng.voice_fade(v, to, seconds, curve, (uint64_t)at, stop_after); }
void AudioNative::voice_stop(int v, int64_t at, double fade) { eng.voice_stop(v, (uint64_t)at, fade); }
void AudioNative::voice_loop(int v, bool loop, double begin, double end) { eng.voice_loop(v, loop, begin, end); }
void AudioNative::voice_speed(int v, double speed) { eng.voice_speed(v, speed); }
void AudioNative::voice_seek(int v, double seconds) { eng.voice_seek(v, seconds); }
double AudioNative::voice_position(int v) { return eng.voice_position(v); }
double AudioNative::voice_length(int v) { return eng.voice_length(v); }
bool AudioNative::voice_playing(int v) { return eng.voice_playing(v); }
double AudioNative::voice_level(int v) { return eng.voice_level(v); }
int64_t AudioNative::time() const { return (int64_t)eng.time(); }
int AudioNative::sample_rate() const { return eng.sample_rate(); }
void AudioNative::update() { eng.update(); }

PackedFloat32Array AudioNative::render(int frames) {
	PackedFloat32Array out;
	out.resize(frames * 2);
	int got = eng.render(out.ptrw(), frames);
	out.resize(got * 2);
	return out;
}

void AudioNative::_bind_methods() {
	ClassDB::bind_method(D_METHOD("init", "offline", "sample_rate"), &AudioNative::init, DEFVAL(false), DEFVAL(48000));
	ClassDB::bind_method(D_METHOD("shutdown"), &AudioNative::shutdown);
	ClassDB::bind_method(D_METHOD("load_bytes", "key", "bytes"), &AudioNative::load_bytes);
	ClassDB::bind_method(D_METHOD("has_data", "key"), &AudioNative::has_data);
	ClassDB::bind_method(D_METHOD("unload", "key"), &AudioNative::unload);
	ClassDB::bind_method(D_METHOD("data_stats", "key"), &AudioNative::data_stats);
	ClassDB::bind_method(D_METHOD("bus", "name", "parent"), &AudioNative::bus);
	ClassDB::bind_method(D_METHOD("find_bus", "name"), &AudioNative::find_bus);
	ClassDB::bind_method(D_METHOD("bus_volume", "bus", "volume", "seconds", "curve"), &AudioNative::bus_volume);
	ClassDB::bind_method(D_METHOD("bus_duck", "bus", "level", "attack", "hold", "release", "curve"), &AudioNative::bus_duck);
	ClassDB::bind_method(D_METHOD("bus_unduck", "id", "release"), &AudioNative::bus_unduck);
	ClassDB::bind_method(D_METHOD("bus_effects", "bus", "effects"), &AudioNative::bus_effects);
	ClassDB::bind_method(D_METHOD("bus_speed", "bus", "speed"), &AudioNative::bus_speed);
	ClassDB::bind_method(D_METHOD("play", "key", "bus", "opts"), &AudioNative::play);
	ClassDB::bind_method(D_METHOD("voice_fade", "voice", "to", "seconds", "curve", "at", "stop_after"), &AudioNative::voice_fade);
	ClassDB::bind_method(D_METHOD("voice_stop", "voice", "at", "fade"), &AudioNative::voice_stop);
	ClassDB::bind_method(D_METHOD("voice_loop", "voice", "loop", "begin", "end"), &AudioNative::voice_loop);
	ClassDB::bind_method(D_METHOD("voice_speed", "voice", "speed"), &AudioNative::voice_speed);
	ClassDB::bind_method(D_METHOD("voice_seek", "voice", "seconds"), &AudioNative::voice_seek);
	ClassDB::bind_method(D_METHOD("voice_position", "voice"), &AudioNative::voice_position);
	ClassDB::bind_method(D_METHOD("voice_length", "voice"), &AudioNative::voice_length);
	ClassDB::bind_method(D_METHOD("voice_playing", "voice"), &AudioNative::voice_playing);
	ClassDB::bind_method(D_METHOD("voice_level", "voice"), &AudioNative::voice_level);
	ClassDB::bind_method(D_METHOD("time"), &AudioNative::time);
	ClassDB::bind_method(D_METHOD("sample_rate"), &AudioNative::sample_rate);
	ClassDB::bind_method(D_METHOD("update"), &AudioNative::update);
	ClassDB::bind_method(D_METHOD("render", "frames"), &AudioNative::render);
}

void CutsceneAudioEffectInstanceNative::init(int sample_rate, const std::vector<vx::Effect> &effects) {
	if (sample_rate > 0 && !chain.init(sample_rate, effects)) {
		WARN_PRINT_ONCE("演出の音声エフェクトを始められませんでした。素材の音を再生します。");
	}
}

void CutsceneAudioEffectInstanceNative::_process(const void *input, AudioFrame *output, int32_t frames) {
	static_assert(sizeof(AudioFrame) == 2 * sizeof(float), "AudioFrame must be stereo float PCM");
	if (frames > 0) chain.process(input, output, frames);
}

bool CutsceneAudioEffectInstanceNative::_process_silence() const {
	return true;
}

static bool read_cutscene_effect(const Variant &value, vx::Effect &effect) {
	if (value.get_type() != Variant::DICTIONARY) return false;
	const Dictionary d = value;
	const Variant type = d.get("type", Variant());
	if (type.get_type() != Variant::STRING) return false;
	effect.type = S(String(type));
	using Limits = std::map<std::string, std::pair<double, double>>;
	static const std::map<std::string, Limits> limits = {
		{"echo", {{"delay", {0.001, 5.0}}, {"feedback", {0.0, 0.99}}, {"wet", {0.0, 1.0}}, {"dry", {0.0, 1.0}}}},
		{"reverb", {{"room", {0.0, 1.0}}, {"damping", {0.0, 1.0}}, {"width", {0.0, 1.0}},
			{"wet", {0.0, 1.0}}, {"dry", {0.0, 1.0}}}},
		{"pitch", {{"semitones", {-24.0, 24.0}}}},
	};
	const auto schema = limits.find(effect.type);
	if (schema == limits.end()) return false;
	const Array keys = d.keys();
	for (int i = 0; i < keys.size(); ++i) {
		if (keys[i].get_type() != Variant::STRING) return false;
		const String name = keys[i];
		if (name == "type") continue;
		const std::string key = S(name);
		const auto range = schema->second.find(key);
		const Variant parameter = d[name];
		if (range == schema->second.end()
				|| (parameter.get_type() != Variant::FLOAT && parameter.get_type() != Variant::INT)) return false;
		const double number = parameter;
		if (!std::isfinite(number) || number < range->second.first || number > range->second.second) return false;
		effect.p.emplace(key, number);
	}
	return true;
}

bool CutsceneAudioEffectNative::configure(const Array &chain, int rate) {
	if (sample_rate != 0 || rate < 8000 || rate > 192000 || chain.is_empty() || chain.size() > 16) return false;
	std::vector<vx::Effect> next;
	next.reserve(chain.size());
	for (int i = 0; i < chain.size(); ++i) {
		vx::Effect effect;
		if (!read_cutscene_effect(chain[i], effect)) return false;
		next.push_back(std::move(effect));
	}
	effects = std::move(next);
	sample_rate = rate;
	return true;
}

Ref<AudioEffectInstance> CutsceneAudioEffectNative::_instantiate() {
	Ref<CutsceneAudioEffectInstanceNative> instance;
	instance.instantiate();
	instance->init(sample_rate, effects);
	return instance;
}

void CutsceneAudioEffectNative::_bind_methods() {
	ClassDB::bind_method(D_METHOD("configure", "effects", "sample_rate"), &CutsceneAudioEffectNative::configure);
}
