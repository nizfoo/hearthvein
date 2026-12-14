extends RefCounted
## Optional painted art. Any file at res://art/<name>.png replaces the coded drawing for that thing;
## anything missing keeps its coded look. See the art guide for names and sizes.

static var _cache := {}

static func tex(name: String) -> Texture2D:
	if _cache.has(name):
		return _cache[name]
	var p := "res://art/%s.png" % name
	var t: Texture2D = load(p) if ResourceLoader.exists(p) else null
	_cache[name] = t
	return t

## Rune glyphs: straight strokes at 0/45/90 degrees on a 3x3 grid, always hung from a vertical spine.
## Returns segments in a unit cell (-1..1) as pairs of points.
static func glyphs(count: int, seed_v: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var pts := []
	for y in [-1, 0, 1]:
		for x in [-1, 0, 1]:
			pts.append(Vector2(x, y))
	var out := []
	for i in count:
		var segs := PackedVector2Array([Vector2(0, -1), Vector2(0, 1)])
		var n := rng.randi_range(1, 3)
		var tries := 0
		while n > 0 and tries < 30:
			tries += 1
			var a: Vector2 = pts[rng.randi() % 9]
			var b: Vector2 = pts[rng.randi() % 9]
			var d := b - a
			if a == b or absf(d.x) > 1 or absf(d.y) > 1 or (a.x == 0 and b.x == 0):
				continue
			segs.append(a)
			segs.append(b)
			n -= 1
		out.append(segs)
	return out

## A ring of glyphs baked into ring-local segments, ready for draw_multiline under a rotating transform.
static func rune_ring(radius: float, count: int, size: float, seed_v: int) -> PackedVector2Array:
	var gl := glyphs(count, seed_v)
	var out := PackedVector2Array()
	for i in count:
		var a := i * TAU / count
		var c := Vector2.from_angle(a) * radius
		var tan := Vector2.from_angle(a + PI / 2)
		var rad := Vector2.from_angle(a)
		var segs: PackedVector2Array = gl[i]
		for p in segs:
			out.append(c + (tan * p.x * 0.6 - rad * p.y) * size)
	return out
