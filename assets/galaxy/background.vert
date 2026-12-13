layout(std140) uniform Frame {
    mat4 projection;
    vec4 focusDistance;
    vec4 viewport;
    vec4 options;
} frame;
in vec2 corner;
out vec2 screen;
out float opacity;

void main() {
    screen = corner;
    opacity = 1.0 - clamp((frame.focusDistance.w - 90.0) / 520.0, 0.0, 1.0);
    gl_Position = vec4(corner, 0.5, 1.0);
}
