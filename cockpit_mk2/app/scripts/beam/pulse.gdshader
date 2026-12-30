shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, blend_mix;
uniform float progress;
uniform bool inside;
uniform bool hostile = false;
uniform float shoot_distance;
void fragment() {
    float d = abs(UV.x*2.0-1.0);
    float edge = (1.0-smoothstep(0.68,1.,progress));
    float r = d/max(0.001,edge);
    float energy = exp(-r*4.8) + exp(-r*r*13.0)*0.43;
    float core = 1.0-smoothstep(0.175,0.21,r);
    float mist = 1.0-smoothstep(0.19,0.47,r);
    ALBEDO = mix(vec3(0.016,0.93,0.69),vec3(0.26,1.,0.80),mist);
    if (hostile) { ALBEDO = mix(vec3(1.,0.07,0.03),vec3(1.,0.3,0.07),mist); }
    ALBEDO = mix(ALBEDO,vec3(1.0),core);
    float meters = (1.0-UV.y)*shoot_distance;
    ALPHA = min(1.0,energy+core+0.19*mist)*edge;
    if (inside) { ALPHA *= hostile ? 0.78 : 0.81*smoothstep(0.0,1.05,meters); }
}
