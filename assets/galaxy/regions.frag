in vec3 stroke;
flat in float span;
flat in vec4 tint;
out vec4 pixel;

void main() {
    // Round the caps where segments meet, including corners and T-junctions.
    float beyond = stroke.y - clamp(stroke.y, 0.0, span);
    // Let MSAA handle the long sides. Outside the cap, leave the stencil
    // free for the next segment.
    if (beyond != 0.0 && length(vec2(stroke.x, beyond)) > stroke.z) discard;
    pixel = vec4(tint.rgb * tint.a, tint.a);
}
