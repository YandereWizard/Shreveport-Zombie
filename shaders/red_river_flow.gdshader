shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform float flow_speed = 0.07;
uniform float ripple_amp = 0.012;
uniform float shimmer = 0.10;
uniform float flow_offset = 0.0;

void fragment() {
	vec2 uv = UV;
	float t = TIME + flow_offset;
	// Scroll color only. Alpha stays locked to the painted water silhouette
	// so the overlay tracks the promenade's top/bottom river strips.
	vec2 flow = uv;
	flow.x = fract(uv.x + t * flow_speed);
	flow.y += sin(UV.x * 22.0 + t * 1.7) * ripple_amp;
	flow.y += cos(UV.x * 9.0 - t * 0.9) * ripple_amp * 0.45;
	flow.y = clamp(flow.y, 0.002, 0.998);
	vec4 col = texture(TEXTURE, flow);
	vec4 base = texture(TEXTURE, uv);
	// Wrapped/rippled UVs that land on the promenade or building are
	// transparent — keep the original water color instead of pulling
	// stone, brass, or marquee texels into the river.
	if (col.a < 0.18) {
		col.rgb = base.rgb;
	}
	col.a = base.a;
	float spark = shimmer * sin(UV.x * 36.0 - t * 2.8 + UV.y * 14.0);
	col.rgb += vec3(spark * 0.35, spark * 0.55, spark * 0.85) * col.a;
	COLOR = col;
}
