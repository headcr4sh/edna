in vec2 sprite;
in vec4 paint;
out vec4 pixel;

void main() {
    float radiusSquared = dot(sprite, sprite);
    if (radiusSquared >= 1.0) discard;
    vec2 axes = abs(sprite);
    float core = exp(-48.0 * radiusSquared);
    float halo = exp(-5.2 * radiusSquared);
    float rays = exp(-min(axes.x, axes.y) * 38.0 - max(axes.x, axes.y) * 3.8);
    float profile = 0.94 * core + 0.34 * halo + 0.60 * rays;
    float alpha = paint.a * min(1.0, profile * (1.0 - smoothstep(0.76, 1.0, sqrt(radiusSquared))));
    if (alpha < 1.0 / 255.0) discard;
    pixel = vec4(mix(paint.rgb, vec3(1.0), core * 0.86) * alpha, alpha);
}
