package simulation

import    "core:math"
import    "core:math/linalg"
import k2 "karl2d"

MAX_SPEED :: 70
MAX_FORCE :: 400
MASS :: 1.0

RADIUS_SEP :: f32(18)
RADIUS_ALN :: f32(25)
RADIUS_COH :: f32(40)
HFOV_SEP :: f32(150)
HFOV_ALN :: f32(110)
HFOV_COH :: f32(150)
WEIGHT_SEP :: f32(300)
WEIGHT_ALN :: f32(200)
WEIGHT_COH :: f32(150)

PROCESSION_RADIUS_SEP :: f32(16)
PROCESSION_RADIUS_ALN :: f32(25)
PROCESSION_RADIUS_COH :: f32(40)
PROCESSION_HFOV_SEP   :: f32(75)
PROCESSION_HFOV_ALN   :: f32(45)
PROCESSION_HFOV_COH   :: f32(15)
PROCESSION_WEIGHT_SEP :: f32(250)
PROCESSION_WEIGHT_ALN :: f32(250)
PROCESSION_WEIGHT_COH :: f32(300)

Boid :: struct {
	pos:         Vec2,
	vel:         Vec2,
	tail:        [TAIL_SEGMENTS]Vec2,
	fur:         k2.Color,
	gait_phase:  f32,
	tail_phase:  f32,
	facing:      Vec2,
	panic_angle: f32,
	panic_phase: f32,
}

Perception :: enum {
	Separation,
	Alignment,
	Cohesion,
}

Perception_Area :: struct {
	radius:   f32,
	half_fov: f32,
	weight:   f32,
}

Neighbor_Grid :: struct {
	cols:   int,
	rows:   int,
	cell_w: f32,
	cell_h: f32,
	start:  []int,
	items:  []int,
	pos:    []Vec2,
	vel:    []Vec2,
}

grid_cell_xy :: proc "contextless" (grid: ^Neighbor_Grid, pos: Vec2) -> (cx, cy: int) {
	cx = min(int(pos.x / grid.cell_w), grid.cols - 1)
	cy = min(int(pos.y / grid.cell_h), grid.rows - 1)
	return
}

build_neighbor_grid :: proc(
	boids: []Boid,
	perceptions: [Perception]Perception_Area,
	allocator := context.temp_allocator,
) -> (grid: Neighbor_Grid) {
	radius := max(perceptions[.Separation].radius, perceptions[.Alignment].radius, perceptions[.Cohesion].radius)
	grid.cols = max(int(W / radius), 1)
	grid.rows = max(int(H / radius), 1)
	grid.cell_w = W / f32(grid.cols)
	grid.cell_h = H / f32(grid.rows)

	cell_count := grid.cols * grid.rows
	grid.start = make([]int, cell_count + 1, allocator)
	grid.items = make([]int, len(boids), allocator)
	grid.pos = make([]Vec2, len(boids), allocator)
	grid.vel = make([]Vec2, len(boids), allocator)
	cells := make([]int, len(boids), allocator)

	for boid, i in boids {
		pos := Vec2{linalg.mod(boid.pos.x, W), linalg.mod(boid.pos.y, H)}
		cx, cy := grid_cell_xy(&grid, pos)
		grid.pos[i] = pos
		grid.vel[i] = boid.vel
		cells[i] = cy * grid.cols + cx
		grid.start[cells[i] + 1] += 1
	}

	for c in 0..<cell_count {
		grid.start[c + 1] += grid.start[c]
	}

	fill := make([]int, cell_count, allocator)
	copy(fill, grid.start[:cell_count])
	for cell, i in cells {
		grid.items[fill[cell]] = i
		fill[cell] += 1
	}
	return
}

get_drives :: proc "contextless" (ctx: ^Context, grid: ^Neighbor_Grid, index: int) -> (sep, aln, coh: Vec2, coh_count: int) {
	self_pos := grid.pos[index]
	self_vel := grid.vel[index]
	speed := linalg.length(self_vel)

	radius2: [Perception]f32
	cos_fov: [Perception]f32
	max_radius2: f32
	for area, kind in ctx.perceptions {
		radius2[kind] = area.radius * area.radius
		cos_fov[kind] = math.cos(area.half_fov)
		max_radius2 = max(max_radius2, radius2[kind])
	}

	sep_sum, vel_sum, pos_sum: Vec2
	aln_count: int

	cx, cy := grid_cell_xy(grid, self_pos)
	for dy in -1..=1 {
		y := cy + dy
		offset: Vec2
		if y < 0 {
			y += grid.rows
			offset.y = -H
		} else if y >= grid.rows {
			y -= grid.rows
			offset.y = H
		}

		for dx in -1..=1 {
			x := cx + dx
			offset.x = 0
			if x < 0 {
				x += grid.cols
				offset.x = -W
			} else if x >= grid.cols {
				x -= grid.cols
				offset.x = W
			}

			cell := y * grid.cols + x
			for k in grid.start[cell]..<grid.start[cell + 1] {
				j := grid.items[k]
				if j == index { continue }

				d := grid.pos[j] + offset - self_pos
				dist2 := linalg.length2(d)
				if dist2 > max_radius2 { continue }

				cos_angle: f32 = 1
				denom := speed * math.sqrt(dist2)
				if denom != 0 {
					cos_angle = linalg.dot(self_vel, d) / denom
				}

				if dist2 <= radius2[.Separation] && cos_angle > cos_fov[.Separation] && dist2 > math.F32_EPSILON {
					sep_sum -= d / dist2
				}
				if dist2 <= radius2[.Alignment] && cos_angle > cos_fov[.Alignment] {
					vel_sum += grid.vel[j]
					aln_count += 1
				}
				if dist2 <= radius2[.Cohesion] && cos_angle > cos_fov[.Cohesion] {
					pos_sum += d
					coh_count += 1
				}
			}
		}
	}

	sep = linalg.normalize0(sep_sum)
	if aln_count > 0 {
		// contrary to the reference paper, using '+' instead of '-'
		aln = linalg.normalize0(vel_sum / f32(aln_count) + self_vel)
	}
	if coh_count > 0 {
		coh = linalg.normalize0(pos_sum / f32(coh_count))
	}
	return
}

get_acceleration :: proc(ctx: ^Context, grid: ^Neighbor_Grid, index: int) -> Vec2 {
	boid := &ctx.boids[index]

	sep, aln, coh, coh_count := get_drives(ctx, grid, index)

	// Weighted Sum Action Selection
	net_force: Vec2
	net_force += ctx.perceptions[.Separation].weight * sep
	net_force += ctx.perceptions[.Alignment].weight * aln
	net_force += ctx.perceptions[.Cohesion].weight * coh
	net_force += get_piper_force(ctx, boid, coh_count > 0)

	acc := linalg.clamp_length(net_force, MAX_FORCE * (1 + alarm_level(ctx, boid))) / MASS
	return acc
}

get_velocity :: proc "contextless" (ctx: ^Context, boid: ^Boid, acc: Vec2) -> Vec2 {
	vel := boid.vel + acc * ctx.dt
	boost := max(PANIC_SPEED_BOOST * alarm_level(ctx, boid), LURE_SPEED_BOOST * ctx.lure)
	return linalg.clamp_length(vel, MAX_SPEED * (1 + boost))
}

get_position :: proc "contextless" (ctx: ^Context, boid: ^Boid, vel: Vec2) -> Vec2 {
	pos := boid.pos + vel * ctx.dt
	pos.x = linalg.mod(pos.x, f32(W))
	pos.y = linalg.mod(pos.y, f32(H))
	return pos
}

update_boid :: proc(ctx: ^Context, grid: ^Neighbor_Grid, index: int) {
	boid := &ctx.boids[index]
	acc := get_acceleration(ctx, grid, index)
	vel := get_velocity(ctx, boid, acc)
	pos := get_position(ctx, boid, vel)

	boid.vel = vel
	boid.pos = pos
}