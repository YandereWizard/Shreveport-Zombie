shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform float flow_speed = 0.07;
uniform float ripple_amp = 0.012;
uniform float shimmer = 0.10;
uniform float flow_offset = 0.0;

void fragment() {
	vec2 uv = UV;
	float t = TIME + flow_offset;
	// Horizontal wrap only — keep the river-bank fade on Y so hedge lamps stay put.
	uv.x = fract(uv.x + t * flow_speed);
	uv.y += sin(UV.x * 22.0 + t * 1.7) * ripple_amp;
	uv.y += cos(UV.x * 9.0 - t * 0.9) * ripple_amp * 0.45;
	uv.y = clamp(uv.y, 0.002, 0.998);
	vec4 col = texture(TEXTURE, uv);
	float spark = shimmer * sin(UV.x * 36.0 - t * 2.8 + UV.y * 14.0);
	col.rgb += vec3(spark * 0.35, spark * 0.55, spark * 0.85);
	COLOR = col;
}
