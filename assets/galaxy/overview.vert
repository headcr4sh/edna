layout(std140) uniform Frame {
    mat4 projection;
    vec4 focusDistance;
    vec4 viewport;
    vec4 options;
} frame;

in vec3 position;
in vec4 color;
#ifndef WEB_GL_POINTS
in vec2 corner;
out vec2 sprite;
#endif
out vec4 paint;
flat out float cloudPass;

// edmap's overview shader. The native backend renders the same point sprites
// as instanced quads so their size does not depend on GPU point-size limits.
void main() {
    vec4 clip = frame.projection * vec4(position - frame.focusDistance.xyz, 1.0);
    float depth = max(clip.w, 1.0);
    float apparent = color.a * frame.options.w / depth;
    float stellarSize = color.a * clamp(sqrt(125000.0 / depth), 0.5, 1.9);
    float dpr = frame.viewport.z;
    bool cloud = frame.options.x > 0.0;
    float diameter = cloud ? clamp(apparent, 1.0, 94.0 * dpr) : dpr * clamp(stellarSize, 0.9, 3.2);
    float nearFade = smoothstep(450.0, 3000.0, depth);
    cloudPass = frame.options.x;
    paint = vec4(color.rgb, frame.options.y * nearFade * (cloud ? min(1.0, apparent * apparent) : 1.0));
#ifdef WEB_GL_POINTS
    gl_Position = clip;
    gl_PointSize = diameter;
#else
    sprite = corner;
    if (clip.w <= 0.0 || abs(clip.z) > clip.w) {
        gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
        return;
    }
    clip.xy += corner * diameter * clip.w / frame.viewport.xy;
    clip.z = 0.5 * clip.w;
    gl_Position = clip;
#endif
}
