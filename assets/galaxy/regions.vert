layout(std140) uniform Frame {
    mat4 projection;
    vec4 focusDistance;
    vec4 viewport;
    vec4 options;
} frame;

in vec2 corner;
in vec4 segment;
out vec3 stroke;
flat out float span;
flat out vec4 tint;

void main() {
    bool inner = frame.options.x > 0.5;
    vec2 delta = segment.zw - segment.xy;
    span = length(delta);
    vec2 tangent = delta / span;
    vec2 normal = vec2(-tangent.y, tangent.x);
    vec2 point = corner.y < 0.0 ? segment.xy : segment.zw;
    point -= frame.focusDistance.xz;
    vec4 center = frame.projection * vec4(point.x, frame.options.z, point.y, 1.0);

    // The furthest raster corner is 49.8 ly from its fitted border.
    // At overview scale keep a one-pixel core and a pixel on either side.
    float minWidth = inner ? 1.0 : 3.0;
    float lyPerPixel = center.w / frame.options.w;
    float radius = max(inner ? 10.0 : 55.0, 0.5 * minWidth * lyPerPixel);
    vec4 axis = frame.projection * vec4(tangent.x, 0.0, tangent.y, 0.0);
    vec4 side = frame.projection * vec4(normal.x, 0.0, normal.y, 0.0) * radius;
    gl_Position = center + corner.x * side + corner.y * radius * axis;

    // At shallow angles the plane foreshortens the stroke. Measure only
    // the width perpendicular to its projected axis, in physical pixels.
    if (center.w > 0.0 && gl_Position.w > 0.0) {
        vec2 ndc = center.xy / center.w;
        vec2 dir = (axis.xy - ndc * axis.w) * frame.viewport.xy;
        vec2 perpendicular = vec2(-dir.y, dir.x) / max(length(dir), 0.0001);
        float width = dot((side.xy - ndc * side.w) * frame.viewport.xy, perpendicular) / center.w;
        float extra = max(0.0, minWidth - abs(width));
        gl_Position.xy += corner.x * sign(width) * extra * perpendicular * gl_Position.w / frame.viewport.xy;
    }
    gl_Position.z = 0.5 * (gl_Position.z + gl_Position.w);

    float along = corner.y < 0.0 ? -radius : span + radius;
    stroke = vec3(corner.x * radius, along, radius);
    vec3 color = inner ? vec3(126.0, 87.0, 36.0) : vec3(124.0, 74.0, 36.0);
    tint = vec4(color / 255.0, frame.options.y);
}
