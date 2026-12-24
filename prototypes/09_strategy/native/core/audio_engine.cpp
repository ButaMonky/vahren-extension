// 音の部品の中身。miniaudio の「ノードの木」（音が流れる部品のつながり）の上に、
// 曲線つきのフェード（EnvNode）、エフェクト（フィルター・エコー・リバーブ・ピッチ）を組み立てる。
#include "audio_engine.h"
#include "audio_loop_source.h"

#include <algorithm>
#include <cmath>
#include <cstring>

#include "../third_party/miniaudio/miniaudio.h"
#include "../third_party/miniaudio/ma_reverb_node.h"
#include "../third_party/signalsmith/signalsmith-stretch.h"

namespace vx {

static const double PI = 3.14159265358979323846;
static const ma_uint32 CH = 2;

// ---------- 曲線つきのフェード ----------
struct Env {
	double from = 1.0, to = 1.0;
	uint64_t start = 0, len = 0;
	int curve = CURVE_LINEAR;
};

static double shape(int curve, double p, double from, double to) {
	switch (curve) {
		case CURVE_EQUAL_POWER:
			// 上げるときは sin、下げるときは cos（2つを重ねても音の大きさがへこまない）
			if (to >= from) return from + (to - from) * std::sin(p * PI * 0.5);
			return to + (from - to) * std::cos(p * PI * 0.5);
		case CURVE_S:
			return from + (to - from) * (1.0 - std::cos(p * PI)) * 0.5;
		case CURVE_DB: {
			// 耳に自然な dB の直線（-60 dB を無音とみなす）
			const double floor = 0.001;
			double a = std::max(from, floor), b = std::max(to, floor);
			double v = std::exp(std::log(a) * (1.0 - p) + std::log(b) * p);
			if (to <= 0.0 && p >= 1.0) return 0.0;
			if (from <= 0.0 && p <= 0.0) return 0.0;
			// 無音の近くはなめらかに 0 へつなぐ
			return (v <= floor * 1.0001) ? 0.0 : v;
		}
		default:
			return from + (to - from) * p;
	}
}

static double env_value(const Env &e, uint64_t t) {
	if (t <= e.start || e.len == 0) return t < e.start ? e.from : e.to;
	if (t >= e.start + e.len) return e.to;
	double p = double(t - e.start) / double(e.len);
	return shape(e.curve, p, e.from, e.to);
}

// 簡単な鍵（音の処理の側を長く止めないための、とても短い鍵）
struct SpinLock {
	std::atomic_flag f = ATOMIC_FLAG_INIT;
	void lock() { while (f.test_and_set(std::memory_order_acquire)) {} }
	void unlock() { f.clear(std::memory_order_release); }
};

struct EnvNode {
	ma_node_base base;
	SpinLock lock;
	uint64_t t = 0;              // エンジンの時刻（このノードが毎回処理される前提で数える）
	Env env[2];                  // 0：フェード 1：ダッキング
	std::atomic<bool> done{false};
	bool stop_when_done = false;
	std::atomic<double> level{1.0};
};

static void env_process(ma_node *node, const float **in, ma_uint32 *nin, float **out, ma_uint32 *nout) {
	EnvNode *e = (EnvNode *)node;
	ma_uint32 n = *nout;
	const float *src = in[0];
	float *dst = out[0];
	e->lock.lock();
	Env a = e->env[0], b = e->env[1];
	bool sw = e->stop_when_done;
	e->lock.unlock();
	uint64_t t0 = e->t;
	double g = 1.0;
	for (ma_uint32 i = 0; i < n; i++) {
		g = env_value(a, t0 + i) * env_value(b, t0 + i);
		for (ma_uint32 c = 0; c < CH; c++)
			dst[i * CH + c] = src[i * CH + c] * (float)g;
	}
	e->t = t0 + n;
	e->level.store(env_value(a, e->t));
	if (sw && a.to <= 0.0 && e->t >= a.start + a.len) e->done.store(true);
	(void)nin;
}

static ma_node_vtable env_vtable = {env_process, nullptr, 1, 1, MA_NODE_FLAG_CONTINUOUS_PROCESSING};

static EnvNode *make_env(ma_engine *eng) {
	EnvNode *e = new EnvNode();
	ma_uint32 ch[1] = {CH};
	ma_node_config nc = ma_node_config_init();
	nc.vtable = &env_vtable;
	nc.pInputChannels = ch;
	nc.pOutputChannels = ch;
	if (ma_node_init(ma_engine_get_node_graph(eng), &nc, nullptr, &e->base) != MA_SUCCESS) {
		delete e;
		return nullptr;
	}
	e->t = ma_engine_get_time_in_pcm_frames(eng);
	return e;
}

static void free_env(EnvNode *e) {
	if (!e) return;
	ma_node_uninit(&e->base, nullptr);
	delete e;
}

// slot のフェードを、時刻 at から seconds かけて to へ
static void env_set(EnvNode *e, int slot, double to, uint64_t at, uint64_t len, int curve) {
	e->lock.lock();
	Env &v = e->env[slot];
	double cur = env_value(v, std::max(at, e->t));
	v.from = cur;
	v.to = to;
	v.start = std::max(at, e->t);
	v.len = len;
	v.curve = curve;
	e->lock.unlock();
}

// ---------- 速さを変えずに音の高さを変える（Signalsmith Stretch） ----------
struct PitchNode {
	ma_node_base base;
	signalsmith::stretch::SignalsmithStretch<float> st;
	std::vector<float> inb[CH], outb[CH];
	std::atomic<float> semis{0.0f};
	float applied = 0.0f;
};

static void pitch_process(ma_node *node, const float **in, ma_uint32 *nin, float **out, ma_uint32 *nout) {
	PitchNode *p = (PitchNode *)node;
	ma_uint32 n = *nout;
	float s = p->semis.load();
	if (s != p->applied) {
		p->st.setTransposeSemitones(s);
		p->applied = s;
	}
	for (ma_uint32 c = 0; c < CH; c++) {
		if (p->inb[c].size() < n) {
			p->inb[c].resize(n);
			p->outb[c].resize(n);
		}
		for (ma_uint32 i = 0; i < n; i++) p->inb[c][i] = in[0][i * CH + c];
	}
	float *ip[CH] = {p->inb[0].data(), p->inb[1].data()};
	float *op[CH] = {p->outb[0].data(), p->outb[1].data()};
	p->st.process(ip, (int)n, op, (int)n);
	for (ma_uint32 c = 0; c < CH; c++)
		for (ma_uint32 i = 0; i < n; i++) out[0][i * CH + c] = p->outb[c][i];
	(void)nin;
}

static ma_node_vtable pitch_vtable = {pitch_process, nullptr, 1, 1, MA_NODE_FLAG_CONTINUOUS_PROCESSING};

// ---------- 演出用のエコー ----------
// ma_delay_node は「大きさ」が元の音にも掛かるので、元の音はそのまま出して遅れた音だけを足す（#1389）。
struct EchoNode {
	ma_node_base base;
	std::vector<float> history;
	size_t at = 0;
	float feedback = 0.0f, wet = 0.0f, dry = 1.0f;
};

static void echo_process(ma_node *node, const float **in, ma_uint32 *nin, float **out, ma_uint32 *nout) {
	EchoNode *e = (EchoNode *)node;
	for (ma_uint32 i = 0; i < *nout * CH; i++) {
		const float source = in[0][i];
		const float delayed = e->history[e->at];
		out[0][i] = source * e->dry + delayed * e->wet;
		e->history[e->at] = source + delayed * e->feedback;
		if (++e->at >= e->history.size()) e->at = 0;
	}
	(void)nin;
}

static ma_node_vtable echo_vtable = {echo_process, nullptr, 1, 1, MA_NODE_FLAG_CONTINUOUS_PROCESSING};

// ---------- エフェクトの部品 ----------
struct FxNode {
	std::string type;
	double order = 2, delay_sec = 0.3;   // 作り直さないと変えられない値（フィルターの次数・エコーの遅れ）
	ma_lpf_node lpf;
	ma_hpf_node hpf;
	ma_delay_node delay;
	std::unique_ptr<ma_reverb_node> reverb;
	PitchNode *pitch = nullptr;
	EchoNode *echo = nullptr;
	EnvNode *gain = nullptr;
	ma_node *node = nullptr;
};

static double P(const Effect &f, const char *k, double def) {
	auto it = f.p.find(k);
	return it == f.p.end() ? def : it->second;
}

static FxNode *make_fx(ma_node_graph *g, ma_uint32 sr, const Effect &f, ma_engine *eng = nullptr) {
	FxNode *x = new FxNode();
	x->type = f.type;
	bool ok = false;
	if (f.type == "lpf" || f.type == "hpf") {
		double cut = P(f, "cutoff", f.type == "lpf" ? 1200.0 : 600.0);
		ma_uint32 order = (ma_uint32)P(f, "order", 2);
		x->order = order;
		if (f.type == "lpf") {
			ma_lpf_node_config c = ma_lpf_node_config_init(CH, sr, cut, order);
			ok = ma_lpf_node_init(g, &c, nullptr, &x->lpf) == MA_SUCCESS;
			x->node = (ma_node *)&x->lpf;
		} else {
			ma_hpf_node_config c = ma_hpf_node_config_init(CH, sr, cut, order);
			ok = ma_hpf_node_init(g, &c, nullptr, &x->hpf) == MA_SUCCESS;
			x->node = (ma_node *)&x->hpf;
		}
	} else if (f.type == "echo") {
		x->delay_sec = P(f, "delay", 0.3);
		ma_uint32 frames = (ma_uint32)std::max(1.0, x->delay_sec * sr);
		ma_delay_node_config c = ma_delay_node_config_init(CH, sr, frames, (float)P(f, "feedback", 0.4));
		ok = ma_delay_node_init(g, &c, nullptr, &x->delay) == MA_SUCCESS;
		if (ok) {
			ma_delay_node_set_wet(&x->delay, (float)P(f, "wet", 0.5));
			ma_delay_node_set_dry(&x->delay, (float)P(f, "dry", 1.0));
		}
		x->node = (ma_node *)&x->delay;
	} else if (f.type == "reverb") {
		ma_reverb_node_config c = ma_reverb_node_config_init(CH, sr);
		c.roomSize = (float)P(f, "room", 0.7);
		c.damping = (float)P(f, "damping", 0.5);
		c.width = (float)P(f, "width", 1.0);
		c.wetVolume = (float)P(f, "wet", 0.3);
		c.dryVolume = (float)P(f, "dry", 1.0);
		x->reverb = std::make_unique<ma_reverb_node>();
	ok = ma_reverb_node_init(g, &c, nullptr, x->reverb.get()) == MA_SUCCESS;
		x->node = (ma_node *)x->reverb.get();
	} else if (f.type == "pitch") {
		PitchNode *p = new PitchNode();
		ma_uint32 ch[1] = {CH};
		ma_node_config nc = ma_node_config_init();
		nc.vtable = &pitch_vtable;
		nc.pInputChannels = ch;
		nc.pOutputChannels = ch;
		p->st.presetCheaper(CH, (float)sr);
		p->semis.store((float)P(f, "semitones", 0.0));
		ok = ma_node_init(g, &nc, nullptr, &p->base) == MA_SUCCESS;
		if (!ok) delete p;
		else {
			x->pitch = p;
			x->node = (ma_node *)&p->base;
		}
	} else if (f.type == "gain" && eng) {
		x->gain = make_env(eng);
		ok = x->gain != nullptr;
		if (ok) {
			double v = std::pow(10.0, P(f, "db", 0.0) / 20.0);
			x->gain->env[0].from = x->gain->env[0].to = v;
			x->node = (ma_node *)&x->gain->base;
		}
	}
	if (!ok) {
		delete x;
		return nullptr;
	}
	return x;
}

// 作り直さずに値だけ変える（音が途切れない）。変えられない値が変わったら false
static bool update_fx(ma_engine *eng, FxNode *x, const Effect &f) {
	ma_uint32 sr = ma_engine_get_sample_rate(eng);
	if (x->type != f.type) return false;
	if (f.type == "lpf" || f.type == "hpf") {
		if ((double)(ma_uint32)P(f, "order", 2) != x->order) return false;
		double cut = P(f, "cutoff", f.type == "lpf" ? 1200.0 : 600.0);
		if (f.type == "lpf") {
			ma_lpf_config c = ma_lpf_config_init(ma_format_f32, CH, sr, cut, (ma_uint32)x->order);
			return ma_lpf_node_reinit(&c, &x->lpf) == MA_SUCCESS;
		}
		ma_hpf_config c = ma_hpf_config_init(ma_format_f32, CH, sr, cut, (ma_uint32)x->order);
		return ma_hpf_node_reinit(&c, &x->hpf) == MA_SUCCESS;
	}
	if (f.type == "echo") {
		if (std::fabs(P(f, "delay", 0.3) - x->delay_sec) > 1e-6) return false;
		ma_delay_node_set_decay(&x->delay, (float)P(f, "feedback", 0.4));
		ma_delay_node_set_wet(&x->delay, (float)P(f, "wet", 0.5));
		ma_delay_node_set_dry(&x->delay, (float)P(f, "dry", 1.0));
		return true;
	}
	if (f.type == "reverb") {
		verblib_set_room_size(&x->reverb->reverb, (float)P(f, "room", 0.7));
		verblib_set_damping(&x->reverb->reverb, (float)P(f, "damping", 0.5));
		verblib_set_width(&x->reverb->reverb, (float)P(f, "width", 1.0));
		verblib_set_wet(&x->reverb->reverb, (float)P(f, "wet", 0.3));
		verblib_set_dry(&x->reverb->reverb, (float)P(f, "dry", 1.0));
		return true;
	}
	if (f.type == "pitch") {
		x->pitch->semis.store((float)P(f, "semitones", 0.0));
		return true;
	}
	if (f.type == "gain") {
		double v = std::pow(10.0, P(f, "db", 0.0) / 20.0);
		env_set(x->gain, 0, v, x->gain->t, (uint64_t)(0.02 * sr), CURVE_LINEAR);
		return true;
	}
	return false;
}

static void free_fx(FxNode *x) {
	if (!x) return;
	if (x->type == "lpf") ma_lpf_node_uninit(&x->lpf, nullptr);
	else if (x->type == "hpf") ma_hpf_node_uninit(&x->hpf, nullptr);
	else if (x->type == "echo") ma_delay_node_uninit(&x->delay, nullptr);
	else if (x->type == "reverb") ma_reverb_node_uninit(x->reverb.get(), nullptr);
	else if (x->type == "chain_echo" && x->echo) {
		ma_node_uninit(&x->echo->base, nullptr);
		delete x->echo;
	}
	else if (x->type == "pitch" && x->pitch) {
		ma_node_uninit(&x->pitch->base, nullptr);
		delete x->pitch;
	} else if (x->type == "gain") free_env(x->gain);
	delete x;
}

static FxNode *make_chain_echo(ma_node_graph *g, ma_uint32 sr, const Effect &f) {
	EchoNode *e = new EchoNode();
	e->history.assign((size_t)std::max(1.0, P(f, "delay", 0.3) * sr) * CH, 0.0f);
	e->feedback = (float)P(f, "feedback", 0.4);
	e->wet = (float)P(f, "wet", 0.5);
	e->dry = (float)P(f, "dry", 1.0);
	ma_uint32 ch[1] = {CH};
	ma_node_config config = ma_node_config_init();
	config.vtable = &echo_vtable;
	config.pInputChannels = ch;
	config.pOutputChannels = ch;
	if (ma_node_init(g, &config, nullptr, &e->base) != MA_SUCCESS) {
		delete e;
		return nullptr;
	}
	FxNode *x = new FxNode();
	x->type = "chain_echo";
	x->echo = e;
	x->node = (ma_node *)&e->base;
	return x;
}

// 同時再生する帯で遅延の履歴を共有せず、メモリの総量を制限する。
static constexpr size_t CUTSCENE_DSP_BUFFER_LIMIT = 128 * 1024 * 1024;
static std::atomic<size_t> cutscene_dsp_bytes{0};

// ミキサーから渡されたステレオのブロックを、既存の効果の順番で処理する。
struct AudioEffectChain::State {
	static constexpr int block_frames = 1024;

	ma_node_graph graph{};
	ma_audio_buffer_ref input{};
	ma_data_source_node source{};
	std::vector<FxNode *> effects;
	float input_frames[block_frames * CH];
	float output_frames[block_frames * CH];
	size_t reserved_bytes = 0;
	bool graph_ready = false;
	bool input_ready = false;
	bool source_ready = false;

	~State() {
		if (source_ready) ma_data_source_node_uninit(&source, nullptr);
		if (input_ready) ma_audio_buffer_ref_uninit(&input);
		for (auto *node : effects) free_fx(node);
		if (graph_ready) ma_node_graph_uninit(&graph, nullptr);
		cutscene_dsp_bytes.fetch_sub(reserved_bytes, std::memory_order_relaxed);
	}
};

AudioEffectChain::AudioEffectChain() = default;
AudioEffectChain::~AudioEffectChain() = default;

bool AudioEffectChain::init(int sample_rate, const std::vector<Effect> &effects) {
	auto next = std::make_unique<State>();
	size_t bytes = sizeof(State);
	for (const auto &effect : effects) {
		bytes += sizeof(FxNode);
		if (effect.type == "echo") {
			bytes += (size_t)std::ceil(P(effect, "delay", 0.3) * sample_rate) * CH * sizeof(float);
		} else if (effect.type == "reverb") {
			bytes += sizeof(ma_reverb_node);
		} else if (effect.type == "pitch") {
			// 変換窓とブロック入出力を含め、1秒分を上限計算に見込む。
			bytes += (size_t)sample_rate * CH * sizeof(float);
		}
	}
	size_t allocated = cutscene_dsp_bytes.load(std::memory_order_relaxed);
	do {
		if (bytes > CUTSCENE_DSP_BUFFER_LIMIT - allocated) return false;
	} while (!cutscene_dsp_bytes.compare_exchange_weak(allocated, allocated + bytes, std::memory_order_relaxed));
	next->reserved_bytes = bytes;
	// 既存のミキサーが出力と素材読み込みを担当する。ここではDSPのグラフだけを持つ。
	auto config = ma_node_graph_config_init(CH);
	if (ma_node_graph_init(&config, nullptr, &next->graph) != MA_SUCCESS) return false;
	next->graph_ready = true;
	if (ma_audio_buffer_ref_init(ma_format_f32, CH, nullptr, 0, &next->input) != MA_SUCCESS) return false;
	next->input_ready = true;
	next->input.sampleRate = (ma_uint32)sample_rate;
	auto source_config = ma_data_source_node_config_init(&next->input);
	if (ma_data_source_node_init(&next->graph, &source_config,
			nullptr, &next->source) != MA_SUCCESS) return false;
	next->source_ready = true;
	ma_node *previous = &next->source;
	for (const auto &effect : effects) {
		auto *node = effect.type == "echo" ? make_chain_echo(&next->graph, (ma_uint32)sample_rate, effect)
				: make_fx(&next->graph, (ma_uint32)sample_rate, effect);
		if (!node) return false;
		next->effects.push_back(node);
		if (effect.type == "reverb") {
			// ma_reverb_node_init は設定の値を使わないので、作った後で入れる。dry は中で2倍になる。
			verblib *reverb = &node->reverb->reverb;
			verblib_set_room_size(reverb, (float)P(effect, "room", 0.7));
			verblib_set_damping(reverb, (float)P(effect, "damping", 0.5));
			verblib_set_width(reverb, (float)P(effect, "width", 1.0));
			verblib_set_wet(reverb, (float)P(effect, "wet", 0.3));
			verblib_set_dry(reverb, (float)P(effect, "dry", 1.0) * 0.5f);
		}
		if (node->pitch) {
			for (ma_uint32 channel = 0; channel < CH; ++channel) {
				node->pitch->inb[channel].resize(State::block_frames);
				node->pitch->outb[channel].resize(State::block_frames);
			}
		}
		if (ma_node_attach_output_bus(previous, 0, node->node, 0) != MA_SUCCESS) return false;
		previous = node->node;
	}
	if (ma_node_attach_output_bus(previous, 0, ma_node_graph_get_endpoint(&next->graph), 0) != MA_SUCCESS) return false;
	state_ = std::move(next);
	return true;
}

void AudioEffectChain::process(const void *input, void *output, int frames) {
	const auto *dry = static_cast<const unsigned char *>(input);
	auto *wet = static_cast<unsigned char *>(output);
	if (!state_) {
		std::memmove(wet, dry, frames * CH * sizeof(float));
		return;
	}
	auto &state = *state_;
	while (frames > 0) {
		const int count = std::min(frames, State::block_frames);
		const size_t bytes = count * CH * sizeof(float);
		std::memcpy(state.input_frames, dry, bytes);
		ma_audio_buffer_ref_set_data(&state.input, state.input_frames, (ma_uint64)count);
		ma_uint64 read = 0;
		const auto result = ma_node_graph_read_pcm_frames(&state.graph, state.output_frames, (ma_uint64)count, &read);
		std::memcpy(wet, result == MA_SUCCESS && read == (ma_uint64)count
			? state.output_frames : state.input_frames, bytes);
		dry += bytes;
		wet += bytes;
		frames -= count;
	}
}

// ---------- バスと声 ----------
struct AudioEngine::Bus {
	std::string name;
	int parent = -1;
	ma_sound_group group;
	EnvNode *env = nullptr;
	std::vector<FxNode *> fx;
	double speed = 1.0;
};

struct AudioEngine::Voice {
	int bus = 0;
	ma_sound snd;
	ma_decoder dec;              // BGM（少しずつ読む）は、登録した中身から自分で読む
	bool has_dec = false;
	std::string pcm_key;         // 先に全部読んだ中身（pcm_）を使う効果音なら、その登録の名前（#1872）
	std::unique_ptr<AudioLoopSource> loop_source;
	EnvNode *env = nullptr;
	double speed = 1.0;
	bool stop_requested = false;
	uint64_t stop_at = 0;
};

AudioEngine::AudioEngine() {}
AudioEngine::~AudioEngine() { shutdown(); }

bool AudioEngine::init(bool offline, int sample_rate) {
	if (engine_) return true;
	engine_ = new ma_engine();
	ma_engine_config c = ma_engine_config_init();
	c.channels = CH;
	c.sampleRate = (ma_uint32)sample_rate;
	c.noDevice = offline ? MA_TRUE : MA_FALSE;
	c.defaultVolumeSmoothTimeInPCMFrames = 256;   // 音量の急な変化をなめらかにする
	if (ma_engine_init(&c, engine_) != MA_SUCCESS) {
		delete engine_;
		engine_ = nullptr;
		return false;
	}
	offline_ = offline;
	// いちばん上のバス
	bus("master", "");
	return true;
}

void AudioEngine::shutdown() {
	if (!engine_) return;
	for (auto &kv : voices_) {
		ma_sound_uninit(&kv.second->snd);
		if (kv.second->has_dec) ma_decoder_uninit(&kv.second->dec);
		free_env(kv.second->env);
	}
	voices_.clear();
	for (int i = (int)buses_.size() - 1; i >= 0; i--) {
		Bus &b = *buses_[i];
		ma_sound_group_uninit(&b.group);
		for (FxNode *x : b.fx) free_fx(x);
		free_env(b.env);
	}
	buses_.clear();
	ma_resource_manager *rm = ma_engine_get_resource_manager(engine_);
	while (!pcm_.empty()) free_pcm(pcm_.begin()->first);
	for (auto &kv : data_) ma_resource_manager_unregister_data(rm, kv.first.c_str());
	data_.clear();
	stats_.clear();
	ma_engine_uninit(engine_);
	delete engine_;
	engine_ = nullptr;
}

bool AudioEngine::load_data(const std::string &key, const uint8_t *data, size_t size) {
	if (!engine_ || size == 0) return false;
	if (data_.count(key)) return true;
	auto &buf = data_[key];
	buf.assign(data, data + size);
	ma_resource_manager *rm = ma_engine_get_resource_manager(engine_);
	if (ma_resource_manager_register_encoded_data(rm, key.c_str(), buf.data(), buf.size()) != MA_SUCCESS) {
		data_.erase(key);
		return false;
	}
	return true;
}

void AudioEngine::unload_data(const std::string &key) {
	if (!engine_ || !data_.count(key)) return;
	ma_resource_manager_unregister_data(ma_engine_get_resource_manager(engine_), key.c_str());
	free_pcm(key);
	data_.erase(key);
	stats_.erase(key);
}

const AudioEngine::Pcm *AudioEngine::ensure_pcm(const std::string &key) {
	auto pit = pcm_.find(key);
	if (pit != pcm_.end()) return &pit->second;
	auto dit = data_.find(key);
	if (!engine_ || dit == data_.end()) return nullptr;
	ma_decoder_config dc = ma_decoder_config_init(ma_format_f32, 0, 0);
	ma_uint64 count = 0;
	void *frames = nullptr;
	if (ma_decode_memory(dit->second.data(), dit->second.size(), &dc, &count, &frames) != MA_SUCCESS || frames == nullptr) return nullptr;
	Pcm pcm;
	pcm.frames = frames;
	pcm.count = count;
	pcm.channels = dc.channels > 0 ? dc.channels : 1;
	pcm.rate = dc.sampleRate > 0 ? dc.sampleRate : 48000;
	pcm.name = "pcm:" + key;
	ma_resource_manager *rm = ma_engine_get_resource_manager(engine_);
	if (ma_resource_manager_register_decoded_data(rm, pcm.name.c_str(), frames, count, ma_format_f32, pcm.channels, pcm.rate) != MA_SUCCESS) {
		ma_free(frames, nullptr);
		return nullptr;
	}
	// ついでに長さと大きさも覚える（data_stats がもう一度読まなくて済む）。
	if (!stats_.count(key)) {
		const float *x = (const float *)frames;
		const uint64_t n = count * pcm.channels;
		double sum = 0.0, peak = 0.0;
		for (uint64_t i = 0; i < n; i++) {
			sum += (double)x[i] * x[i];
			peak = std::max(peak, (double)std::fabs(x[i]));
		}
		DataStats st;
		st.length = (double)count / (double)pcm.rate;
		st.rms = n > 0 ? std::sqrt(sum / (double)n) : 0.0;
		st.peak = peak;
		stats_[key] = st;
	}
	return &(pcm_[key] = pcm);
}

void AudioEngine::free_pcm(const std::string &key) {
	auto it = pcm_.find(key);
	if (it == pcm_.end()) return;
	// 鳴っている声がこの中身を使っていれば先に止める（中身を消すと読めなくなる）。
	for (auto vit = voices_.begin(); vit != voices_.end();) {
		if (vit->second->pcm_key == key) {
			ma_sound_uninit(&vit->second->snd);
			if (vit->second->has_dec) ma_decoder_uninit(&vit->second->dec);
			free_env(vit->second->env);
			vit = voices_.erase(vit);
		} else {
			++vit;
		}
	}
	if (engine_) ma_resource_manager_unregister_data(ma_engine_get_resource_manager(engine_), it->second.name.c_str());
	ma_free(it->second.frames, nullptr);
	pcm_.erase(it);
}

bool AudioEngine::data_stats(const std::string &key, DataStats &out) {
	auto sit = stats_.find(key);
	if (sit != stats_.end()) {
		out = sit->second;
		return true;
	}
	auto dit = data_.find(key);
	if (dit == data_.end()) return false;
	ma_decoder dec;
	ma_decoder_config dc = ma_decoder_config_init(ma_format_f32, 0, 0);
	if (ma_decoder_init_memory(dit->second.data(), dit->second.size(), &dc, &dec) != MA_SUCCESS) return false;
	const ma_uint32 ch = dec.outputChannels > 0 ? dec.outputChannels : 1;
	const ma_uint32 rate = dec.outputSampleRate > 0 ? dec.outputSampleRate : 48000;
	std::vector<float> buf(4096 * ch);
	double sum = 0.0, peak = 0.0;
	uint64_t frames = 0;
	for (;;) {
		ma_uint64 got = 0;
		ma_result r = ma_decoder_read_pcm_frames(&dec, buf.data(), 4096, &got);
		for (ma_uint64 i = 0; i < got * ch; i++) {
			const double x = buf[i];
			sum += x * x;
			peak = std::max(peak, std::fabs(x));
		}
		frames += got;
		if (r != MA_SUCCESS || got == 0) break;
	}
	ma_decoder_uninit(&dec);
	DataStats st;
	st.length = (double)frames / (double)rate;
	st.rms = frames > 0 ? std::sqrt(sum / (double)(frames * ch)) : 0.0;
	st.peak = peak;
	stats_[key] = st;
	out = st;
	return true;
}

int AudioEngine::find_bus(const std::string &name) const {
	for (size_t i = 0; i < buses_.size(); i++)
		if (buses_[i]->name == name) return (int)i;
	return -1;
}

// バスの出口：グループ → エフェクト… → フェード → 親のバス（なければ出口）
void AudioEngine::rewire_bus(Bus &b) {
	ma_node *prev = (ma_node *)&b.group;
	for (FxNode *x : b.fx) {
		ma_node_attach_output_bus(prev, 0, x->node, 0);
		prev = x->node;
	}
	ma_node_attach_output_bus(prev, 0, (ma_node *)&b.env->base, 0);
	ma_node *dst = b.parent >= 0 ? (ma_node *)&buses_[b.parent]->group : ma_engine_get_endpoint(engine_);
	ma_node_attach_output_bus((ma_node *)&b.env->base, 0, dst, 0);
}

int AudioEngine::bus(const std::string &name, const std::string &parent) {
	if (!engine_) return -1;
	int f = find_bus(name);
	if (f >= 0) return f;
	int pi = parent.empty() ? -1 : find_bus(parent);
	if (!parent.empty() && pi < 0) pi = find_bus("master");
	auto b = std::make_unique<Bus>();
	b->name = name;
	b->parent = pi;
	if (ma_sound_group_init(engine_, 0, nullptr, &b->group) != MA_SUCCESS) return -1;
	b->env = make_env(engine_);
	buses_.push_back(std::move(b));
	rewire_bus(*buses_.back());
	return (int)buses_.size() - 1;
}

void AudioEngine::bus_volume(int b, double vol, double seconds, int curve) {
	if (b < 0 || b >= (int)buses_.size()) return;
	ma_uint64 now = ma_engine_get_time_in_pcm_frames(engine_);
	env_set(buses_[b]->env, 0, vol, now, (uint64_t)(seconds * sample_rate()), curve);
}

// ダッキング：同じバスに複数の「下げて」があれば、いちばん低いものに合わせる
void AudioEngine::apply_duck(int b, double attack, double release, int curve) {
	double level = 1.0;
	for (auto &d : ducks_)
		if (d.bus == b && !d.releasing) level = std::min(level, d.level);
	Bus &bus = *buses_[b];
	bus.env->lock.lock();
	double cur = env_value(bus.env->env[1], bus.env->t);
	bus.env->lock.unlock();
	double secs = level < cur ? attack : release;
	env_set(bus.env, 1, level, ma_engine_get_time_in_pcm_frames(engine_), (uint64_t)(secs * sample_rate()), curve);
}

int AudioEngine::bus_duck(int b, double level, double attack, double hold, double release, int curve) {
	if (b < 0 || b >= (int)buses_.size()) return -1;
	Duck d;
	d.id = next_duck_++;
	d.bus = b;
	d.level = std::max(0.0, std::min(1.0, level));
	d.release = release;
	d.attack = attack;
	d.curve = curve;
	d.releasing = false;
	// hold < 0 なら、bus_unduck を呼ぶまで下げたまま
	d.release_at = hold < 0 ? UINT64_MAX : time() + (uint64_t)((attack + hold) * sample_rate());
	ducks_.push_back(d);
	apply_duck(b, attack, release, curve);
	return d.id;
}

void AudioEngine::bus_unduck(int id, double release) {
	for (size_t i = 0; i < ducks_.size(); i++) {
		if (ducks_[i].id != id) continue;
		int b = ducks_[i].bus;
		int curve = ducks_[i].curve;
		double rel = release >= 0 ? release : ducks_[i].release;
		ducks_.erase(ducks_.begin() + i);
		apply_duck(b, 0.0, rel, curve);
		return;
	}
}

void AudioEngine::bus_effects(int b, const std::vector<Effect> &fx) {
	if (b < 0 || b >= (int)buses_.size()) return;
	Bus &bus = *buses_[b];
	// 同じ種類が同じ順番なら、作り直さずに値だけ変える（音が途切れない）
	if (fx.size() == bus.fx.size()) {
		bool same = true;
		for (size_t i = 0; i < fx.size() && same; i++) same = fx[i].type == bus.fx[i]->type;
		if (same) {
			bool ok = true;
			for (size_t i = 0; i < fx.size(); i++) ok = update_fx(engine_, bus.fx[i], fx[i]) && ok;
			if (ok) return;
		}
	}
	// 新しい部品を先に作ってからつなぎ替え、古い部品を捨てる
	std::vector<FxNode *> made;
	for (auto &f : fx) {
		FxNode *x = make_fx(ma_engine_get_node_graph(engine_), ma_engine_get_sample_rate(engine_), f, engine_);
		if (x) made.push_back(x);
	}
	std::vector<FxNode *> old = bus.fx;
	bus.fx = made;
	rewire_bus(bus);
	for (FxNode *x : old) free_fx(x);
}

double AudioEngine::eff_speed(int b) const {
	double s = 1.0;
	while (b >= 0) {
		s *= buses_[b]->speed;
		b = buses_[b]->parent;
	}
	return s;
}

void AudioEngine::bus_speed(int b, double speed) {
	if (b < 0 || b >= (int)buses_.size()) return;
	buses_[b]->speed = speed;
	for (auto &kv : voices_) ma_sound_set_pitch(&kv.second->snd, (float)(kv.second->speed * eff_speed(kv.second->bus)));
}

int AudioEngine::play(const std::string &key, int b, const PlayOpts &o) {
	if (!engine_ || b < 0 || b >= (int)buses_.size()) return -1;
	auto v = std::make_unique<Voice>();
	v->bus = b;
	v->speed = o.speed;
	v->env = make_env(engine_);
	if (!v->env) return -1;
	ma_node_attach_output_bus((ma_node *)&v->env->base, 0, (ma_node *)&buses_[b]->group, 0);
	auto dit = data_.find(key);
	if (dit == data_.end()) {
		free_env(v->env);
		return -1;
	}
	ma_sound_config sc = ma_sound_config_init_2(engine_);
	sc.flags = MA_SOUND_FLAG_NO_SPATIALIZATION;
	if (o.stream) {
		// 少しずつ読む：登録した中身（メモリ）から、声ごとにデコーダーを作る
		ma_decoder_config dc = ma_decoder_config_init(ma_format_f32, 0, 0);
		if (ma_decoder_init_memory(dit->second.data(), dit->second.size(), &dc, &v->dec) != MA_SUCCESS) {
			free_env(v->env);
			return -1;
		}
		v->has_dec = true;
		sc.pDataSource = &v->dec;
		if (std::isfinite(o.loop_crossfade) && o.loop_crossfade > 0.0) {
			v->loop_source = std::make_unique<AudioLoopSource>(v->dec, dit->second, o.loop_crossfade);
			if (auto *source = v->loop_source->source()) sc.pDataSource = source;
			else v->loop_source.reset();
		}
	} else if (const Pcm *pcm = ensure_pcm(key)) {
		// 先に全部読んだ中身を使う（#1872）。
		v->pcm_key = key;
		sc.pFilePath = pcm->name.c_str();
		sc.flags |= MA_SOUND_FLAG_DECODE;
	} else {
		sc.pFilePath = key.c_str();
		sc.flags |= MA_SOUND_FLAG_DECODE;
	}
	sc.pInitialAttachment = (ma_node *)&v->env->base;
	sc.initialAttachmentInputBusIndex = 0;
	if (ma_sound_init_ex(engine_, &sc, &v->snd) != MA_SUCCESS) {
		if (v->has_dec) ma_decoder_uninit(&v->dec);
		free_env(v->env);
		return -1;
	}
	ma_sound_set_volume(&v->snd, (float)o.volume);
	ma_sound_set_pan(&v->snd, (float)o.pan);
	ma_sound_set_pitch(&v->snd, (float)(o.speed * eff_speed(b)));
	int id = next_voice_++;
	voices_[id] = std::move(v);
	Voice &vv = *voices_[id];
	if (o.loop || o.loop_begin >= 0 || o.loop_end >= 0) voice_loop(id, o.loop, o.loop_begin, o.loop_end);
	if (o.start_pos > 0.0) voice_seek(id, o.start_pos);
	uint64_t now = time();
	uint64_t at = o.start_at > now ? o.start_at : now;
	// 途中から始めるときは、ごく短いフェードでブツッという音を消す
	double fade = o.fade_in > 0.0 ? o.fade_in : (o.start_pos > 0.0 ? 0.004 : 0.0);
	if (fade > 0.0) {
		vv.env->env[0].from = 0.0;
		vv.env->env[0].to = 0.0;
		env_set(vv.env, 0, 1.0, at, (uint64_t)(fade * sample_rate()), o.curve);
	}
	if (o.start_at > now) ma_sound_set_start_time_in_pcm_frames(&vv.snd, o.start_at);
	ma_sound_start(&vv.snd);
	return id;
}

void AudioEngine::voice_fade(int v, double to, double seconds, int curve, uint64_t at, bool stop_after) {
	auto it = voices_.find(v);
	if (it == voices_.end()) return;
	EnvNode *e = it->second->env;
	env_set(e, 0, to, std::max(at, time()), (uint64_t)(seconds * sample_rate()), curve);
	e->lock.lock();
	e->stop_when_done = stop_after;
	e->lock.unlock();
}

void AudioEngine::voice_stop(int v, uint64_t at, double fade) {
	// 止めるときも必ず短いフェードをかける（ブツッという音を防ぐ）
	voice_fade(v, 0.0, std::max(fade, 0.005), fade > 0.05 ? CURVE_EQUAL_POWER : CURVE_LINEAR, at, true);
}

void AudioEngine::voice_loop(int v, bool loop, double begin, double end) {
	auto it = voices_.find(v);
	if (it == voices_.end()) return;
	if (it->second->loop_source) {
		it->second->loop_source->configure(loop, begin, end);
		return;
	}
	ma_sound *s = &it->second->snd;
	ma_uint32 sr = 0;
	ma_sound_get_data_format(s, nullptr, nullptr, &sr, nullptr, 0);
	ma_uint64 len = 0;
	ma_sound_get_length_in_pcm_frames(s, &len);
	ma_uint64 b = begin > 0 ? (ma_uint64)(begin * sr) : 0;
	ma_uint64 e = end > 0 ? (ma_uint64)(end * sr) : (len > 0 ? len : ~(ma_uint64)0);
	if (len > 0) e = std::min(e, len);
	if (b >= e) b = 0;
	ma_data_source_set_loop_point_in_pcm_frames(ma_sound_get_data_source(s), b, e);
	ma_sound_set_looping(s, loop ? MA_TRUE : MA_FALSE);
}

void AudioEngine::voice_speed(int v, double speed) {
	auto it = voices_.find(v);
	if (it == voices_.end()) return;
	it->second->speed = speed;
	ma_sound_set_pitch(&it->second->snd, (float)(speed * eff_speed(it->second->bus)));
}

void AudioEngine::voice_seek(int v, double seconds) {
	auto it = voices_.find(v);
	if (it == voices_.end()) return;
	ma_uint32 sr = 0;
	ma_sound_get_data_format(&it->second->snd, nullptr, nullptr, &sr, nullptr, 0);
	ma_sound_seek_to_pcm_frame(&it->second->snd, (ma_uint64)(seconds * sr));
}

double AudioEngine::voice_position(int v) {
	auto it = voices_.find(v);
	if (it == voices_.end()) return -1.0;
	float c = 0;
	ma_sound_get_cursor_in_seconds(&it->second->snd, &c);
	// 秒の float は長い曲で粗くなるので、サンプル数から計算し直す
	ma_uint64 f = 0;
	ma_uint32 sr = 0;
	if (ma_sound_get_cursor_in_pcm_frames(&it->second->snd, &f) == MA_SUCCESS &&
		ma_sound_get_data_format(&it->second->snd, nullptr, nullptr, &sr, nullptr, 0) == MA_SUCCESS && sr > 0)
		return double(f) / double(sr);
	return c;
}

double AudioEngine::voice_length(int v) {
	auto it = voices_.find(v);
	if (it == voices_.end()) return 0.0;
	float l = 0;
	ma_sound_get_length_in_seconds(&it->second->snd, &l);
	return l;
}

bool AudioEngine::voice_playing(int v) {
	auto it = voices_.find(v);
	if (it == voices_.end()) return false;
	Voice &vv = *it->second;
	if (vv.env->done.load()) return false;
	if (ma_sound_at_end(&vv.snd)) return false;
	return true;
}

double AudioEngine::voice_level(int v) {
	auto it = voices_.find(v);
	return it == voices_.end() ? 0.0 : it->second->env->level.load();
}

uint64_t AudioEngine::time() const { return engine_ ? ma_engine_get_time_in_pcm_frames(engine_) : 0; }
int AudioEngine::sample_rate() const { return engine_ ? (int)ma_engine_get_sample_rate(engine_) : 48000; }

void AudioEngine::update() {
	if (!engine_) return;
	// 終わった声を片付ける（フェードで消えきった・曲の終わりまで鳴った）
	for (auto it = voices_.begin(); it != voices_.end();) {
		Voice &v = *it->second;
		if (v.env->done.load() || ma_sound_at_end(&v.snd)) {
			ma_sound_uninit(&v.snd);
			if (v.has_dec) ma_decoder_uninit(&v.dec);
			free_env(v.env);
			it = voices_.erase(it);
		} else {
			++it;
		}
	}
	// 保持時間の過ぎたダッキングを戻す
	uint64_t now = time();
	for (size_t i = 0; i < ducks_.size();) {
		if (ducks_[i].release_at <= now) {
			int b = ducks_[i].bus;
			double rel = ducks_[i].release;
			int curve = ducks_[i].curve;
			ducks_.erase(ducks_.begin() + i);
			apply_duck(b, 0.0, rel, curve);
		} else {
			i++;
		}
	}
}

int AudioEngine::render(float *out, int frames) {
	if (!engine_ || !offline_) return 0;
	ma_uint64 got = 0;
	ma_engine_read_pcm_frames(engine_, out, (ma_uint64)frames, &got);
	return (int)got;
}

} // namespace vx
