package simulation

import    "core:math"
import    "core:math/linalg"
import    "core:math/rand"
import k2 "karl2d"

Vec2 :: [2]f32

INIT_W :: 791
INIT_H :: 300
MIN_SIZE :: 2 * max(RADIUS_SEP, RADIUS_ALN, RADIUS_COH) + 1

W := f32(INIT_W)
H := f32(INIT_H)

BOID_COUNT :: 250

RESTART_INTERVAL :: 75.0
FADE_DURATION    :: 1.0

MAX_DT :: f32(0.1)

Context :: struct {
	boids:        []Boid,
	perceptions:  [Perception]Perception_Area,
	flock:        [Perception]Perception_Area,
	procession:   [Perception]Perception_Area,
	dt:           f32,
	start_time:   f64,
	restart_time: f64,
	time:         f64,
	piper:        Piper,
	lure:         f32,
	was_piping:   bool,
	panic:        f32,
}
ctx: Context

main :: proc() {
	init()
	for step() {}
	shutdown()
}

init :: proc() {
	k2.init(INIT_W, INIT_H, "Der Rattenfaenger von Hameln", {anti_alias=true, window_mode=.Windowed})
	k2.set_mouse_touch_emulation(.None)

	ctx.boids = make([]Boid, BOID_COUNT)

	init_piper(&ctx.piper)
	init_music()
	bake_rat_atlas()

	randomize(ctx.boids[:])

	ctx.start_time = 0
	ctx.restart_time = ctx.start_time + RESTART_INTERVAL

	ctx.perceptions = {
		.Separation = {RADIUS_SEP, f32(HFOV_SEP * math.RAD_PER_DEG), WEIGHT_SEP},
		.Alignment  = {RADIUS_ALN, f32(HFOV_ALN * math.RAD_PER_DEG), WEIGHT_ALN},
		.Cohesion   = {RADIUS_COH, f32(HFOV_COH * math.RAD_PER_DEG), WEIGHT_COH},
	}

	assert(ctx.perceptions[.Separation].radius < min(W, H) / 2)
	assert(ctx.perceptions[.Alignment].radius < min(W, H) / 2)
	assert(ctx.perceptions[.Cohesion].radius < min(W, H) / 2)

	ctx.flock = ctx.perceptions
	ctx.procession = {
		.Separation = {PROCESSION_RADIUS_SEP, f32(PROCESSION_HFOV_SEP * math.RAD_PER_DEG), PROCESSION_WEIGHT_SEP},
		.Alignment  = {PROCESSION_RADIUS_ALN, f32(PROCESSION_HFOV_ALN * math.RAD_PER_DEG), PROCESSION_WEIGHT_ALN},
		.Cohesion   = {PROCESSION_RADIUS_COH, f32(PROCESSION_HFOV_COH * math.RAD_PER_DEG), PROCESSION_WEIGHT_COH},
	}
}

step :: proc() -> bool {
	free_all(context.temp_allocator)

	if !k2.update() {
		return false
	}

	if k2.key_went_down(.Escape) || k2.key_went_down(.Q) {
		return false
	}

	update_screen_size()
	update_ground(ctx.time)

	ctx.dt = min(k2.get_frame_time(), MAX_DT)
	ctx.time += f64(ctx.dt)

	update_piper(&ctx.piper, ctx.dt)
	update_music(ctx.dt, ctx.piper.piping)
	piping := ctx.piper.piping
	if piping && !ctx.was_piping {
		start_following(&ctx)
	}
	if !piping && ctx.was_piping {
		start_panic(&ctx)
	}
	ctx.was_piping = piping
	ctx.panic = max(ctx.panic - ctx.dt, 0)
	ctx.lure = piping ? 1 : 0
	ctx.perceptions = piping ? ctx.procession : ctx.flock

	if k2.key_went_down(.R) {
		ctx.restart_time = min(ctx.restart_time, ctx.time + FADE_DURATION)
	}

	if ctx.time >= ctx.restart_time {
		randomize(ctx.boids[:])
		ctx.start_time = ctx.time
		ctx.restart_time = ctx.time + RESTART_INTERVAL
	}

	grid := build_neighbor_grid(ctx.boids[:], ctx.perceptions)
	for &boid, index in ctx.boids {
		update_boid(&ctx, &grid, index)
		update_rat(&boid, ctx.dt)
	}

	draw(&ctx)

	return true
}

update_screen_size :: proc() {
	scale := k2.get_window_scale()
	W = max(f32(k2.get_screen_width()) / scale, MIN_SIZE)
	H = max(f32(k2.get_screen_height()) / scale, MIN_SIZE)
}

shutdown :: proc() {
	delete(ctx.boids)
	destroy_ground()
	destroy_rat_atlas()
	destroy_music()
	k2.shutdown()
}

randomize :: proc(boids: []Boid) {
	// Random positions and velocities
	for &boid in boids {
		px := rand.float32_range(0, W)
		py := rand.float32_range(0, H)

		boid.pos = {px, py}

		vx := rand.float32_range(-W, W)
		vy := rand.float32_range(-H, H)

		boid.vel = linalg.normalize0(Vec2{vx, vy})
		init_rat(&boid)
	}
}