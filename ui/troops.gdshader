shader_type canvas_item;
// The pictures in map/troops.png have shades of magenta wherever a nation's colour belongs. This puts the colour in.

varying vec4 nation;

void vertex() {
	nation = COLOR;
}

void fragment() {
	vec4 dot = texture(TEXTURE, UV);
	float dyed = clamp(min(dot.r, dot.b) - dot.g, 0.0, 1.0);
	COLOR = vec4(dot.rgb - vec3(dyed, 0.0, dyed) + dyed * nation.rgb, dot.a * nation.a);
}
