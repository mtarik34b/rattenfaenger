package simulation

import    "core:math"
import    "core:slice"
import k2 "karl2d"

SAMPLE_RATE    :: 44100
EIGHTH         :: f32(0.2)
MUSIC_VOLUME   :: f32(0.7)
MUSIC_FADE_IN  :: f32(0.25)
MUSIC_FADE_OUT :: f32(0.8)

PIPE_GAIN     :: f32(0.35)
NOTE_GAP      :: f32(0.025)
ATTACK        :: f32(0.015)
RELEASE       :: f32(0.03)
VIBRATO_RATE  :: f32(5.5)
VIBRATO_DEPTH :: f32(0.004)

TABOR_GAIN :: f32(0.3)
DRONE_GAIN :: f32(0.05)

REST :: i32(0)

Tune_Note :: struct {
	midi:    i32,
	eighths: i32,
}

TUNE :: [?]Tune_Note{
	{74, 2}, {77, 1}, {81, 2}, {86, 1},
	{84, 1}, {81, 1}, {79, 1}, {81, 2}, {77, 1},
	{79, 1}, {77, 1}, {76, 1}, {77, 1}, {74, 1}, {76, 1},
	{72, 2}, {76, 1}, {79, 2}, {76, 1},
	{74, 2}, {77, 1}, {81, 2}, {86, 1},
	{84, 1}, {81, 1}, {79, 1}, {81, 1}, {83, 1}, {84, 1},
	{86, 1}, {84, 1}, {81, 1}, {79, 1}, {76, 1}, {72, 1},
	{74, 3}, {74, 2}, {REST, 1},

	{81, 1}, {86, 1}, {86, 1}, {88, 1}, {86, 1}, {84, 1},
	{81, 1}, {84, 1}, {84, 1}, {86, 1}, {84, 1}, {81, 1},
	{79, 1}, {81, 1}, {83, 1}, {84, 2}, {81, 1},
	{79, 1}, {76, 1}, {72, 1}, {76, 1}, {79, 1}, {81, 1},
	{81, 1}, {86, 1}, {86, 1}, {88, 1}, {86, 1}, {84, 1},
	{81, 1}, {84, 1}, {81, 1}, {79, 1}, {77, 1}, {76, 1},
	{77, 1}, {79, 1}, {81, 1}, {76, 1}, {72, 1}, {76, 1},
	{74, 3}, {74, 2}, {REST, 1},
}

Music :: struct {
	clip:  k2.Audio_Clip,
	sound: k2.Sound,
	level: f32,
	rng:   u32,
}
music: Music

midi_freq :: proc "contextless" (m: i32) -> f32 {
	return 440 * math.pow(2, f32(m - 69) / 12)
}

music_noise :: proc "contextless" () -> f32 {
	music.rng ~= music.rng << 13
	music.rng ~= music.rng >> 17
	music.rng ~= music.rng << 5
	return f32(music.rng) / f32(max(u32)) * 2 - 1
}

synth_pipe_note :: proc "contextless" (out: []f32, start, dur, freq: f32) {
	first := int(start * SAMPLE_RATE)
	held := dur - NOTE_GAP
	n := int((held + RELEASE) * SAMPLE_RATE)
	phase: f32 = 0
	breath: f32 = 0
	for i in 0..<n {
		idx := first + i
		if idx >= len(out) {
			break
		}
		t := f32(i) / SAMPLE_RATE
		env := min(t / ATTACK, 1)
		if t > held {
			env *= max(1 - (t - held) / RELEASE, 0)
		}
		vib := 1 + VIBRATO_DEPTH * math.smoothstep(f32(0.08), 0.25, t) * math.sin(math.TAU * VIBRATO_RATE * t)
		phase += math.TAU * freq * vib / SAMPLE_RATE
		if phase > math.TAU {
			phase -= math.TAU
		}
		tone := math.sin(phase) + 0.25 * math.sin(2 * phase) + 0.12 * math.sin(3 * phase) + 0.05 * math.sin(4 * phase)
		breath += 0.15 * (music_noise() - breath)
		chiff := breath * (0.08 + 0.5 * math.exp(-t / 0.025))
		out[idx] += PIPE_GAIN * env * (tone + chiff)
	}
}

synth_tabor :: proc "contextless" (out: []f32, start, velocity: f32) {
	first := int(start * SAMPLE_RATE)
	n := int(0.25 * SAMPLE_RATE)
	phase: f32 = 0
	for i in 0..<n {
		idx := first + i
		if idx >= len(out) {
			break
		}
		t := f32(i) / SAMPLE_RATE
		phase += math.TAU * (70 + 90 * math.exp(-t / 0.03)) / SAMPLE_RATE
		body := math.sin(phase) * math.exp(-t / 0.12)
		snare := music_noise() * math.exp(-t / 0.05)
		out[idx] += TABOR_GAIN * velocity * (body + 0.35 * snare)
	}
}

synth_drone :: proc "contextless" (out: []f32) {
	length := f64(len(out)) / SAMPLE_RATE
	for m in ([2]i32{50, 57}) {
		f := math.round(f64(midi_freq(m)) * length) / length
		for i in 0..<len(out) {
			p := math.TAU * f * f64(i) / SAMPLE_RATE
			s := math.sin(p) + 0.3 * math.sin(2 * p) + 0.15 * math.sin(3 * p)
			out[i] += DRONE_GAIN * f32(s)
		}
	}
}

synth_music :: proc() -> []f32 {
	tune := TUNE
	total: i32 = 0
	for n in tune {
		total += n.eighths
	}

	out := make([]f32, int(f32(total) * EIGHTH * SAMPLE_RATE))

	start := f32(0)
	for n in tune {
		dur := f32(n.eighths) * EIGHTH
		if n.midi != REST {
			synth_pipe_note(out, start, dur, midi_freq(n.midi))
		}
		start += dur
	}

	for bar in 0..<total / 6 {
		t := f32(bar * 6) * EIGHTH
		synth_tabor(out, t, 1)
		synth_tabor(out, t + 3 * EIGHTH, 0.6)
		if bar % 2 == 1 {
			synth_tabor(out, t + 5 * EIGHTH, 0.35)
		}
	}

	synth_drone(out)

	peak: f32 = 0
	for s in out {
		peak = max(peak, abs(s))
	}
	if peak > 0 {
		gain := 0.8 / peak
		for &s in out {
			s *= gain
		}
	}
	return out
}

init_music :: proc() {
	music.rng = 0x9e3779b9
	samples := synth_music()
	defer delete(samples)
	music.clip = k2.load_audio_clip_from_bytes_raw(slice.to_bytes(samples), .Float32, SAMPLE_RATE, .Mono)
	music.sound = k2.create_sound(music.clip, volume = 0, loop = true)
}

update_music :: proc(dt: f32, playing: bool) {
	if playing {
		music.level = min(music.level + dt / MUSIC_FADE_IN, 1)
	} else {
		music.level = max(music.level - dt / MUSIC_FADE_OUT, 0)
	}

	if music.level > 0 {
		k2.set_sound_volume(music.sound, music.level * MUSIC_VOLUME)
		if !k2.sound_is_playing(music.sound) {
			k2.play_sound(music.sound)
		}
	} else if k2.sound_is_playing(music.sound) {
		k2.pause_sound(music.sound)
	}
}

destroy_music :: proc() {
	k2.destroy_sound(music.sound)
	k2.destroy_audio_clip(music.clip)
}
