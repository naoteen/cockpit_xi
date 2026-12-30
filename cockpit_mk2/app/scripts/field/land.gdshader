shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
#include "res://scripts/field/data.gdshaderinc"

varying vec3 pos;
varying float grade;

void vertex() {
    vec2 p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
    vec2 uv = map_uv(p);
    vec2 d = vec2(1.0/1025.0,0.0);
    float h = elevation(uv);
    VERTEX.y = h - 0.045;
    NORMAL = normalize(vec3(elevation(uv-d.xy)-elevation(uv+d.xy),8.0,
                            elevation(uv-d.yx)-elevation(uv+d.yx)));
    grade = NORMAL.y;
    pos = vec3(p.x,h,p.y);
}

void fragment() {
    vec4 field = texture(survey,map_uv(pos.xz));
    vec2 uv = pos.xz + pos.y * vec2(0.52,-0.63);
    vec3 soil = texture(weather,uv/46.0,-0.7).rgb - 0.5;
    vec3 scrag = texture(weather,pos.xz/147.0,-0.62).rgb - 0.5;
    vec3 cliff = texture(weather,vec2(pos.x+pos.z*0.8,pos.y*1.5)/126.0,-0.45).rgb - 0.5;
    scrag = mix(cliff,scrag,grade);
    vec3 grain = texture(weather,uv/9.0,-0.95).rgb - 0.5;
    float patchwork = texture(weather,pos.xz/330.0).r - 0.5;
    float f = clamp(0.48 + 0.9*patchwork + soil.x*0.44 + grain.y*0.29,0.0,1.0);
    vec3 turf = mix(vec3(0.126,0.182,0.103),vec3(0.355,0.333,0.186),f);
    vec3 thicket = mix(vec3(0.082,0.122,0.082),vec3(0.174,0.196,0.114),f);
    vec3 earth = mix(turf,thicket,smoothstep(0.02,0.65,field.a));
    float stratum = texture(weather,vec2(uv.x+uv.y*0.12,pos.y*4.0+uv.x*0.43)/77.0).r-0.5;
    float rock = 1.0-smoothstep(0.61,0.90,grade+soil.x*0.22+scrag.g*0.16+patchwork*0.09);
    rock = max(rock, smoothstep(179.0,279.0,pos.y+patchwork*94.0+soil.x*38.0));
    vec3 shale = mix(vec3(0.116,0.123,0.119),vec3(0.34,0.321,0.303),
                     f+0.6*stratum+grain.g*0.4+scrag.y*0.52);
    vec3 sand = mix(vec3(0.258,0.222,0.182),vec3(0.507,0.452,0.367),
                    smoothstep(-5.86,-4.65,pos.y+soil.x*0.23));
    earth = mix(sand,earth,smoothstep(-2.05,0.3,pos.y+patchwork*1.8+soil.x));
    earth = mix(earth,shale,rock);
    earth *= 1.0 + 0.29*scrag.y + 0.17*scrag.z;
    // Larger soft patches suggest breaks in the high cloud layer.
    float shade = smoothstep(0.15,0.69,texture(weather,pos.xz/1460.0).r);
    // Darker gravel and a mown verge around the field.
    float edge = max(abs(pos.x)-87.0,abs(pos.z+111.0)-156.0);
    float verge = 1.0-smoothstep(0.0,6.0,edge+soil.x*3.0);
    earth = mix(earth,vec3(0.22,0.226,0.128)*(0.93+0.09*sin(pos.x*0.56)+0.32*soil.x+scrag.z*0.13),verge);
    ALBEDO = earth * field.b * (0.81+0.24*shade+0.28*soil.x+0.21*grain.x+0.37*grain.z);
    NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX)*vec3(grain.y+scrag.y,0.0,grain.z+scrag.z)*(0.18+0.33*rock));
    ROUGHNESS = 1.0;
}
