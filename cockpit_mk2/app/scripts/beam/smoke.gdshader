shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform float age;
uniform float seed;
uniform float heat;
void vertex(){
    vec4 origin = VIEW_MATRIX*vec4(MODEL_MATRIX[3].xyz,1.);
    POSITION = PROJECTION_MATRIX*(origin+vec4(VERTEX.xy*length(MODEL_MATRIX[0].xyz),0.,0.));
}
void fragment(){
    vec2 uv = UV - 0.5;
    float n = texture(noise_map,uv*.39 + vec2(seed,age*.13)).r;
    n += texture(noise_map,uv*1.19-vec2(age*0.1,seed)).r*0.4;
    float radius = length(uv)*2.+(n-.7)*.48;
    float billow = smoothstep(0.15,0.98,n)*0.73+0.33;
    float fire = heat*(1.0-smoothstep(0.04,0.50,age))*(1.43-n*.62-radius*.33);
    vec3 soot = mix(vec3(.045,.049,.071),vec3(.28,.27,.29),n*0.77);
    vec3 hot = mix(vec3(.85,.095,.009),vec3(1.,.76,.095),smoothstep(0.32,.8,fire));
    hot = mix(hot,vec3(1.,.98,.73),smoothstep(.69,1.1,fire));
    ALBEDO = mix(soot,hot,smoothstep(.045,.42,fire));
    ALPHA = (1.-smoothstep(.52,.97,radius))*billow*(1.-smoothstep(.4,1.,age));
}
