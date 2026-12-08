package simulation

import    "core:math"
import    "core:math/linalg"
import k2 "karl2d"

Col :: [3]f32

GROUND_SEED         :: u32(1284)
GROUND_RESIZE_DELAY :: 0.25

SEED_BASE  :: GROUND_SEED + 1
SEED_GREEN :: GROUND_SEED + 2
SEED_BROWN :: GROUND_SEED + 3
SEED_WASH  :: GROUND_SEED + 4
SEED_GRAIN :: GROUND_SEED + 5

OCHRE :: Col{204, 178, 108}
CREAM :: Col{228, 214, 162}
OLIVE :: Col{150, 152,  78}
UMBER :: Col{152, 114,  68}
GRASS :: Col{ 98, 100,  46}
INK   :: Col{ 58,  44,  28}

Ground :: struct {
	tex:     k2.Texture,
	w:       int,
	h:       int,
	seen_w:  int,
	seen_h:  int,
	seen_at: f64,
	col:     []Col,
	rng:     u32,
}
ground: Ground

hash2 :: proc "contextless" (x, y: i32, seed: u32) -> f32 {
	h := u32(x) * 0x8da6b343 ~ u32(y) * 0xd8163841 ~ seed * 0xcb1ab31f
	h = (h ~ (h >> 15)) * 0x2c1b3c6d
	h = (h ~ (h >> 12)) * 0x297a2d39
	h ~= h >> 15
	return f32(h) / f32(max(u32))
}

value_noise :: proc "contextless" (p: Vec2, seed: u32) -> f32 {
	i := linalg.floor(p)
	f := p - i
	u := f * f * (3 - 2 * f)
	ix, iy := i32(i.x), i32(i.y)
	a := hash2(ix, iy, seed)
	b := hash2(ix + 1, iy, seed)
	c := hash2(ix, iy + 1, seed)
	d := hash2(ix + 1, iy + 1, seed)
	return math.lerp(math.lerp(a, b, u.x), math.lerp(c, d, u.x), u.y)
}

fbm :: proc "contextless" (p: Vec2, seed: u32) -> f32 {
	sum, amp, norm: f32 = 0, 0.5, 0
	q := p
	for o in 0..<4 {
		sum += amp * value_noise(q, seed + u32(o) * 101)
		norm += amp
		amp *= 0.5
		q *= 2.03
	}
	return sum / norm
}

rnd :: proc "contextless" () -> f32 {
	ground.rng ~= ground.rng << 13
	ground.rng ~= ground.rng >> 17
	ground.rng ~= ground.rng << 5
	return f32(ground.rng) / f32(max(u32))
}

rnd_range :: proc "contextless" (lo, hi: f32) -> f32 {
	return lo + (hi - lo) * rnd()
}

mix :: proc "contextless" (a, b: Col, t: f32) -> Col {
	return a + (b - a) * t
}

dist_to_segment :: proc "contextless" (p, a, b: Vec2) -> f32 {
	ab := b - a
	t := clamp(linalg.dot(p - a, ab) / max(linalg.dot(ab, ab), 1e-6), 0, 1)
	return linalg.length(p - (a + ab * t))
}

put :: proc "contextless" (x, y: int, c: Col, a: f32) {
	if x < 0 || y < 0 || x >= ground.w || y >= ground.h {
		return
	}
	i := y * ground.w + x
	ground.col[i] = mix(ground.col[i], c, a)
}

pixel_box :: proc "contextless" (c: Vec2, r: f32) -> (x0, y0, x1, y1: int) {
	x0 = max(int(math.floor(c.x - r - 1)), 0)
	y0 = max(int(math.floor(c.y - r - 1)), 0)
	x1 = min(int(math.ceil(c.x + r + 1)), ground.w - 1)
	y1 = min(int(math.ceil(c.y + r + 1)), ground.h - 1)
	return
}

stroke :: proc "contextless" (p0, p1: Vec2, width: f32, col: Col, a: f32) {
	c := (p0 + p1) / 2
	x0, y0, x1, y1 := pixel_box(c, linalg.length(p1 - p0) / 2 + width)
	for y in y0..=y1 {
		for x in x0..=x1 {
			d := dist_to_segment(Vec2{f32(x) + 0.5, f32(y) + 0.5}, p0, p1)
			cov := clamp(width / 2 - d + 0.5, 0, 1)
			if cov > 0 {
				put(x, y, col, a * cov)
			}
		}
	}
}

paint_ground_base :: proc "contextless" () {
	for y in 0..<ground.h {
		for x in 0..<ground.w {
			p := Vec2{f32(x) + 0.5, f32(y) + 0.5}

			c := mix(OCHRE, CREAM, math.smoothstep(f32(0.38), 0.62, fbm(p / 150, SEED_BASE)))
			c = mix(c, OLIVE, 0.6 * math.smoothstep(f32(0.48), 0.62, fbm(p / 95, SEED_GREEN)))
			c = mix(c, UMBER, 0.35 * math.smoothstep(f32(0.52), 0.66, fbm(p / 70, SEED_BROWN)))
			wash := fbm(p / 40, SEED_WASH)
			c *= 1 - 0.08 * (1 - math.smoothstep(f32(0), 0.025, abs(wash - 0.5)))

			c *= 0.95 + 0.07 * hash2(i32(x), i32(y), SEED_GRAIN)
			ground.col[y * ground.w + x] = c
		}
	}
}

paint_tuft :: proc "contextless" (p: Vec2) {
	col := mix(GRASS, INK, rnd() * 0.5)
	n := 3 + int(rnd() * 3)
	for _ in 0..<n {
		ang := -math.PI / 2 + rnd_range(-0.6, 0.6)
		l := rnd_range(2.5, 5)
		base := p + {rnd_range(-2, 2), 0}
		stroke(base, base + Vec2{math.cos(ang), math.sin(ang)} * l, 0.7, col, 0.55)
	}
}

paint_ground_details :: proc "contextless" () {
	w := f32(ground.w)
	h := f32(ground.h)
	tufts := int(w * h / 700)
	for _ in 0..<tufts {
		paint_tuft({rnd() * w, rnd() * h})
	}
}

generate_ground :: proc(w, h: int) {
	if ground.tex != k2.TEXTURE_NONE {
		k2.destroy_texture(ground.tex)
	}

	ground.w = w
	ground.h = h
	ground.rng = GROUND_SEED
	ground.col = make([]Col, w * h)
	defer {
		delete(ground.col)
		ground.col = nil
	}

	paint_ground_base()
	paint_ground_details()

	px := make([]u8, w * h * 4)
	defer delete(px)
	for c, i in ground.col {
		px[i * 4 + 0] = u8(clamp(c.r, 0, 255))
		px[i * 4 + 1] = u8(clamp(c.g, 0, 255))
		px[i * 4 + 2] = u8(clamp(c.b, 0, 255))
		px[i * 4 + 3] = 255
	}
	ground.tex = k2.load_texture_from_bytes_raw(px, w, h, .RGBA_8_Norm)
}

update_ground :: proc(time: f64) {
	w := int(math.ceil(W))
	h := int(math.ceil(H))
	if w != ground.seen_w || h != ground.seen_h {
		ground.seen_w = w
		ground.seen_h = h
		ground.seen_at = time
	}
	resized := w != ground.w || h != ground.h
	if ground.tex == k2.TEXTURE_NONE || (resized && time - ground.seen_at >= GROUND_RESIZE_DELAY) {
		generate_ground(w, h)
	}
}

draw_ground :: proc() {
	if ground.tex == k2.TEXTURE_NONE {
		return
	}
	src := k2.Rect{0, 0, f32(ground.w), f32(ground.h)}
	k2.draw_texture_fit(ground.tex, src, {0, 0, W, H})
}

destroy_ground :: proc() {
	if ground.tex != k2.TEXTURE_NONE {
		k2.destroy_texture(ground.tex)
	}
}
