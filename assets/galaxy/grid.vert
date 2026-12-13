layout(std140) uniform Frame {
    mat4 projection;
    vec4 focusDistance;
    vec4 viewport;
    vec4 options;
} frame;
in vec4 line;
out vec2 gridOffset;
out vec4 tint;

void main() {
    bool boundary = line.w == 2.0;
    vec3 relative = line.xyz;
    if (boundary) {
        relative.xz -= frame.focusDistance.xz;
        tint = vec4(0.83, 0.75, 0.57, 0.77);
    } else {
        relative *= frame.options.x;
        relative.xz += frame.options.zw;
        tint = mix(vec4(0.27, 0.53, 0.61, 0.21), vec4(0.37, 0.66, 0.72, 0.31), line.w);
    }
    gl_Position = frame.projection * vec4(relative, 1.0);
    gl_Position.z = 0.5 * (gl_Position.z + gl_Position.w);
    gridOffset = relative.xz / frame.options.x;
    tint.a *= frame.options.y;
}
