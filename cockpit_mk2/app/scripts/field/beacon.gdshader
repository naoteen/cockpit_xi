shader_type spatial;
render_mode unshaded, fog_disabled, blend_add, cull_disabled, depth_draw_never;
uniform float power;
varying float flash;

void vertex() {
    // Retain a small luminous core even when the actual fitting is sub-pixel.
    float d = length(MODEL_MATRIX[3].xyz - CAMERA_POSITION_WORLD);
    float radius = clamp(0.9 + d*0.015, 1.0, 8.0);
    vec4 center = VIEW_MATRIX * MODEL_MATRIX[3];
    center.z += min(0.31, d*0.015);
    POSITION = PROJECTION_MATRIX * (center + vec4(VERTEX.xy*radius,0.0,0.0));
    flash = (COLOR.b<0.10 ? smoothstep(0.61,0.97,sin(TIME*3.8)) : 1.0) * (1.0-smoothstep(320.0,820.0,d));
}

void fragment() {
    vec2 p = UV*2.0-1.0;
    float r = dot(p,p);
    float halo = 0.32*exp(-r*6.6) + 0.82*exp(-r*53.0) + 2.1*exp(-r*242.0);
    ALBEDO = COLOR.rgb;
    ALPHA = clamp(halo*power*flash,0.0,1.0);
}
