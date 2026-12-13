layout(std140) uniform Frame {
    mat4 projection;
    vec4 bounds;
    vec4 eyeSize;
    vec4 outerGas;
    vec4 innerGas;
    vec4 angles;
} frame;

in vec2 corner;
out vec3 ray;
flat out vec4 originSize;
flat out vec4 outerBand;
flat out vec4 innerBand;
flat out float sampleLimit;

mat2 rotation(float angle) {
    float c = cos(angle), s = sin(angle);
    return mat2(c, -s, s, c);
}

// Inverse orbit, then roll around the line of sight from Sol.
vec3 local(vec3 v) {
    v.xz = rotation(frame.angles.x) * v.xz;
    v.yz = rotation(frame.angles.y) * v.yz;
    v.xy = rotation(frame.angles.z) * v.xy;
    return v;
}

void main() {
    vec2 ndc = mix(frame.bounds.xy, frame.bounds.zw, corner * .5 + .5);
    mat4 p = frame.projection;
    vec3 right = vec3(p[0].x, p[1].x, p[2].x);
    vec3 up = vec3(p[0].y, p[1].y, p[2].y);
    vec3 forward = vec3(p[0].w, p[1].w, p[2].w);
    ray = local(forward + right * ndc.x / dot(right, right) + up * ndc.y / dot(up, up));
    originSize = vec4(local(frame.eyeSize.xyz), frame.eyeSize.w);
    outerBand = frame.outerGas;
    innerBand = frame.innerGas;
    sampleLimit = frame.angles.w;
    gl_Position = vec4(ndc, 0.5, 1.0);
}
