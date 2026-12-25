shader_type canvas_item;
// Lights up the province under the pointer. Numbers are read as in map.gdshader.

uniform sampler2D provinces : filter_nearest;
uniform int hovered = -1;
uniform float pixel = 1.0;   // Spots of the picture under one screen pixel.

int province_at(vec2 uv) {
	ivec4 amounts = ivec4(round(textureLod(provinces, uv, 0.0) * 255.0));
	return amounts.r + 256 * (127 - amounts.a % 128);
}

void fragment() {
	COLOR = vec4(0.0);
	if (province_at(UV) == hovered) {
		vec2 spot = 1.0 / vec2(textureSize(provinces, 0));
		float rim = 0.0;
		for (int i = 0; i < 8; i++) {
			float turn = float(i) * 0.7854;
			rim += province_at(UV + vec2(cos(turn), sin(turn)) * 2.0 * max(pixel, 0.7) * spot) != hovered ? 0.25 : 0.0;
		}
		COLOR = vec4(1.0, 0.97, 0.85, 0.13 + 0.6 * min(rim, 1.0));
	}
}
