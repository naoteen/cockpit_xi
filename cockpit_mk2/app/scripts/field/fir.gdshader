shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D foliage : filter_linear_mipmap, repeat_disable;

void vertex() {
    float dist = length(MODEL_MATRIX[3].xyz-CAMERA_POSITION_WORLD);
    VERTEX *= 1.0-smoothstep(670.0,833.0,dist);
    // Round each crossed crown instead of lighting individual flat cards.
    NORMAL = normalize(vec3(VERTEX.x,0.39,VERTEX.z));
}
void fragment() {
    vec4 leaf = texture(foliage,UV);
    ALPHA = leaf.a;
    ALPHA_SCISSOR_THRESHOLD = 0.36;
    ALBEDO = (0.33+leaf.g*0.98)*COLOR.rgb*(1.04-UV.y*0.38);
    ROUGHNESS = 1.0;
}
