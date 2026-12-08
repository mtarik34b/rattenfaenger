package simulation

import    "core:fmt"
import    "core:math"
import    "core:math/linalg"
import k2 "karl2d"

BACKGROUND    :: k2.Color{204, 178, 108, 255}
SKIN_COLOR    :: k2.Color{222, 158, 158, 255}
FOOT_COLOR    :: k2.Color{190, 138, 134, 255}
TAIL_COLOR    :: k2.Color{205, 146, 140, 255}
EYE_COLOR     :: k2.Color{ 25,  18,  18, 255}
WHISKER_COLOR :: k2.Color{ 70,  64,  60, 255}

FUR_OUTLINE_SHADE :: f32(0.7)

TAIL_WIDTH_BASE :: f32(1.8)
TAIL_WIDTH_TIP  :: f32(0.35)
TAIL_WAVE_AMP   :: f32(1.4)
TAIL_WAVE_K     :: f32(0.55)

STRIDE      :: f32(1.6)
FOOT_RADIUS :: f32(0.9)
FEET        :: [4]Vec2{{2, 3}, {2, -3}, {-5.5, 3.2}, {-5.5, -3.2}}
FEET_PHASE  :: [4]f32{0, math.PI, math.PI, 0}

RAT_REACH :: f32(-TAIL_BASE + TAIL_SEGMENTS * TAIL_SEGMENT_LEN + TAIL_WAVE_AMP + 2)

RAT_ATLAS_SCALE    :: f32(8)
RAT_ATLAS_UNITS    :: f32(32)
RAT_CELL_SIZE      :: Vec2{28, 14}
RAT_CELL_ORIGIN    :: Vec2{12, 7}
RAT_FUR_CELL       :: Vec2{0, 0}
RAT_DETAILS_CELL   :: Vec2{0, 14}
RAT_FOOT_CELL      :: Vec2{0, 28}
RAT_FOOT_SIZE      :: Vec2{4, 4}

rat_atlas: k2.Texture

shade :: proc "contextless" (c: k2.Color, f: f32) -> k2.Color {
	return {u8(f32(c.r) * f), u8(f32(c.g) * f), u8(f32(c.b) * f), c.a}
}

fade :: proc "contextless" (c: k2.Color, a: f32) -> k2.Color {
	return {c.r, c.g, c.b, u8(f32(c.a) * a)}
}

wrap_offsets :: proc "contextless" (pos: Vec2) -> (offsets: [9]Vec2, count: int) {
	for oy in ([3]f32{-H, 0, H}) {
		for ox in ([3]f32{-W, 0, W}) {
			p := pos + Vec2{ox, oy}
			if p.x + RAT_REACH >= 0 && p.x - RAT_REACH <= W && p.y + RAT_REACH >= 0 && p.y - RAT_REACH <= H {
				offsets[count] = {ox, oy}
				count += 1
			}
		}
	}
	return
}

to_world :: proc "contextless" (origin, fwd, l: Vec2) -> Vec2 {
	return origin + fwd * l.x + Vec2{-fwd.y, fwd.x} * l.y
}

draw_segment :: proc(start, end: Vec2, thickness: f32, color: k2.Color) {
	dir := linalg.normalize0(end - start)
	n := Vec2{-dir.y, dir.x} * thickness / 2
	k2.draw_triangle({start + n, end + n, end - n}, color)
	k2.draw_triangle({start + n, end - n, start - n}, color)
}

draw_ellipse :: proc(center, axis_x, axis_y: Vec2, color: k2.Color, segments := 12) {
	prev := center + axis_x
	for i in 1..=segments {
		angle := f32(i) / f32(segments) * math.TAU
		p := center + axis_x * math.cos(angle) + axis_y * math.sin(angle)
		k2.draw_triangle({center, prev, p}, color)
		prev = p
	}
}

tail_normals :: proc "contextless" (pts: [TAIL_SEGMENTS]Vec2) -> (normals: [TAIL_SEGMENTS]Vec2) {
	for i in 0..<TAIL_SEGMENTS {
		prev := pts[max(i - 1, 0)]
		next := pts[min(i + 1, TAIL_SEGMENTS - 1)]
		d := linalg.normalize0(next - prev)
		normals[i] = {-d.y, d.x}
	}
	return
}

draw_rat_tail :: proc(boid: Boid, offset: Vec2, a: f32) {
	pts: [TAIL_SEGMENTS]Vec2
	for i in 0..<TAIL_SEGMENTS {
		pts[i] = boid.tail[i] + offset
	}

	normals := tail_normals(pts)
	for i in 0..<TAIL_SEGMENTS {
		t := f32(i) / f32(TAIL_SEGMENTS - 1)
		pts[i] += normals[i] * TAIL_WAVE_AMP * t * math.sin(boid.tail_phase - f32(i) * TAIL_WAVE_K)
	}
	normals = tail_normals(pts)

	color := fade(TAIL_COLOR, a)
	for i in 0..<TAIL_SEGMENTS - 1 {
		t0 := f32(i) / f32(TAIL_SEGMENTS - 1)
		t1 := f32(i + 1) / f32(TAIL_SEGMENTS - 1)
		w0 := linalg.lerp(TAIL_WIDTH_BASE, TAIL_WIDTH_TIP, t0) / 2
		w1 := linalg.lerp(TAIL_WIDTH_BASE, TAIL_WIDTH_TIP, t1) / 2
		l0 := pts[i] + normals[i] * w0
		r0 := pts[i] - normals[i] * w0
		l1 := pts[i + 1] + normals[i + 1] * w1
		r1 := pts[i + 1] - normals[i + 1] * w1
		k2.draw_triangle({l0, l1, r1}, color)
		k2.draw_triangle({l0, r1, r0}, color)
	}
}

Bake_Image :: struct {
	px:   []u8,
	size: int,
}

bake_pixel_bounds :: proc "contextless" (img: ^Bake_Image, lo, hi: Vec2) -> (x0, y0, x1, y1: int) {
	x0 = clamp(int(math.floor(lo.x * RAT_ATLAS_SCALE)), 0, img.size)
	y0 = clamp(int(math.floor(lo.y * RAT_ATLAS_SCALE)), 0, img.size)
	x1 = clamp(int(math.ceil(hi.x * RAT_ATLAS_SCALE)), 0, img.size)
	y1 = clamp(int(math.ceil(hi.y * RAT_ATLAS_SCALE)), 0, img.size)
	return
}

bake_pixel_center :: proc "contextless" (x, y: int) -> Vec2 {
	return (Vec2{f32(x), f32(y)} + 0.5) / RAT_ATLAS_SCALE
}

bake_put :: proc "contextless" (img: ^Bake_Image, x, y: int, color: k2.Color) {
	i := (y * img.size + x) * 4
	img.px[i + 0] = color.r
	img.px[i + 1] = color.g
	img.px[i + 2] = color.b
	img.px[i + 3] = color.a
}

bake_ellipse :: proc "contextless" (img: ^Bake_Image, center, radii: Vec2, color: k2.Color) {
	x0, y0, x1, y1 := bake_pixel_bounds(img, center - radii, center + radii)
	for y in y0..<y1 {
		for x in x0..<x1 {
			d := (bake_pixel_center(x, y) - center) / radii
			if linalg.dot(d, d) <= 1 {
				bake_put(img, x, y, color)
			}
		}
	}
}

cross2 :: proc "contextless" (a, b: Vec2) -> f32 {
	return a.x * b.y - a.y * b.x
}

bake_triangle :: proc "contextless" (img: ^Bake_Image, a, b, c: Vec2, color: k2.Color) {
	lo := Vec2{min(a.x, b.x, c.x), min(a.y, b.y, c.y)}
	hi := Vec2{max(a.x, b.x, c.x), max(a.y, b.y, c.y)}
	x0, y0, x1, y1 := bake_pixel_bounds(img, lo, hi)
	for y in y0..<y1 {
		for x in x0..<x1 {
			p := bake_pixel_center(x, y)
			w0 := cross2(b - a, p - a)
			w1 := cross2(c - b, p - b)
			w2 := cross2(a - c, p - c)
			if (w0 >= 0 && w1 >= 0 && w2 >= 0) || (w0 <= 0 && w1 <= 0 && w2 <= 0) {
				bake_put(img, x, y, color)
			}
		}
	}
}

bake_segment :: proc "contextless" (img: ^Bake_Image, start, end: Vec2, thickness: f32, color: k2.Color) {
	dir := linalg.normalize0(end - start)
	n := Vec2{-dir.y, dir.x} * thickness / 2
	bake_triangle(img, start + n, end + n, end - n, color)
	bake_triangle(img, start + n, end - n, start - n, color)
}

bake_rat_fur :: proc "contextless" (img: ^Bake_Image, o: Vec2, outline, fur: k2.Color) {
	bake_ellipse(img, o + {-2, 0}, {6.8, 4.2}, outline)
	bake_ellipse(img, o + {-2, 0}, {6.2, 3.6}, fur)

	bake_ellipse(img, o + {4.8, 0}, {4.7, 3.1}, outline)
	bake_triangle(img, o + {6.3, 2.2}, o + {10.2, 0}, o + {6.3, -2.2}, outline)
	bake_ellipse(img, o + {4.8, 0}, {4.2, 2.6}, fur)
	bake_triangle(img, o + {6.5, 1.7}, o + {9.6, 0}, o + {6.5, -1.7}, fur)

	for side in ([2]f32{1, -1}) {
		bake_ellipse(img, o + {3, 2.5 * side}, {1.8, 1.8}, outline)
	}
}

bake_rat_details :: proc "contextless" (img: ^Bake_Image, o: Vec2) {
	for side in ([2]f32{1, -1}) {
		bake_ellipse(img, o + {3, 2.5 * side}, {1.1, 1.1}, SKIN_COLOR)
		bake_ellipse(img, o + {6, 1.3 * side}, {0.6, 0.6}, EYE_COLOR)

		root := o + {8.6, 0.8 * side}
		bake_segment(img, root, o + {11.5, 3.2 * side}, 0.3, WHISKER_COLOR)
		bake_segment(img, root, o + {12, 1.2 * side}, 0.3, WHISKER_COLOR)
	}

	bake_ellipse(img, o + {9.6, 0}, {0.7, 0.7}, SKIN_COLOR)
}

bake_rat_atlas :: proc() {
	size := int(RAT_ATLAS_UNITS * RAT_ATLAS_SCALE)
	img := Bake_Image{px = make([]u8, size * size * 4), size = size}
	defer delete(img.px)

	bake_rat_fur(&img, RAT_FUR_CELL + RAT_CELL_ORIGIN, shade(k2.WHITE, FUR_OUTLINE_SHADE), k2.WHITE)
	bake_rat_details(&img, RAT_DETAILS_CELL + RAT_CELL_ORIGIN)
	bake_ellipse(&img, RAT_FOOT_CELL + RAT_FOOT_SIZE / 2, {FOOT_RADIUS, FOOT_RADIUS}, k2.WHITE)

	rat_atlas = k2.load_texture_from_bytes_raw(img.px, size, size, .RGBA_8_Norm, {generate_mipmap = true})
	k2.set_texture_filter(rat_atlas, .Linear)
}

destroy_rat_atlas :: proc() {
	k2.destroy_texture(rat_atlas)
}

premultiply :: proc "contextless" (c: k2.Color, a: f32) -> k2.Color {
	k := f32(c.a) / 255 * a
	return {u8(f32(c.r) * k), u8(f32(c.g) * k), u8(f32(c.b) * k), u8(255 * k)}
}

atlas_rect :: proc "contextless" (cell, size: Vec2) -> k2.Rect {
	return {cell.x * RAT_ATLAS_SCALE, cell.y * RAT_ATLAS_SCALE, size.x * RAT_ATLAS_SCALE, size.y * RAT_ATLAS_SCALE}
}

draw_rat_body :: proc(boid: Boid, offset: Vec2, a: f32) {
	o := boid.pos + offset
	f := heading(boid)
	rotation := math.atan2(f.y, f.x)
	tex := rat_atlas

	foot_src := atlas_rect(RAT_FOOT_CELL, RAT_FOOT_SIZE)
	foot_color := premultiply(FOOT_COLOR, a)
	feet := FEET
	feet_phase := FEET_PHASE
	for foot, i in feet {
		l := foot
		l.x += STRIDE * math.sin(boid.gait_phase + feet_phase[i])
		p := to_world(o, f, l)
		k2.draw_texture_fit(tex, foot_src, {p.x, p.y, RAT_FOOT_SIZE.x, RAT_FOOT_SIZE.y}, RAT_FOOT_SIZE / 2, 0, foot_color)
	}

	dest := k2.Rect{o.x, o.y, RAT_CELL_SIZE.x, RAT_CELL_SIZE.y}
	k2.draw_texture_fit(tex, atlas_rect(RAT_FUR_CELL, RAT_CELL_SIZE), dest, RAT_CELL_ORIGIN, rotation, premultiply(boid.fur, a))
	k2.draw_texture_fit(tex, atlas_rect(RAT_DETAILS_CELL, RAT_CELL_SIZE), dest, RAT_CELL_ORIGIN, rotation, premultiply(k2.WHITE, a))
}

get_fade :: proc(ctx: ^Context) -> u8 {
	fade_in := 1 - (ctx.time - ctx.start_time) / FADE_DURATION
	fade_out := 1 - (ctx.restart_time - ctx.time) / FADE_DURATION
	return u8(clamp(max(fade_in, fade_out), 0, 1) * 255)
}

draw :: proc(ctx: ^Context) {
	k2.clear(BACKGROUND)
	k2.set_camera(k2.Camera{zoom = k2.get_window_scale()})
	draw_ground()

	alpha := 255 - get_fade(ctx)
	color := k2.color_alpha(k2.GRAY, alpha)
	a := f32(alpha) / 255

	for boid in ctx.boids[:] {
		offsets, count := wrap_offsets(boid.pos)
		for offset in offsets[:count] {
			draw_rat_tail(boid, offset, a)
		}
	}
	k2.set_blend_mode(.Premultiplied_Alpha)
	for boid in ctx.boids[:] {
		offsets, count := wrap_offsets(boid.pos)
		for offset in offsets[:count] {
			draw_rat_body(boid, offset, a)
		}
	}
	k2.set_blend_mode(.Alpha)

	draw_piper(&ctx.piper)
	draw_notes(&ctx.piper)

	current_time := ctx.time - ctx.start_time
	when ODIN_ARCH != .wasm32 {
		k2.draw_text(fmt.tprintf("%d s", int(current_time)), {10, 10}, font_size = 40, color = color)
	}

	k2.present()
}
