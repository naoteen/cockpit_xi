shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
uniform float elapsed;
void vertex() {
    vec3 v = INSTANCE_CUSTOM.xyz;
    float life = INSTANCE_CUSTOM.w;
    float t = min(elapsed,life);
    vec3 g = vec3(0.,-9.81,0.);
    vec3 center = MODEL_MATRIX[3].xyz + v*t + 0.5*g*t*t;
    vec3 velocity = v+g*t;
    vec3 right = normalize(cross(velocity,INV_VIEW_MATRIX[3].xyz-center));
    vec3 world = center+velocity*VERTEX.y*min(t,.021)+right*VERTEX.x*(.027+life*.056);
    POSITION = PROJECTION_MATRIX*VIEW_MATRIX*vec4(world,1.0);
    COLOR = vec4(mix(vec3(1.,.96,.48),vec3(1.,.13,.005),t/life),1.-smoothstep(life*.56,life,t));
}
void fragment(){
    ALBEDO = COLOR.rgb*1.75;
    ALPHA = COLOR.a*(1.-abs(UV.x*2.-1.));
}
