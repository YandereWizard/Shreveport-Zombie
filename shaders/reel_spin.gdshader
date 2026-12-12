shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform float spin = 0.0;
uniform float offset = 0.0;

void fragment() {
	vec2 uv = UV;
	uv.y = fract(uv.y + offset * spin);
	vec4 col = texture(TEXTURE, uv);
	col.rgb *= mix(vec3(1.0), vec3(1.05, 0.98, 0.82), spin * 0.35);
	COLOR = col;
}
