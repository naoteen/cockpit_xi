shader_type spatial;
render_mode cull_disabled;

uniform vec3 start;
uniform vec3 axis;
uniform vec3 paint : source_color;
uniform float age = 0.0;
uniform float radius;
uniform vec3 previous;
uniform vec3 previous_axis = vec3(0.0);
varying vec3 local;
varying float bend;

float grit(vec3 p) {
    return sin(p.x*13.7+p.y*9.0)*sin(p.z*21.0-p.y*16.0)*0.048
        + sin(p.x*37.0+p.z*26.0)*sin(p.y*53.0-p.z*42.0)*0.032
        + sin(p.x*98.0+p.y*85.0+p.z*63.0)*0.016;
}
void vertex(){
    local = VERTEX;
    vec3 relative = VERTEX-start;
    vec3 radial = relative - axis * dot(axis,relative);
    bend = (1.0-smoothstep(radius*0.72,radius+0.52,length(radial)))*smoothstep(0.0,0.22,age);
    VERTEX += (axis*(0.158+grit(local))-NORMAL*0.07)*bend;
}
void fragment(){
    vec3 p = local-start;
    float dist = length(p-axis*dot(p,axis));
    vec3 old = local-previous;
    if (length(previous_axis)>0.1 && length(cross(old,previous_axis))+grit(local)<radius) {discard;}
    float cut = radius*smoothstep(0.0,0.124,age);
    float d = dist - cut + grit(local);
    if (d<0.0) { discard; }
    float pool = 1.0-smoothstep(0.0,0.38,d);
    float heat = (1.0-smoothstep(0.10,2.82,age))*pool;
    float lines = 0.5+0.5*sin(dist*28.0 + grit(local)*17.0 - min(age,2.8)*5.0);
    vec3 charcoal = vec3(0.055,0.046,0.053)*(1.0+0.76*lines);
    float scar = 1.0-smoothstep(0.11,0.52,d);
    ALBEDO = mix(paint,charcoal,scar);
    METALLIC = 0.42;
    ROUGHNESS = mix(0.56,0.28,pool);
    EMISSION = vec3(1.0,0.075,0.004)*heat*(1.0+0.58*lines)
             + vec3(1.3,0.9,0.09)*pow(heat,3.0)
             + vec3(1.0,0.98,0.70)*pow(heat,10.0);
}
