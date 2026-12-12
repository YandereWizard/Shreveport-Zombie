shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform float flow_speed = 0.045;
uniform float ripple_amp = 0.006;
uniform float shimmer = 0.14;
uniform float flow_offset = 0.0;
uniform float use_silhouette = 0.0;
uniform float reflect_strength = 0.22;

void fragment() {
	vec2 uv = UV;
	float t = TIME + flow_offset;
	vec2 flow = uv;
	flow.x = fract(uv.x + t * flow_speed);
	flow.y += sin(UV.x * 18.0 + t * 1.35) * ripple_amp;
	flow.y += cos(UV.x * 7.5 - t * 0.75) * ripple_amp * 0.5;
	flow.y = clamp(flow.y, 0.002, 0.998);
	vec4 col = texture(TEXTURE, flow);
	vec4 base = texture(TEXTURE, uv);
	if (col.a < 0.18) {
		col.rgb = base.rgb;
	}
	if (use_silhouette > 0.5) {
		col.a = base.a;
	} else {
		col.a = max(col.a, base.a);
		if (col.a < 0.02) {
			col.a = 1.0;
			col.rgb = base.rgb;
		}
	}
	float spark = shimmer * sin(UV.x * 28.0 - t * 2.1 + UV.y * 11.0);
	col.rgb += vec3(spark * 0.28, spark * 0.48, spark * 0.72) * col.a;
	// Night lamp reflections — warm gold streaks drifting with the current.
	float band = smoothstep(0.18, 0.55, UV.y) * (1.0 - smoothstep(0.62, 0.92, UV.y));
	float streak = pow(0.5 + 0.5 * sin(UV.x * 40.0 - t * 1.6), 8.0);
	col.rgb += vec3(0.55, 0.38, 0.16) * streak * reflect_strength * band * col.a;
	COLOR = col;
}
