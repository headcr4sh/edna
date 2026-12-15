layout(std140) uniform Frame {
    mat4 projection;
    vec4 focusDistance;
    vec4 viewport;
    vec4 options;
    vec4 stars; // Scale, spectral size variation, size falloff, opacity falloff.
} frame;

// Each positioned system supplies a camera-facing quad.
in vec2 corner;
in vec4 positionTime;
in vec4 starColor;
out vec2 sprite;
out vec4 paint;
flat out float profileWeight;

void main() {
    vec3 relative = positionTime.xyz - frame.focusDistance.xyz;
    vec4 clip = frame.projection * vec4(relative, 1.0);
    float depth = clip.w;
    sprite = corner;
    if (depth < frame.options.y || depth > frame.options.z) {
        gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
        paint = vec4(0.0);
        profileWeight = 0.0;
        return;
    }
    float fadeDepth = 0.9 * min(frame.options.z, 100.0);
    float scale = 1.0 - smoothstep(0.0, fadeDepth, depth * frame.stars.z);
    // At high variation a small star must still cover its far-field pixel.
    float nearSize = max(1.0, 29.0 * mix(1.0, starColor.a, frame.stars.y));
    float size = frame.stars.x * mix(1.0, nearSize, scale * scale);
    float diameter = max(1.0, frame.viewport.z * size);
    profileWeight = smoothstep(1.0, 4.0, size);
    float distance = frame.stars.w < 0.0 ? frame.options.z - depth : depth;
    float attenuation = smoothstep(0.0, fadeDepth, distance * abs(frame.stars.w));
    float arrival = smoothstep(0.0, 0.15, frame.viewport.w - positionTime.w);
    float vignette = 1.0 - 0.44 * smoothstep(0.64, 1.35, length(clip.xy / depth));
    paint = vec4(starColor.rgb, mix(1.0, 0.1, attenuation) * mix(0.16, 1.0, arrival) * vignette);
    clip.xy += corner * diameter * depth / frame.viewport.xy;
    clip.z = 0.5 * depth;
    gl_Position = clip;
}
