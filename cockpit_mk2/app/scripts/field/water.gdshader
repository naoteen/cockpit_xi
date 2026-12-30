shader_type spatial;
render_mode unshaded;
#include "res://scripts/field/data.gdshaderinc"

uniform vec3 sunlight;
uniform vec3 sun_tint;
uniform vec3 horizon;
uniform float intensity;
varying vec3 pos;

void vertex() {
    pos = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
}

void fragment() {
    vec2 q = pos.xz;
    vec3 eye = normalize(CAMERA_POSITION_WORLD - pos);
    vec2 drift = vec2(0.67,0.26)*TIME;
    vec3 swell = texture(weather,(q+drift)*vec2(0.006,0.013)).rgb-0.5;
    vec3 wind = texture(weather,(q-drift*0.72)*vec2(0.031,0.047)).rgb-0.5;
    vec3 chop = texture(weather,(q.yx+drift*0.55)*vec2(0.079,0.155)).rgb-0.5;
    float deep = max(0.0,-6.0-elevation(map_uv(q)));
    float reach = smoothstep(0.0,2.2,deep);
    vec2 bump = swell.gb*0.18 + wind.gb*0.23 + chop.gb*0.149;
    bump += (texture(weather,(q+drift*0.54)*vec2(0.0024,0.0051)).gb-0.5)*0.19;
    vec3 n = normalize(vec3(bump.x,1.0,bump.y));
    vec3 reflected = reflect(-eye,n);
    float fresnel = pow(1.0-clamp(dot(n,eye),0.0,1.0),4.0);
    float depth = smoothstep(0.4,15.0,deep+swell.r*2.8+wind.r*0.9);
    vec3 water = mix(vec3(0.089,0.48,0.46),vec3(0.035,0.162,0.244),depth);
    water = mix(vec3(0.42,0.504,0.413),water,0.47+reach*0.53);
    water *= intensity*(0.94+swell.r*0.12+wind.r*0.075+bump.y*0.7);
    vec3 sky = horizon * (0.83-0.54*sqrt(max(0.0,reflected.y)));
    float glint = max(dot(reflected,sunlight),0.0);
    float streak = pow(glint,410.0)*1.53 + 0.225*pow(glint,42.0);
    // Check a short reflected ray against the same shoreline data. Roughness
    // breaks up the reflection without a second camera or a screen-space copy.
    float shore = 0.0;
    float step_m = 2.5;
    for (int i=0; i<13; i++) {
        float bank = elevation(map_uv(q+reflected.xz*step_m));
        float hit = smoothstep(-0.35,1.25,bank+6.0-max(0.034,reflected.y)*step_m);
        shore = max(shore,hit*(1.0-smoothstep(40.0,480.0,step_m)));
        step_m *= 1.51;
    }
    vec3 image = mix(sky,vec3(0.115,0.175,0.158)*intensity,shore*0.87);
    vec3 lit = mix(water,image,0.1+0.74*fresnel) + sun_tint*streak*(0.4+fresnel)*(1.0-shore);
    // Two broken surf fronts follow the submerged height contours around every rock.
    float runup = deep+0.20*sin(TIME*1.48+swell.x*3.0)+wind.x*0.30;
    float line = 0.5+0.5*cos(runup*4.8+TIME*1.65+swell.x*1.8);
    float foam = smoothstep(0.65,1.24,line+chop.r*0.62+wind.g*0.65)*(1.0-smoothstep(0.1,3.35,deep));
    foam = max(foam,1.0-smoothstep(0.0,0.42,runup));
    ALBEDO = mix(lit,vec3(0.87,0.946,0.943)*intensity,foam*0.87);
}
