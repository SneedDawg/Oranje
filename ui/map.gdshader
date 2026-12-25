shader_type canvas_item;
// Paints the painted terrain with the colours of the chosen map mode and draws the borders.
// Which province shows at a spot comes from map/raised.png: number = grey + 256 * (127 - alpha % 128).
// Where alpha is below 128 there is water or a bank, which takes no colour. The same goes for seas_fine.png and sea tiles.

uniform sampler2D terrain : filter_linear_mipmap;
uniform sampler2D provinces : filter_nearest;
uniform sampler2D colors : filter_nearest;   // Two rows for every 256 numbers. First: colour. Second: owner, looks (see facts), area in two parts.
uniform sampler2D seas : filter_nearest;       // Numbers of the sea tiles.
uniform sampler2D sea_colors : filter_nearest; // First row: colour, and how strongly it covers. Second: selected.
uniform float map_width = 3000.0;            // Map units from side to side.
uniform float pixel = 1.0;                   // Spots of provinces.png under one screen pixel.
uniform float plain = 0.0;                   // 1 when zoomed far out: less terrain, more colour.
uniform float close = 0.0;                   // 1 when close: nations are strong at their borders and thin inside.

const int SEA = 32511;                       // No province, or no sea tile.
const vec2 WAYS[8] = vec2[](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0),
	vec2(0.7, 0.7), vec2(-0.7, 0.7), vec2(0.7, -0.7), vec2(-0.7, -0.7));

int number_in(vec4 dot_there) {
	ivec4 amounts = ivec4(round(dot_there * 255.0));
	return amounts.r + 256 * (127 - amounts.a % 128);
}

ivec2 place_in_list(int number, int row) {
	return ivec2(number % 256, number / 256 * 2 + row);
}

int province_at(vec2 uv) {
	return number_in(textureLod(provinces, uv, 0.0));
}

ivec4 raw(int province) {
	return ivec4(round(texelFetch(colors, place_in_list(province, 1), 0) * 255.0));
}

ivec4 facts(int province) {   // Owner, style, sickness, selected.
	ivec4 all = raw(province);
	return ivec4(all.r, all.g % 8, all.g / 8 % 2, all.g / 16);
}

int area_of(int province) {
	ivec4 all = raw(province);
	return all.b + 256 * all.a;
}

int tile_at(vec2 uv) {
	return number_in(textureLod(seas, uv, 0.0));
}

void fragment() {
	vec3 ground = texture(terrain, UV).rgb;
	vec2 spot = 1.0 / vec2(textureSize(provinces, 0));
	vec2 at = UV / spot;
	int here = province_at(UV);
	COLOR = vec4(ground, 1.0);
	int tile = tile_at(UV);
	if (here == SEA && tile != SEA) {
		vec4 cover = texelFetch(sea_colors, place_in_list(tile, 0), 0);
		bool chosen = texelFetch(sea_colors, place_in_list(tile, 1), 0).r > 0.5;
		float light = dot(ground, vec3(0.3, 0.5, 0.2));
		COLOR.rgb = mix(ground, cover.rgb * (0.35 + 0.85 * light), cover.a);
		float line = 0.0;
		for (int i = 0; i < 8; i++) {
			vec2 uv = UV + WAYS[i] * (chosen ? 1.6 : 0.8) * max(pixel, 0.7) * spot;
			line += (tile_at(uv) != tile && province_at(uv) == SEA) ? 1.0 : 0.0;
		}
		COLOR.rgb = mix(COLOR.rgb, chosen ? vec3(1.0, 0.97, 0.82) : vec3(0.16, 0.33, 0.47), min(1.0, line / 4.0) * (chosen ? 0.9 : 0.35 * (1.0 - plain * 0.5)));
	}
	if (here != SEA) {
		ivec4 me = facts(here);
		float water = textureLod(provinces, UV, 0.0).a < 0.5 ? 1.0 : 0.0;

		// How close the border of the country is: the share of spots around this one that belong to someone else.
		float dots = float(textureSize(provinces, 0).x) / map_width;   // Spots in one map unit.
		float widest = max(mix(9.0, 4.5, close) * dots, 9.0 * pixel);
		float abroad = 0.0;
		float rim = 0.0;
		for (int ring = 1; ring <= 5; ring++) {
			float reach = widest * float(ring) / 5.0;
			for (int i = 0; i < 14; i++) {
				float turn = (float(i) + 0.37 * float(ring)) * 0.4488;
				int other = province_at(UV + vec2(cos(turn), sin(turn)) * reach * spot);
				if (other == SEA || facts(other).r != me.r) {
					abroad += 1.0 / 70.0;
					rim += ring <= 2 ? 1.0 / 28.0 : 0.0;
				}
			}
		}
		float glow = clamp(1.2 * abroad + 0.9 * rim, 0.0, 1.0);

		vec3 paint = texelFetch(colors, place_in_list(here, 0), 0).rgb;
		float light = dot(ground, vec3(0.3, 0.5, 0.2));
		float strength = 0.0;
		float wash = 0.0;
		if (me.g == 1) {          // A native state: stripes and a coloured rim.
			float wave = abs(fract((at.x + at.y) / 28.0) - 0.5) * 2.0;
			float soft = clamp(pixel / 14.0, 0.05, 0.5);
			float stripe = 1.0 - smoothstep(0.34 - soft, 0.34 + soft, wave);
			strength = max(stripe * 0.6, 0.72 * glow) + 0.05;
			wash = 0.45 + 0.3 * plain;
		} else if (me.g == 2) {   // A colonizer: solid.
			strength = mix(0.44, 0.10, close) + 0.24 * plain + mix(0.62, 0.95, close) * glow * (1.0 - 0.6 * plain);
			wash = mix(0.55, 0.0, close);
		} else if (me.g == 3) {   // A map mode that measures something.
			strength = 0.78;
			wash = 0.4;
		}
		vec3 washed = mix(ground, vec3(light * 0.45 + 0.5), wash * (1.0 - water));
		if (me.g == 0) {
			washed = mix(ground, vec3(0.90, 0.88, 0.80), plain * 0.35 * (1.0 - water));
		}
		vec3 result = mix(washed, paint * (0.45 + 0.7 * light), min(strength, 0.92) * (1.0 - water));

		if (me.b == 1) {          // Sickness.
			float wave = abs(fract((at.x - at.y) / 22.0) - 0.5) * 2.0;
			result = mix(result, vec3(0.30, 0.42, 0.08), 0.55 * step(wave, 0.35));
		}

		// Borders keep the same width on screen however close the view is.
		float province_line = 0.0;
		float area_line = 0.0;
		float country_line = 0.0;
		int area = area_of(here);
		float chosen_line = 0.0;
		for (int i = 0; i < 8; i++) {
			for (int step_out = 1; step_out <= 2; step_out++) {
				float reach = float(step_out);
				int near = province_at(UV + WAYS[i] * reach * 0.55 * max(pixel, 0.7) * spot);
				province_line += (near != here && near != SEA) ? 1.0 : 0.0;
				area_line += (near != here && near != SEA && area_of(near) != area) ? 1.0 : 0.0;
				int far = province_at(UV + WAYS[i] * reach * 1.0 * max(pixel, 0.7) * spot);
				country_line += (far != SEA && facts(far).r != me.r) ? 1.0 : 0.0;
				int wide = province_at(UV + WAYS[i] * reach * 1.7 * pixel * spot);
				chosen_line += (me.a == 1 && wide != here) ? 1.0 : 0.0;
			}
		}
		result = mix(result, vec3(0.20, 0.19, 0.20), min(1.0, province_line / 5.0) * mix(0.34, 0.10, plain));
		result = mix(result, vec3(0.20, 0.19, 0.20), min(1.0, area_line / 5.0) * mix(0.42, 0.26, plain));
		result = mix(result, vec3(0.11, 0.09, 0.10), min(1.0, country_line / 5.0) * 0.85);
		result = mix(result, vec3(1.0, 0.97, 0.82), min(1.0, chosen_line / 3.0));
		if (me.a == 1) {
			result += 0.05;
		}
		COLOR.rgb = result;
	}
}
