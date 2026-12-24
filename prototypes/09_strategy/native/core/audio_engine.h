// 音の部品（miniaudio を使う）。Godot に頼らない普通の C++。
//   ・音の通り道（バス）：BGM・SE・VOICE などを木の形につなぐ。バスごとに音量・フェード・ダッキング（下げる）・エフェクト
//   ・声（ボイス）：1つの再生。始める時刻をサンプル単位で決められる（小節の頭ぴったりに切り替えるため）
//   ・フェードは曲線つき（直線・等パワー・S字・dB）で、音の処理の中で1サンプルずつ計算する（ブツッという音を出さない）
//   ・ループの範囲は再生中に変えられる（サビだけを繰り返す）
#pragma once
#include <atomic>
#include <cstdint>
#include <map>
#include <memory>
#include <string>
#include <vector>

struct ma_engine;

namespace vx {

enum Curve { CURVE_LINEAR = 0, CURVE_EQUAL_POWER = 1, CURVE_S = 2, CURVE_DB = 3 };

struct Effect {
	std::string type;          // lpf / hpf / echo / reverb / pitch / gain
	std::map<std::string, double> p;
};

struct PlayOpts {
	double volume = 1.0;
	double speed = 1.0;        // 再生の速さ（音の高さも変わる。テープの早回し）
	double pan = 0.0;
	bool loop = false;
	double loop_begin = -1.0;  // 秒。-1 なら曲の頭
	double loop_end = -1.0;    // 秒。-1 なら曲の終わり
	double loop_crossfade = 0.0; // 秒。0 なら従来のループ
	uint64_t start_at = 0;     // 始める時刻（エンジンの時刻、サンプル数）。0 ならすぐ
	double start_pos = 0.0;    // 曲のどこから（秒）
	double fade_in = 0.0;
	int curve = CURVE_EQUAL_POWER;
	bool stream = true;        // true：少しずつ読む（BGM） false：先に全部読む（短い効果音）
};

struct EnvNode;
struct FxNode;

// 別のミキサーが渡すインターリーブ済みのステレオ float PCM 用。
class AudioEffectChain {
public:
	AudioEffectChain();
	~AudioEffectChain();

	bool init(int sample_rate, const std::vector<Effect> &effects);
	void process(const void *input, void *output, int frames);

private:
	struct State;
	std::unique_ptr<State> state_;
};

class AudioEngine {
public:
	AudioEngine();
	~AudioEngine();

	bool init(bool offline, int sample_rate = 48000);
	void shutdown();
	bool ready() const { return engine_ != nullptr; }

	// 音のデータ（OGG・WAV・MP3・FLAC のファイルの中身）を名前で登録する
	bool load_data(const std::string &key, const uint8_t *data, size_t size);
	bool has_data(const std::string &key) const { return data_.count(key) > 0; }
	void unload_data(const std::string &key);
	// 登録した音の中身を全部読んで、長さ（秒）・大きさ（RMS、0〜1）・一番大きい所（0〜1）を返す（#1872）。
	// 効果音の優先度を自動で決めるのに使う。1回読んだら覚えておく。読めなければ false。
	struct DataStats { double length = 0.0; double rms = 0.0; double peak = 0.0; };
	bool data_stats(const std::string &key, DataStats &out);

	// バス
	int bus(const std::string &name, const std::string &parent);
	int find_bus(const std::string &name) const;
	void bus_volume(int b, double vol, double seconds, int curve);
	int bus_duck(int b, double level, double attack, double hold, double release, int curve);
	void bus_unduck(int duck_id, double release);
	void bus_effects(int b, const std::vector<Effect> &fx);
	void bus_speed(int b, double speed);

	// 声
	int play(const std::string &key, int b, const PlayOpts &o);
	void voice_fade(int v, double to, double seconds, int curve, uint64_t at, bool stop_after);
	void voice_stop(int v, uint64_t at, double fade);
	void voice_loop(int v, bool loop, double begin, double end);
	void voice_speed(int v, double speed);
	void voice_seek(int v, double seconds);
	double voice_position(int v);
	double voice_length(int v);
	bool voice_playing(int v);
	double voice_level(int v);    // いまのフェードの値（0〜1）

	uint64_t time() const;
	int sample_rate() const;
	void update();                                // 終わった声の片付け・ダッキングの保持時間
	int render(float *out, int frames);           // 画面なしの確認用：音を書き出す（offline のとき）

private:
	struct Bus;
	struct Voice;
	struct Duck { int id; int bus; double level; uint64_t release_at; double release; int curve; double attack; bool releasing; };
	void apply_duck(int b, double attack, double release, int curve);
	double eff_speed(int b) const;
	void rewire_bus(Bus &bus);

	ma_engine *engine_ = nullptr;
	bool offline_ = false;
	std::map<std::string, std::vector<uint8_t>> data_;
	std::map<std::string, DataStats> stats_;
	// 効果音（stream=false）用に、先に全部読んだ中身（#1872）。鳴らすたびに読み直すと 1回 0.5 ms ほどかかるため。
	struct Pcm { void *frames = nullptr; uint64_t count = 0; uint32_t channels = 0; uint32_t rate = 0; std::string name; };
	std::map<std::string, Pcm> pcm_;
	const Pcm *ensure_pcm(const std::string &key);
	void free_pcm(const std::string &key);
	std::vector<std::unique_ptr<Bus>> buses_;
	std::map<int, std::unique_ptr<Voice>> voices_;
	std::vector<Duck> ducks_;
	int next_voice_ = 1;
	int next_duck_ = 1;
};

} // namespace vx
