shader_type sky;

uniform sampler2D weather : filter_linear_mipmap, repeat_enable;
uniform vec3 sunlight;
uniform vec3 zenith;
uniform vec3 horizon;
uniform vec3 cloud_dark;
uniform vec3 cloud_light;
uniform vec3 sun_tint;

void sky() {
    vec3 d = EYEDIR;
    float height = max(d.y,0.0);
    float proximity = max(dot(sunlight,d),0.0);
    float air = pow(height,0.47);
    vec3 base = mix(horizon,zenith,clamp(air*1.22,0.0,1.0));
    base += sun_tint*(0.27*pow(proximity,8.0)+0.56*pow(proximity,180.0));
    base += sun_tint*2.2*smoothstep(0.99989,0.99995,proximity);
    vec2 uv = d.xz/(height+0.068)*vec2(0.073,0.097)+vec2(0.43,0.57);
    float pattern = texture(weather,uv).r;
    float detail = texture(weather,uv*3.64+0.5).r;
    float wisp = texture(weather,uv*vec2(2.1,8.3)).r;
    float density = pattern*.64 + detail*.25 + wisp*.11;
    float cloud = smoothstep(0.49,0.68,density)*smoothstep(0.018,0.20,height);
    float rim = texture(weather,uv+sunlight.xz*0.012).r;
    vec3 top = mix(cloud_dark,cloud_light,clamp(0.56+1.62*(pattern-rim)+0.16*detail,0.0,1.0));
    top += sun_tint * pow(proximity,16.0)*(1.0-cloud*0.84);
    COLOR = mix(base,top,cloud*0.92);
    COLOR *= 1.0-0.13*smoothstep(0.0,0.05,-d.y);
}
