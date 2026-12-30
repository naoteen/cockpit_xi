shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, depth_test_disabled, cull_disabled;

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float cockpit_depth = 1.92;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(scene_depth, SCREEN_UV).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
	#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
	#endif
	vec4 view_position = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	if (depth > 0.0001 && -view_position.z / view_position.w < cockpit_depth) {
		discard;
	}
	vec3 source = texture(scene_color, SCREEN_UV).rgb;
	float luminance = dot(source, vec3(0.2126, 0.7152, 0.0722));
	float white_hot = smoothstep(0.68, 0.97, luminance);
	float gray = mix(0.12 + luminance * 0.63, 0.99, white_hot);
	ALBEDO = vec3(gray);
	ALPHA = 1.0;
}
