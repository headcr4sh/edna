layout(std140) uniform Frame {
    mat4 projection;
    vec4 focusDistance;
    vec4 viewport;
    vec4 options;
} frame;

// Each positioned system or coverage cell supplies a camera-facing quad.
in vec2 corner;
in vec4 positionTime;
in vec3 starColor;
out vec2 sprite;
out vec4 paint;

void main() {
    vec3 relative = positionTime.xyz - frame.focusDistance.xyz;
    vec4 clip = frame.projection * vec4(relative, 1.0);
    float depth = clip.w;
    sprite = corner;
    if (depth < frame.options.y || depth > frame.options.z) {
        gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
        paint = vec4(0.0);
        return;
    }
    float scale = 1.0 - smoothstep(0.0, 0.9 * frame.options.z, depth * 1.5);
    float diameter = frame.viewport.z * 10.0 * mix(1.0, 29.0, scale * scale);
    float arrival = smoothstep(0.0, 0.15, frame.viewport.w - positionTime.w);
    float opacity = mix(0.16, 1.0, arrival) * (1.0 - 0.44 * smoothstep(0.64, 1.35, length(clip.xy / depth)));
    paint = vec4(starColor, opacity);
    clip.xy += corner * diameter * depth / frame.viewport.xy;
    clip.z = 0.5 * depth;
    gl_Position = clip;
}
