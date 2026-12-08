package simulation

import    "core:math"
import    "core:math/linalg"
import    "core:math/rand"
import k2 "karl2d"

FUR_COLORS :: [?]k2.Color{
	{118, 108, 100, 255},
	{ 92,  84,  78, 255},
	{138, 118,  98, 255},
	{106, 102, 100, 255},
}
FUR_JITTER :: f32(10)

TAIL_SEGMENTS    :: 12
TAIL_SEGMENT_LEN :: f32(1.6)
TAIL_BASE        :: f32(-7.5)
TAIL_WAVE_SPEED  :: f32(6)
TAIL_WAVE_PER_PX :: f32(0.08)

GAIT_RAD_PER_PX :: f32(0.6)

FACING_MIN_SPEED :: f32(3)

heading :: proc "contextless" (boid: Boid) -> Vec2 {
	if boid.facing != {} {
		return boid.facing
	}
	fwd := linalg.normalize0(boid.vel)
	if fwd == {} {
		return {1, 0}
	}
	return fwd
}

jitter_channel :: proc "contextless" (c: u8, j: f32) -> u8 {
	return u8(clamp(f32(c) + j, 0, 255))
}

init_rat :: proc(boid: ^Boid) {
	palette := FUR_COLORS
	base := palette[rand.int_max(len(palette))]
	j := rand.float32_range(-FUR_JITTER, FUR_JITTER)
	boid.fur = {jitter_channel(base.r, j), jitter_channel(base.g, j), jitter_channel(base.b, j), 255}

	boid.gait_phase = rand.float32_range(0, math.TAU)
	boid.tail_phase = rand.float32_range(0, math.TAU)
	boid.facing = linalg.normalize0(boid.vel)

	fwd := heading(boid^)
	for i in 0..<TAIL_SEGMENTS {
		boid.tail[i] = boid.pos + fwd * (TAIL_BASE - f32(i) * TAIL_SEGMENT_LEN)
	}
}

update_rat :: proc "contextless" (boid: ^Boid, dt: f32) {
	speed := linalg.length(boid.vel)
	boid.gait_phase = math.mod(boid.gait_phase + speed * dt * GAIT_RAD_PER_PX, math.TAU)
	boid.tail_phase = math.mod(boid.tail_phase + dt * (TAIL_WAVE_SPEED + speed * TAIL_WAVE_PER_PX), math.TAU)
	if speed > FACING_MIN_SPEED {
		boid.facing = boid.vel / speed
	}

	fwd := heading(boid^)
	boid.tail[0] = boid.pos + fwd * TAIL_BASE
	for i in 1..<TAIL_SEGMENTS {
		d := linalg.normalize0(diff_dir(boid.tail[i], boid.tail[i - 1]))
		if d == {} {
			d = -fwd
		}
		boid.tail[i] = boid.tail[i - 1] + d * TAIL_SEGMENT_LEN
	}
}
