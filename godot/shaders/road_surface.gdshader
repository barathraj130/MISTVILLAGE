shader_type spatial;
// Indian city asphalt: the base photo texture plus everything a real road collects — darker, polished wheel tracks
// in each lane, patched repairs, oil drips down the lane centres, red dust drifting in from the edges, large-scale
// colour variation (no visible tiling), and rain that pools in the tracks.
//
// Mesh contract: UV.x * 6 = metres across from the left edge, UV.y * 6 = metres along (road.gd / towns.gd).
// COLOR.r = half-width / 10 (COLOR.r ≥ 0.95 = junction / lot: no lanes, just wear).
// City roads (city_marks on, scripts/city/city_streamer.gd) also carry their paint: COLOR.g = (code + 4·oneway) / 8
// with code 0 none · 1 dashed centre · 2 dashed centre + edge lines · 3 four lanes (double centre, lane dashes,
// edges); UV2.x = the OSM way's length, UV2.y = 1000·round(10·clear_end) + round(10·clear_start): how far the junction
// surface reaches into the way at each end (0 = no junction): paint stops short of it, a zebra is drawn just outside.
// City roads also: narrow ones are older asphalt (lighter, dustier, more patched, the paint faded); COLOR.a < 1 near
// an end where the road goes on as an earth one (city_streamer.gd _transition): the asphalt worn through to dust,
// in patches, the paint gone.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;      // seamless value noise, 0..1
uniform vec3 tint : source_color = vec3(0.62, 0.62, 0.64);
uniform vec3 dust : source_color = vec3(0.55, 0.43, 0.33);
uniform float tile = 1.5;                  // texture repeats per 6 m UV unit (4 m tiles)
uniform float wear = 1.0;                  // 0 new road … 1 well used
uniform float wet = 0.0;
uniform bool city_marks = false;
uniform vec3 paint_col : source_color = vec3(0.86, 0.85, 0.8);
uniform float ao_k = 1.0;                  // the gutters' contact shading (0: off, --noshaderao)

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float n2(vec2 p) {
	return texture(noise_tex, p).r;
}

void fragment() {
	vec2 uv = UV * tile;
	// two rotated samples of the photo texture, blended by large noise: hides the 4 m repeat
	vec2 uv2 = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * uv * 0.71 + vec2(0.37, 0.11);
	float m = smoothstep(0.35, 0.65, n2(wpos.xz / 55.0));
	vec3 base = mix(texture(albedo_tex, uv).rgb, texture(albedo_tex, uv2).rgb, m);
	vec3 nrm = mix(texture(normal_tex, uv).rgb, texture(normal_tex, uv2).rgb, m);
	float rough = mix(texture(rough_tex, uv).r, texture(rough_tex, uv2).r, m);
	vec3 col = base * tint;
	// broad patchy variation (resurfaced stretches, sun-bleached areas)
	float macro = n2(wpos.xz / 140.0);
	col *= mix(0.86, 1.1, macro);

	float half_w = COLOR.r * 10.0;
	bool lanes = COLOR.r < 0.95;
	float shut = COLOR.b > 0.5 ? smoothstep(0.78, 0.92, COLOR.b) : 1.0 - smoothstep(0.1, 0.3, COLOR.b);   // 0 along an edge with more asphalt beyond it
	float across = UV.x * 6.0 - half_w;              // metres from the centreline
	float edge = half_w - abs(across);                // metres to the nearest edge
	float old = city_marks ? 1.0 - smoothstep(3.0, 4.6, half_w) : 0.0;   // a narrow street: older asphalt
	float toearth = city_marks ? 1.0 - COLOR.a : 0.0;                     // near where it becomes an earth road
	col *= 1.0 + 0.1 * old;
	float tracks = 0.0;
	if (lanes) {
		float a = abs(across);
		// lanes 3.5 m wide on big roads (4+ lanes), otherwise each half is one lane
		float lane_w = half_w > 5.5 ? 3.5 : half_w;
		float lane_c = (floor(a / lane_w) + 0.5) * lane_w;
		float d1 = abs(a - (lane_c - 0.78));
		float d2 = abs(a - (lane_c + 0.78));
		tracks = exp(-d1 * d1 / 0.09) + exp(-d2 * d2 / 0.09);
		tracks *= 0.75 + 0.25 * n2(vec2(UV.y * 0.7, across * 0.2));
		// oil drips down the middle of each lane
		float lc = abs(a - lane_c);
		float oil = smoothstep(0.62, 0.8, n2(wpos.xz / 2.3)) * exp(-lc * lc / 0.12);
		col *= 1.0 - 0.32 * oil * wear;
		rough -= 0.25 * oil * wear;
	}
	col *= 1.0 - 0.13 * tracks * wear;                // darker where tyres run
	if (!lanes) col *= 1.0 - 0.07 * wear;             // junctions: as worn as the lanes leading into them
	rough -= 0.12 * tracks * wear;                    // and polished
	// patched repairs: cut rectangles of newer, darker asphalt
	vec2 cell = floor(wpos.xz / vec2(3.1, 2.3));
	float pick = n2(cell * 0.137);
	vec2 inner = fract(wpos.xz / vec2(3.1, 2.3) + 0.13 * vec2(n2(wpos.xz / 0.9), n2(wpos.zx / 0.8)));
	float box = smoothstep(0.1, 0.16, inner.x) * smoothstep(0.9, 0.84, inner.x) * smoothstep(0.14, 0.2, inner.y) * smoothstep(0.86, 0.8, inner.y);
	float patch = step(0.9 - 0.12 * old, pick) * box * wear;
	col = mix(col, col * 0.84, patch);
	rough = mix(rough, rough + 0.08, patch);
	// road paint: worn, faded at way ends, zebra crossings where main roads meet a junction
	if (city_marks && lanes) {
		float g = COLOR.g * 8.0 + 0.01;
		bool oneway = g >= 4.0;
		int code = int(mod(g, 4.0));
		float along = UV.y * 6.0;
		float len = UV2.x;
		float c1 = floor(UV2.y / 1000.0 + 0.0001) / 10.0;
		float c0 = mod(UV2.y, 1000.0) / 10.0;
		float from_end = len - along;
		float a = abs(across);
		float aa = fwidth(across) + 0.01;
		float dash = step(fract(along / 7.5), 0.4);                       // 3 m dash, 4.5 m gap
		float paint = 0.0;
		bool median = COLOR.b > 0.5;                                      // a raised median down the middle
		if (median) {
			paint += 1.0 - smoothstep(0.06, 0.06 + aa, abs(a - 0.85));        // solid line along each side of it
		} else if (code == 1 || code == 2) {
			paint += oneway ? 0.0 : (1.0 - smoothstep(0.06, 0.06 + aa, a)) * dash;
		}
		if (code == 3) {
			paint += (oneway || median) ? 0.0 : 1.0 - smoothstep(0.05, 0.05 + aa, abs(a - 0.13));
			paint += (1.0 - smoothstep(0.06, 0.06 + aa, abs(a - 3.5))) * dash * step(oneway ? 6.2 : 4.5, half_w);   // (a one-way: its outer lanes only if they're wide enough)
		}
		if (oneway && half_w > 3.6) {
			paint += (1.0 - smoothstep(0.06, 0.06 + aa, a)) * dash;
		}
		if (code >= 2) {
			paint += (1.0 - smoothstep(0.07, 0.07 + aa, abs(edge - 0.4))) * shut;
		}
		if (c0 > 0.0) paint *= smoothstep(c0 + 3.9, c0 + 4.6, along);
		if (c1 > 0.0) paint *= smoothstep(c1 + 3.9, c1 + 4.6, from_end);
		if (c0 > 0.0 && c1 > 0.0 && len - c0 - c1 < 21.0) paint = 0.0;    // a few metres between two junctions: no odd bits of line
		// zebra and stop line only where the crossing road is itself a main road: the junction surface reaches
		// 8 m or more into this one (its half width + 2.5 m); side lanes every few metres get neither
		bool big0 = c0 >= 8.0;
		bool big1 = c1 >= 8.0;
		if (code >= 1 && len > 30.0 && (big0 || big1)) {
			float z0 = big0 ? step(c0 + 0.6, along) * step(along, c0 + 3.6) : 0.0;
			float z1 = big1 ? step(c1 + 0.6, from_end) * step(from_end, c1 + 3.6) : 0.0;
			float zb = max(z0, z1) * step(0.5, edge) * (code >= 2 ? 1.0 : 0.0);
			float stop = (big0 ? 1.0 - smoothstep(0.15, 0.15 + aa, abs(along - c0 - 4.2)) : 0.0)
				+ (big1 ? 1.0 - smoothstep(0.15, 0.15 + aa, abs(from_end - c1 - 4.2)) : 0.0);
			paint = max(paint, max(zb * step(0.5, fract(across / 1.1)), stop * step(0.3, edge) * (code >= 2 ? 1.0 : 0.0)));
		}
		paint *= 0.55 + 0.45 * smoothstep(0.2, 0.6, n2(wpos.xz / 1.7)) * (1.0 - 0.4 * tracks);
		paint *= (1.0 - 0.45 * old) * (1.0 - smoothstep(0.1, 0.6, toearth));
		col = mix(col, paint_col, clamp(paint, 0.0, 1.0));
		rough = mix(rough, 0.55, paint);
	}
	// red dust blown in from the verges, thicker in the gutters
	float dust_amt = lanes ? shut * (1.0 - smoothstep(0.0, 0.45, edge)) * (0.35 + 0.35 * n2(wpos.xz / 4.0)) : 0.0;
	dust_amt += 0.06 * smoothstep(0.6, 0.8, n2(wpos.xz / 9.0)) + 0.1 * old;
	col = mix(col, dust * (0.8 + 0.4 * n2(wpos.xz / 1.3)), clamp(dust_amt * wear, 0.0, 0.5));
	// worn through to the earth under it, in ragged patches, the nearer the earth road the more
	float worn = smoothstep(0.3, 0.85, toearth + 0.35 * (n2(wpos.xz / 5.5) - 0.5) + 0.1 * (n2(wpos.xz / 1.1) - 0.5));
	col = mix(col, vec3(0.42, 0.31, 0.23) * (0.88 + 0.24 * n2(wpos.xz / 0.9)), worn * 0.6);
	dust_amt = max(dust_amt, worn);
	rough = mix(rough, 0.97, worn);
	rough = mix(rough, 1.0, dust_amt * 0.6);
	// rain: darker, glossy, water collects in the wheel tracks first
	float pool = wet * clamp(0.4 + tracks * 0.8 + (1.0 - dust_amt) * 0.2, 0.0, 1.0);
	col *= mix(1.0, 0.5, wet);
	rough = mix(rough, 0.08, pool);
	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	NORMAL_MAP = mix(nrm, vec3(0.5, 0.5, 1.0), pool * 0.85);
	SPECULAR = mix(0.4, 0.7, wet);
	// the gutters: the last half metre by each kerb gets less of the sky (the kerb and the footpath beside it)
	if (COLOR.r < 0.95) {
		float across_m = UV.x * 6.0;
		float width_m = COLOR.r * 20.0;
		float to_kerb = min(across_m, width_m - across_m);
		AO = mix(1.0, mix(0.62, 1.0, smoothstep(0.0, 0.7, to_kerb)), ao_k);
		AO_LIGHT_AFFECT = 0.0;
	}
}
