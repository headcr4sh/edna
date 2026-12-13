in vec4 paint;
flat in float cloudPass;
#ifndef WEB_GL_POINTS
in vec2 sprite;
#endif
out vec4 pixel;

void main() {
#ifdef WEB_GL_POINTS
    vec2 point = 2.0 * gl_PointCoord - 1.0;
#else
    vec2 point = sprite;
#endif
    float radiusSquared = dot(point, point);
    if (radiusSquared >= 1.0) discard;
    float edge = 1.0 - smoothstep(0.65, 1.0, radiusSquared);
    float profile = exp(-3.3 * radiusSquared) * edge;
    pixel = vec4(paint.rgb, paint.a * profile * (cloudPass > 0.0 ? 0.22 : 0.37));
}
