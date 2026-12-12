shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform float flow_speed = 0.028;
uniform float ripple_amp = 0.0035;
uniform float shimmer = 0.10;
uniform float flow_offset = 0.0;
uniform float use_silhouette = 1.0;
uniform float reflect_strength = 0.16;
/// Tight UV band (x0, y0, x1, y1) for the open water. Alpha is zeroed
/// outside so the shader cannot crawl onto the bridge, skyline, railing,
/// SUV, moss, or porte-cochère even if the texture has leftover pixels.
uniform vec4 river_uv = vec4(0.031, 0.372, 0.547, 0.439);

void fragment() {
	vec2 uv = UV;
	float inside = smoothstep(river_uv.x, river_uv.x + 0.004, uv.x)
		* (1.0 - smoothstep(river_uv.z - 0.004, river_uv.z, uv.x))
		* smoothstep(river_uv.y, river_uv.y + 0.006, uv.y)
		* (1.0 - smoothstep(river_uv.w - 0.006, river_uv.w, uv.y));
	float t = TIME + flow_offset;
	vec2 flow = uv;
	flow.x = uv.x + t * flow_speed;
	// Stay inside the water band horizontally so wrap cannot sample the casino.
	flow.x = mix(uv.x, river_uv.x + fract((flow.x - river_uv.x) / max(river_uv.z - river_uv.x, 0.001)) * (river_uv.z - river_uv.x), step(0.01, inside));
	flow.y += sin(UV.x * 14.0 + t * 0.95) * ripple_amp;
	flow.y += cos(UV.x * 6.5 - t * 0.55) * ripple_amp * 0.45;
	flow.y = clamp(flow.y, river_uv.y + 0.002, river_uv.w - 0.002);
	vec4 col = texture(TEXTURE, flow);
	vec4 base = texture(TEXTURE, uv);
	if (col.a < 0.18) {
		col.rgb = base.rgb;
	}
	if (use_silhouette > 0.5) {
		col.a = base.a * inside;
	} else {
		col.a = max(col.a, base.a) * inside;
		if (col.a < 0.02) {
			col.a = 0.0;
		}
	}
	// Moonlight shimmer — cool silver, not a hard sparkle field.
	float spark = shimmer * sin(UV.x * 22.0 - t * 1.35 + UV.y * 9.0);
	col.rgb += vec3(spark * 0.22, spark * 0.38, spark * 0.62) * col.a;
	// Warm globe-lamp streaks drifting with the current.
	float band = smoothstep(river_uv.y, river_uv.y + 0.04, UV.y) * (1.0 - smoothstep(river_uv.w - 0.05, river_uv.w, UV.y));
	float streak = pow(0.5 + 0.5 * sin(UV.x * 32.0 - t * 1.15), 10.0);
	col.rgb += vec3(0.62, 0.42, 0.18) * streak * reflect_strength * band * col.a;
	COLOR = col;
}
