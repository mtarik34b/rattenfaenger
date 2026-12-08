package simulation

import    "core:math"
import    "core:math/linalg"
import    "core:math/rand"
import k2 "karl2d"

PIPER_SCALE      :: f32(2)
PIPER_SPEED      :: f32(55)
PIPER_TURN_RATE  :: f32(10)
PIPER_ACCEL_RATE :: f32(8)
PIPER_STRIDE     :: f32(3)
PIPER_STEP_RATE  :: f32(0.35)
PIPER_SWAY       :: f32(0.18)
PIPER_SWAY_RATE  :: f32(5)

TOUCH_HOLD_TIME :: f32(0.3)
TOUCH_HOLD_SLOP :: f32(10)

PIPER_SPACE   :: f32(26)
PIPER_BODY    :: f32(16)
WEIGHT_AVOID  :: f32(700)
FEAR_RADIUS   :: f32(120)
FEAR_FULL     :: f32(0.4)
WEIGHT_FEAR   :: f32(900)
FOLLOW_FAR    :: f32(40)
FOLLOW_NEAR   :: f32(10)
FOLLOW_BEHIND :: f32(22)
FRONT_CLEAR   :: f32(70)
WEIGHT_FRONT  :: f32(500)
WEIGHT_FOLLOW :: f32(250)
FOLLOW_IN_QUEUE :: f32(0.2)

PANIC_DURATION    :: f32(2.5)
PANIC_FADE        :: f32(1)
PANIC_SPREAD      :: f32(2)
PANIC_ZIGZAG      :: f32(0.7)
PANIC_ZIGZAG_RATE :: f32(9)
PANIC_SPEED_BOOST :: f32(0.8)
LURE_SPEED_BOOST  :: f32(0.4)
WEIGHT_PANIC      :: f32(600)

MAX_NOTES      :: 32
NOTE_INTERVAL  :: f32(0.28)
NOTE_LIFE      :: f32(1.6)
NOTE_RISE      :: f32(22)
NOTE_WOBBLE    :: f32(6)
NOTE_SCALE     :: f32(1.5)

PIPER_RED    :: k2.Color{186,  52,  40, 255}
PIPER_YELLOW :: k2.Color{228, 186,  60, 255}
PIPER_GREEN  :: k2.Color{ 58, 120,  60, 255}
PIPER_WHITE  :: k2.Color{236, 228, 208, 255}
PIPER_SKIN   :: k2.Color{232, 186, 150, 255}
PIPER_SHOE   :: k2.Color{ 70,  48,  32, 255}
PIPE_COLOR   :: k2.Color{196, 160, 104, 255}
PIPER_INK    :: k2.Color{ 50,  36,  24, 255}
SHADOW_COLOR :: k2.Color{ 40,  30,  20,  70}

Floating_Note :: struct {
	pos:    Vec2,
	age:    f32,
	phase:  f32,
	double: bool,
	active: bool,
}

Piper :: struct {
	pos:          Vec2,
	dir:          Vec2,
	target:       Vec2,
	last_mouse:   Vec2,
	touching:     bool,
	touch_piping: bool,
	hold_anchor:  Vec2,
	hold_time:    f32,
	speed:        f32,
	walk_phase:   f32,
	time:         f32,
	piping:       bool,
	note_timer:   f32,
	note_count:   int,
	notes:        [MAX_NOTES]Floating_Note,
}

init_piper :: proc(piper: ^Piper) {
	piper.pos = {W / 2, H / 2}
	piper.target = piper.pos
	piper.dir = {1, 0}
	piper.last_mouse = k2.get_mouse_position()
}

piper_world :: proc "contextless" (origin, fwd, l: Vec2) -> Vec2 {
	return to_world(origin, fwd, l * PIPER_SCALE)
}

pipe_tip :: proc "contextless" (piper: ^Piper) -> Vec2 {
	return piper_world(piper.pos, piper.dir, {15, 0})
}

spawn_note :: proc(piper: ^Piper) {
	for &note in piper.notes {
		if !note.active {
			piper.note_count += 1
			note = {
				pos    = pipe_tip(piper),
				phase  = f32(piper.note_count) * 1.7,
				double = piper.note_count % 3 == 0,
				active = true,
			}
			return
		}
	}
}

update_piper :: proc(piper: ^Piper, dt: f32) {
	scale := k2.get_window_scale()

	mouse := k2.get_mouse_position()
	if mouse != piper.last_mouse {
		piper.last_mouse = mouse
		piper.target = mouse / scale
	}

	touching := false
	touch: Vec2
	for t in k2.get_touches() {
		if !t.went_up {
			touching = true
			touch = t.position / scale
			break
		}
	}
	if touching {
		piper.target = touch
		if !piper.touching || linalg.length(touch - piper.hold_anchor) > TOUCH_HOLD_SLOP {
			piper.hold_anchor = touch
			piper.hold_time = 0
		}
		piper.hold_time += dt
		if piper.hold_time >= TOUCH_HOLD_TIME {
			piper.touch_piping = true
		}
	} else {
		piper.touch_piping = false
	}
	piper.touching = touching
	piper.target.x = clamp(piper.target.x, 0, W)
	piper.target.y = clamp(piper.target.y, 0, H)

	piper.piping = k2.mouse_button_is_held(.Left) || k2.key_is_held(.Space) || piper.touch_piping

	to := piper.target - piper.pos
	dist := linalg.length(to)
	desired_speed := dist > 2 ? min(PIPER_SPEED, dist * 4) : 0
	piper.speed += (desired_speed - piper.speed) * (1 - math.exp(-dt * PIPER_ACCEL_RATE))
	if dist > 0.5 {
		turn := 1 - math.exp(-dt * PIPER_TURN_RATE)
		piper.dir = linalg.normalize0(linalg.lerp(piper.dir, to / dist, turn))
		if piper.dir == {} {
			piper.dir = to / dist
		}
	}

	piper.pos += piper.dir * piper.speed * dt
	piper.pos.x = clamp(piper.pos.x, 0, W)
	piper.pos.y = clamp(piper.pos.y, 0, H)
	piper.walk_phase = math.mod(piper.walk_phase + piper.speed * dt * PIPER_STEP_RATE, math.TAU)
	piper.time += dt

	if piper.piping {
		piper.note_timer -= dt
		if piper.note_timer <= 0 {
			spawn_note(piper)
			piper.note_timer = NOTE_INTERVAL
		}
	} else {
		piper.note_timer = 0
	}

	for &note in piper.notes {
		if !note.active {
			continue
		}
		note.age += dt
		note.pos.y -= NOTE_RISE * dt
		note.pos.x += NOTE_WOBBLE * math.cos(note.phase + note.age * 4) * dt
		if note.age >= NOTE_LIFE {
			note.active = false
		}
	}
}

start_following :: proc(ctx: ^Context) {
	ctx.panic = 0
}

start_panic :: proc(ctx: ^Context) {
	ctx.panic = PANIC_DURATION
	for &boid in ctx.boids {
		away := diff_dir(boid.pos, ctx.piper.pos)
		boid.panic_angle = math.atan2(away.y, away.x) + rand.float32_range(-PANIC_SPREAD, PANIC_SPREAD)
		boid.panic_phase = rand.float32_range(0, math.TAU)
	}
}

panic_level :: proc "contextless" (ctx: ^Context) -> f32 {
	return math.smoothstep(f32(0), PANIC_FADE, ctx.panic)
}

fear_level :: proc "contextless" (ctx: ^Context, boid: ^Boid) -> f32 {
	if ctx.lure > 0 {
		return 0
	}
	dist := linalg.length(diff_dir(boid.pos, ctx.piper.pos))
	return 1 - math.smoothstep(FEAR_RADIUS * FEAR_FULL, FEAR_RADIUS, dist)
}

alarm_level :: proc "contextless" (ctx: ^Context, boid: ^Boid) -> f32 {
	return max(panic_level(ctx), fear_level(ctx, boid))
}

get_piper_force :: proc "contextless" (ctx: ^Context, boid: ^Boid, sees_rats_ahead: bool) -> (force: Vec2) {
	away := diff_dir(boid.pos, ctx.piper.pos)
	dist := linalg.length(away)
	away_dir := linalg.normalize0(away)

	if ctx.lure > 0 {
		force += ctx.lure * (1 - math.smoothstep(PIPER_BODY, PIPER_SPACE, dist)) * WEIGHT_AVOID * away_dir

		dir := ctx.piper.dir
		ahead := linalg.dot(away, dir)
		if ahead > 0 {
			side_dir := linalg.normalize0(away - dir * ahead)
			if side_dir == {} {
				side_dir = {-dir.y, dir.x}
			}
			clear_dir := linalg.normalize0(side_dir - dir)
			force += ctx.lure * (1 - math.smoothstep(PIPER_SPACE, FRONT_CLEAR, dist)) * WEIGHT_FRONT * clear_dir
		}

		to_behind := diff_dir(ctx.piper.pos - dir * FOLLOW_BEHIND, boid.pos)
		queue := sees_rats_ahead && ahead <= 0 ? FOLLOW_IN_QUEUE : 1
		pull := math.smoothstep(FOLLOW_NEAR, FOLLOW_FAR, linalg.length(to_behind))
		force += ctx.lure * queue * pull * WEIGHT_FOLLOW * linalg.normalize0(to_behind)
	} else {
		force += fear_level(ctx, boid) * WEIGHT_FEAR * away_dir
	}

	panic := panic_level(ctx)
	if panic > 0 {
		angle := boid.panic_angle + PANIC_ZIGZAG * math.sin(ctx.piper.time * PANIC_ZIGZAG_RATE + boid.panic_phase)
		force += panic * WEIGHT_PANIC * Vec2{math.cos(angle), math.sin(angle)}
	}
	return
}

draw_ellipse_arc :: proc(center, axis_x, axis_y: Vec2, a0, a1: f32, color: k2.Color, segments := 8) {
	prev := center + axis_x * math.cos(a0) + axis_y * math.sin(a0)
	for i in 1..=segments {
		angle := a0 + (a1 - a0) * f32(i) / f32(segments)
		p := center + axis_x * math.cos(angle) + axis_y * math.sin(angle)
		k2.draw_triangle({center, prev, p}, color)
		prev = p
	}
}

draw_piper :: proc(piper: ^Piper) {
	o := piper.pos
	sway := piper.piping ? PIPER_SWAY * math.sin(piper.time * PIPER_SWAY_RATE) : 0
	f := linalg.normalize0(piper.dir + Vec2{-piper.dir.y, piper.dir.x} * sway)
	s := Vec2{-f.y, f.x}
	k := PIPER_SCALE

	draw_ellipse(o + Vec2{2, 3} * k, Vec2{11, 0} * k, Vec2{0, 9} * k, SHADOW_COLOR, 16)

	step := PIPER_STRIDE * math.sin(piper.walk_phase)
	draw_ellipse(piper_world(o, f, {step, 3.5}), f * 3.4 * k, s * 1.8 * k, PIPER_SHOE)
	draw_ellipse(piper_world(o, f, {-step, -3.5}), f * 3.4 * k, s * 1.8 * k, PIPER_SHOE)

	body := piper_world(o, f, {0, 0})
	draw_ellipse_arc(body, f * 4.6 * k, s * 8.4 * k, 0, math.PI, PIPER_RED)
	draw_ellipse_arc(body, f * 4.6 * k, s * 8.4 * k, math.PI, math.TAU, PIPER_GREEN)
	draw_ellipse_arc(body, f * 3.4 * k, s * 5.2 * k, 0, math.PI, PIPER_YELLOW)
	draw_ellipse_arc(body, f * 3.4 * k, s * 5.2 * k, math.PI, math.TAU, PIPER_WHITE)

	pipe_start := piper_world(o, f, {3, 0})
	tip := piper_world(o, f, {15, 0})
	draw_segment(pipe_start, tip, 1.4 * k, PIPE_COLOR)
	draw_ellipse(tip, f * 0.8 * k, s * 1.6 * k, PIPE_COLOR)
	for x in ([3]f32{9, 11, 13}) {
		k2.draw_circle(piper_world(o, f, {x, 0}), 0.3 * k, PIPER_INK, 6)
	}

	left_hand := piper_world(o, f, {7.5, 0.6})
	right_hand := piper_world(o, f, {10.5, -0.6})
	draw_segment(piper_world(o, f, {0.5, 6.5}), left_hand, 2.6 * k, PIPER_YELLOW)
	draw_segment(piper_world(o, f, {0.5, -6.5}), right_hand, 2.6 * k, PIPER_RED)
	k2.draw_circle(piper_world(o, f, {0.5, 6.5}), 1.8 * k, PIPER_RED, 8)
	k2.draw_circle(piper_world(o, f, {0.5, -6.5}), 1.8 * k, PIPER_GREEN, 8)
	k2.draw_circle(left_hand, 1.2 * k, PIPER_SKIN, 8)
	k2.draw_circle(right_hand, 1.2 * k, PIPER_SKIN, 8)

	k2.draw_circle(piper_world(o, f, {2.6, 0}), 3.2 * k, PIPER_SKIN, 12)

	feather_root := piper_world(o, f, {0, 2.5})
	feather_tip := piper_world(o, f, {-11, 7})
	feather_dir := linalg.normalize0(feather_tip - feather_root)
	feather_mid := (feather_root + feather_tip) / 2
	feather_len := linalg.length(feather_tip - feather_root)
	draw_ellipse(feather_mid, feather_dir * feather_len / 2, Vec2{-feather_dir.y, feather_dir.x} * 1.6 * k, PIPER_WHITE, 12)
	draw_segment(feather_root, feather_tip, 0.4 * k, PIPER_INK)

	hat := piper_world(o, f, {1, 0})
	HAT_COLORS :: [4]k2.Color{PIPER_RED, PIPER_YELLOW, PIPER_GREEN, PIPER_WHITE}
	hat_colors := HAT_COLORS
	k2.draw_circle(hat, 5.8 * k, PIPER_INK, 20)
	for i in 0..<8 {
		a0 := f32(i) / 8 * math.TAU
		a1 := f32(i + 1) / 8 * math.TAU
		draw_ellipse_arc(hat, f * 5.2 * k, s * 5.2 * k, a0, a1, hat_colors[i % 4], 3)
	}
	k2.draw_circle(hat, 1.1 * k, PIPER_INK, 8)
	k2.draw_circle(hat, 0.6 * k, PIPER_YELLOW, 6)
}

draw_note :: proc(note: Floating_Note) {
	a := 1 - math.smoothstep(NOTE_LIFE * 0.6, NOTE_LIFE, note.age)
	a *= math.smoothstep(f32(0), 0.15, note.age)
	color := k2.Color{PIPER_INK.r, PIPER_INK.g, PIPER_INK.b, u8(220 * a)}
	tilt := Vec2{math.cos(f32(-0.4)), math.sin(f32(-0.4))}
	tilt_s := Vec2{-tilt.y, tilt.x}
	p := note.pos
	k := NOTE_SCALE

	if note.double {
		left := p - Vec2{2.6, 0} * k
		right := p + Vec2{2.6, 1} * k
		draw_ellipse(left, tilt * 1.7 * k, tilt_s * 1.2 * k, color, 10)
		draw_ellipse(right, tilt * 1.7 * k, tilt_s * 1.2 * k, color, 10)
		draw_segment(left + Vec2{1.4, 0} * k, left + Vec2{1.4, -7} * k, 0.6 * k, color)
		draw_segment(right + Vec2{1.4, 0} * k, right + Vec2{1.4, -7} * k, 0.6 * k, color)
		draw_segment(left + Vec2{1.4, -7} * k, right + Vec2{1.4, -7} * k, 1.4 * k, color)
	} else {
		draw_ellipse(p, tilt * 1.7 * k, tilt_s * 1.2 * k, color, 10)
		draw_segment(p + Vec2{1.4, 0} * k, p + Vec2{1.4, -7} * k, 0.6 * k, color)
		draw_segment(p + Vec2{1.4, -7} * k, p + Vec2{3.8, -4.4} * k, 0.8 * k, color)
	}
}

draw_notes :: proc(piper: ^Piper) {
	for note in piper.notes {
		if note.active {
			draw_note(note)
		}
	}
}
