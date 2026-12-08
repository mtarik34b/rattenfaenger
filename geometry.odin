package simulation

import "core:math/linalg"

diff_dir :: proc "contextless" (pi, pj: Vec2) -> Vec2 {
	d: Vec2
	d.x = linalg.mod(pi.x - pj.x + W / 2, W) - W / 2
	d.y = linalg.mod(pi.y - pj.y + H / 2, H) - H / 2
	return d
}
