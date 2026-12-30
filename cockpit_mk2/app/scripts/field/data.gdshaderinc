// 4 m samples, centred on PAD A. RG is a lossless fixed point height in metres.
// Linear filtering commutes with the two-channel unpacking even across byte carries.
uniform sampler2D survey : filter_linear, repeat_disable;
uniform sampler2D weather : filter_linear_mipmap, repeat_enable;

vec2 map_uv(vec2 point) {
    return (point * 0.25 + 512.5) / 1025.0;
}
float elevation(vec2 uv) {
    return dot(textureLod(survey,uv,0.0).rg,vec2(510.0,255.0/128.0))-32.0;
}
