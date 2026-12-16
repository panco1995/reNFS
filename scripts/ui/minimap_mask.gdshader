shader_type canvas_item;
// Cuts the minimap panel into a circle.
//
// The mask is computed from VERTEX (the canvas item's own pixel position),
// not from UV: UV means different things for different draw calls
// (draw_rect normalises it, draw_polygon does not), while VERTEX is always
// the position inside the control. `center_px` is the middle of the panel
// and has to follow the control's size.

uniform float radius = 106.0;
uniform vec2 center_px = vec2(104.0, 104.0);

varying vec2 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	if (distance(local_pos, center_px) > radius) {
		discard;
	}
}
