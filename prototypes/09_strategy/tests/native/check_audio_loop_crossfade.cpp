// 合成したステレオPCMをオフラインで再生し、ループ境界と時刻を確かめる。
#include "audio_engine.h"
#include "audio_loop_source.h"

#include <algorithm>

#include <cmath>
#include <cstdint>
#include <cstdio>
#include <limits>
#include <vector>

namespace {
constexpr int RATE = 48000;
constexpr int LENGTH = 1024;
constexpr int WIDTH = 32;
// ミキサーを通る３フレーム分の遅れを除き、素材フレームで比較する。
constexpr int MIXER_DELAY = 3;
constexpr float TOLERANCE = 0.0003f;
int checks = 0;
int failures = 0;

double seconds(int frames) { return (frames + 0.125) / RATE; }

void check(bool ok, const char *message) {
	++checks;
	if (!ok) {
		std::fprintf(stderr, "FAIL: %s\n", message);
		++failures;
	}
}

void number(std::vector<uint8_t> &bytes, uint32_t value, int size) {
	for (int i = 0; i < size; ++i) {
		bytes.push_back(static_cast<uint8_t>(value >> (i * 8)));
	}
}

void fourcc(std::vector<uint8_t> &bytes, const char *tag) {
	bytes.insert(bytes.end(), tag, tag + 4);
}

std::vector<uint8_t> make_wav() {
	std::vector<uint8_t> bytes;
	fourcc(bytes, "RIFF");
	number(bytes, 36 + LENGTH * 4, 4);
	fourcc(bytes, "WAVE");
	fourcc(bytes, "fmt ");
	number(bytes, 16, 4);
	number(bytes, 1, 2);
	number(bytes, 2, 2);
	number(bytes, RATE, 4);
	number(bytes, RATE * 4, 4);
	number(bytes, 4, 2);
	number(bytes, 16, 2);
	fourcc(bytes, "data");
	number(bytes, LENGTH * 4, 4);
	for (int frame = 0; frame < LENGTH; ++frame) {
		int left = frame < 256 ? 8192 : -8192;
		if (frame >= 8 && frame < 14) left = 16384;
		if (frame == 200) left = 12288;
		if (frame >= 400 && frame < 406) left = -14336;
		if (frame == 700) left = -16384;
		if (frame == 1020) left = -12288;
		number(bytes, static_cast<uint16_t>(left), 2);
		number(bytes, static_cast<uint16_t>(-left / 2), 2);
	}
	return bytes;
}

struct Fixture {
	vx::AudioEngine engine;
	int bus = -1;

	Fixture() {
		const auto wav = make_wav();
		check(engine.init(true, RATE), "offline engine starts");
		bus = engine.bus("BGM", "master");
		check(engine.load_data("synthetic.wav", wav.data(), wav.size()), "synthetic WAV loads");
	}

	int play(int begin, int end, double crossfade = seconds(WIDTH), bool loop = true, bool stream = true) {
		vx::PlayOpts options;
		options.loop = loop;
		options.loop_begin = begin < 0 ? -1.0 : seconds(begin);
		options.loop_end = end < 0 ? -1.0 : seconds(end);
		options.stream = stream;
		options.loop_crossfade = crossfade;
		const int voice = engine.play("synthetic.wav", bus, options);
		check(voice > 0, "voice starts");
		return voice;
	}

	std::vector<float> render(int frames) {
		std::vector<float> pcm(frames * 2);
		check(engine.render(pcm.data(), frames) == frames, "requested frames render");
		return pcm;
	}
};

bool near(float actual, float expected) { return std::fabs(actual - expected) < TOLERANCE; }

float left(const std::vector<float> &pcm, int frame) { return pcm[(frame + MIXER_DELAY) * 2]; }
float right(const std::vector<float> &pcm, int frame) { return pcm[(frame + MIXER_DELAY) * 2 + 1]; }

int find_left(const std::vector<float> &pcm, float marker) {
	for (int frame = 0; frame + MIXER_DELAY + 8 < static_cast<int>(pcm.size()) / 2; ++frame) {
		if (near(left(pcm, frame), marker)) return frame;
	}
	return -1;
}

void check_pre_roll() {
	Fixture f;
	f.play(128, 640);
	const auto pcm = f.render(1728);
	check(near(left(pcm, 200), 0.375f), "the first pass keeps its original start");
	check(left(pcm, 623) > -0.2f && left(pcm, 623) < 0.2f, "preroll overlaps the outgoing tail");
	check(near(left(pcm, 639), 0.25f) && near(left(pcm, 640), 0.25f), "preroll bridges left channel across the seam");
	check(near(right(pcm, 639), -0.125f) && near(right(pcm, 640), -0.125f), "preroll bridges right channel across the seam");
	check(near(left(pcm, 712), 0.375f) && near(left(pcm, 1224), 0.375f), "preroll preserves the 512-frame period");
	check(near(left(pcm, 1151), 0.25f) && near(left(pcm, 1663), 0.25f), "preroll occurs on every wrap");
}

void check_post_roll() {
	Fixture f;
	f.play(0, 640);
	const auto first = f.render(649);
	const auto rest = f.render(1032);
	check(near(left(first, 0), 0.25f), "postroll leaves the first pass untouched");
	check(near(left(first, 639), -0.25f) && near(left(first, 640), -0.25f), "postroll bridges the seam");
	check(near(right(first, 640), 0.125f), "postroll preserves the channels");
	check(near(left(rest, 22), 0.25f), "postroll finishes across a render buffer");
	check(near(left(rest, 191), 0.375f) && near(left(rest, 831), 0.375f), "postroll preserves the 640-frame period");
	check(near(left(rest, 631), -0.25f), "postroll occurs on the next wrap");
}

void check_endpoints() {
	Fixture f;
	f.play(0, LENGTH);
	auto pcm = f.render(LENGTH);
	const auto next = f.render(2260 - LENGTH);
	pcm.insert(pcm.end(), next.begin(), next.end());
	check(near(left(pcm, 0), 0.25f), "full-file fallback leaves the first pass untouched");
	check(near(left(pcm, 1023), 0.0f) && near(left(pcm, 1024), 0.0f), "full-file fallback attenuates both sides of the seam");
	check(near(right(pcm, 2047), 0.0f) && near(right(pcm, 2048), 0.0f), "full-file fallback repeats on both channels");
	check(near(left(pcm, 1224), 0.375f) && near(left(pcm, 2248), 0.375f), "full-file fallback preserves the period");
}

void check_short_context() {
	{
		Fixture f;
		f.play(1, 640);
		const auto pcm = f.render(660);
		check(near(left(pcm, 639), 0.0f) && near(left(pcm, 640), 0.0f),
				"one preroll sample uses the bounded fallback");
	}
	{
		Fixture f;
		f.play(0, LENGTH - 1);
		const auto pcm = f.render(1060);
		check(near(left(pcm, 1022), 0.0f) && near(left(pcm, 1023), 0.0f),
				"one postroll sample uses the bounded fallback");
	}
}
void check_legacy() {
	{
		Fixture f;
		f.play(128, 640, 0.0);
		const auto pcm = f.render(660);
		check(near(left(pcm, 639), -0.25f) && near(left(pcm, 640), 0.25f), "zero leaves the old seam");
	}
	{
		Fixture f;
		f.play(128, 640, std::numeric_limits<double>::infinity());
		const auto pcm = f.render(660);
		check(near(left(pcm, 639), -0.25f) && near(left(pcm, 640), 0.25f), "non-finite duration leaves the old seam");
	}
	{
		Fixture f;
		f.play(-1, -1);
		const auto pcm = f.render(1060);
		check(near(left(pcm, 1023), -0.25f) && near(left(pcm, 1024), 0.25f), "unspecified bounds leave whole-file playback untouched");
	}
	{
		Fixture f;
		f.play(640, 128);
		const auto pcm = f.render(160);
		check(near(left(pcm, 128), 0.25f), "inverted bounds use the legacy fallback");
	}
	{
		Fixture f;
		f.play(255, 257);
		const auto pcm = f.render(265);
		check(near(left(pcm, 257), 0.25f) && near(left(pcm, 258), -0.25f), "a two-frame loop remains bounded");
	}
	{
		Fixture f;
		f.play(128, 640, seconds(WIDTH), false);
		const auto pcm = f.render(660);
		check(near(left(pcm, 639), -0.25f) && near(left(pcm, 640), -0.25f), "a non-looping voice ignores the option");
	}
	{
		Fixture f;
		f.play(128, 640, seconds(WIDTH), false, false);
		const auto pcm = f.render(660);
		check(near(left(pcm, 200), 0.375f) && near(left(pcm, 640), -0.25f), "a decoded sound keeps its old read path");
	}
}

void check_changes_and_seek() {
	Fixture f;
	const int voice = f.play(-1, -1);
	f.render(300);
	f.engine.voice_loop(voice, true, seconds(128), seconds(640));
	const auto first = f.render(350);
	check(near(left(first, 339), 0.25f) && near(left(first, 340), 0.25f), "changing live bounds enables preroll on that voice");

	// ミキサーが先読みしたフレームの後に、シーク先固有のサンプルが来る。
	f.engine.voice_loop(voice, true, 0.0, seconds(704));
	f.engine.voice_seek(voice, seconds(700));
	const auto second = f.render(400);
	const int post = find_left(second, -0.5f);
	check(post >= 0 && near(left(second, post + 3), -0.25f) && near(left(second, post + 4), -0.25f),
			"changing live bounds replaces preroll with postroll");


	f.engine.voice_loop(voice, true, -1.0, -1.0);
	f.engine.voice_seek(voice, seconds(1020));
	const auto released = f.render(1600);
	const int tail = find_left(released, -0.375f);
	check(tail >= 0 && near(left(released, tail + 3), -0.25f) && near(left(released, tail + 4), 0.25f),
			"releasing a section restores the unconfigured whole-file seam");
}
// ミキサーの先読みと別に、PCM入力にseekが届いた直後を確かめる。
void check_source_seek() {
	const auto wav = make_wav();
	ma_decoder decoder;
	const auto config = ma_decoder_config_init(ma_format_f32, 0, 0);
	const auto initialized = ma_decoder_init_memory(wav.data(), wav.size(), &config, &decoder);
	check(initialized == MA_SUCCESS, "seek fixture decoder starts");
	if (initialized != MA_SUCCESS) return;
	{
		vx::AudioLoopSource loop(decoder, wav, seconds(WIDTH));
		loop.configure(true, 0.0, seconds(704));
		auto *source = loop.source();
		std::vector<float> pcm(720 * 2);
		ma_uint64 got = 0;
		ma_data_source_read_pcm_frames(source, pcm.data(), 720, &got);
		check(got == 720 && near(pcm[704 * 2], -0.25f), "postroll is active before the seek");
		check(ma_data_source_seek_to_pcm_frame(source, 6) == MA_SUCCESS, "seek reaches the PCM source");
		ma_data_source_read_pcm_frames(source, pcm.data(), 16, &got);
		check(got == 16 && near(pcm[0], 0.25f) && near(pcm[2 * 2], 0.5f),
				"the PCM source does not carry postroll through an explicit seek");
	}
	ma_decoder_uninit(&decoder);
}

std::vector<float> render_after_release_and_seek(double crossfade, double speed) {
	Fixture f;
	const int voice = f.play(128, 640, crossfade);
	f.engine.voice_speed(voice, speed);
	f.render(static_cast<int>(600 / speed));
	f.engine.voice_loop(voice, true, -1.0, -1.0);
	f.engine.voice_seek(voice, seconds(398));
	return f.render(2400);
}

// 設定が反映された同じ素材位置を、先読みのあるミキサーを通して比較する。
void check_mixer_transition(double speed) {
	const auto cold = render_after_release_and_seek(0.0, speed);
	const auto switched = render_after_release_and_seek(seconds(WIDTH), speed);
	const int cold_marker = find_left(cold, -0.4375f);
	const int switched_marker = find_left(switched, -0.4375f);
	check(cold_marker >= 0 && cold_marker == switched_marker, "mixer reaches the seek marker at the same frame in both paths");
	constexpr int compare_frames = 64;
	if (cold_marker < 0 || switched_marker < 0) return;
	if (std::max(cold_marker, switched_marker) + MIXER_DELAY + compare_frames > int(cold.size() / 2)) {
		check(false, "enough PCM remains after the seek marker");
		return;
	}
	int differing_frames = 0;
	int last_difference = -1;
	for (int frame = 0; frame < std::min(cold_marker, switched_marker); ++frame) {
		if (!near(left(cold, frame), left(switched, frame)) || !near(right(cold, frame), right(switched, frame))) {
			++differing_frames;
			last_difference = frame;
		}
	}
	std::printf("Mixer fixture (speed %.1f): seek marker cold=%d switched=%d, prior differences=%d, last former frame=%d\n",
			speed, cold_marker, switched_marker, differing_frames, last_difference);
	for (int frame = 0; frame < compare_frames; ++frame) {
		if (!near(left(cold, cold_marker + frame), left(switched, switched_marker + frame))
				|| !near(right(cold, cold_marker + frame), right(switched, switched_marker + frame))) {
			check(false, "no previous crossfade leaks into PCM after the seek marker");
			return;
		}
	}
	check(true, "no previous crossfade leaks into PCM after the seek marker");
}

} // namespace

int main() {
	check_pre_roll();
	check_post_roll();
	check_endpoints();
	check_short_context();
	check_legacy();
	check_changes_and_seek();
	check_source_seek();
	check_mixer_transition(1.0);
	check_mixer_transition(0.5);
	std::printf("A/B loop PCM: %d passed, %d failed\n", checks - failures, failures);
	return failures == 0 ? 0 : 1;
}
