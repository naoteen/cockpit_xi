shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, fog_disabled, depth_draw_never;
uniform vec3 tint;
uniform float power;
uniform float ring;
void vertex() {
    vec4 origin = VIEW_MATRIX*vec4(MODEL_MATRIX[3].xyz,1.);
    vec2 scale2 = vec2(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz));
    POSITION = PROJECTION_MATRIX*(origin+vec4(VERTEX.xy*scale2,0.,0.));
}
void fragment() {
    vec2 p = UV*2.-1.;
    float r = length(p);
    float halo = 0.34*exp(-r*r*5.) + 1.4*exp(-r*r*24.) + exp(-r*r*80.);
    float rim = smoothstep(0.76,0.9,r)*(1.-smoothstep(.9,.94,r));
    ALBEDO = tint*power*mix(halo,rim,ring);
    ALPHA = 1.-smoothstep(.97,1.0,r);
}
