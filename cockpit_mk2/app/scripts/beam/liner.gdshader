shader_type spatial;
render_mode cull_disabled;
uniform vec3 size;
uniform vec3 origin;
uniform vec3 dir;
uniform vec3 side;
uniform float age;
uniform float radius;
varying vec3 local;
varying float pattern;
void vertex() {
    vec3 normal = normalize(VERTEX.x*side+VERTEX.z*cross(dir,side));
    vec3 p = origin + dir*VERTEX.y*length(size)*1.1;
    pattern = sin(dot(normal,vec3(7.,9.,11.))+VERTEX.y*6.) + 0.46*sin(dot(normal,vec3(14.,-18.,27.)));
    float r = radius*smoothstep(0.0,0.124,age);
    local = p+normal*(r-0.016+pattern*0.025);
    VERTEX = local;
    NORMAL = -normal;
}
void fragment() {
    vec3 b = abs(local)-size*0.5;
    float border = max(max(b.x,b.y),b.z);
    if (border>-0.018 || age<0.013) {discard;}
    float striation = sin(dot(local,vec3(36.,9.,21.))+pattern*5.);
    float temperature = (1.-smoothstep(.06,2.2,age))*(.62+pattern*.21+striation*.09);
    ALBEDO = vec3(.08,.062,.055)*(.9+.22*striation);
    EMISSION = vec3(1.6,.21,.012)*temperature+vec3(1.,.73,.08)*pow(max(temperature,0.),4.);
    ROUGHNESS = 0.43;
}
