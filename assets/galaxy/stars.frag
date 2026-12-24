in vec2 sprite;
in vec4 paint;
flat in float profileWeight;
out vec4 pixel;

void main() {
    float radiusSquared = dot(sprite, sprite);
    if (radiusSquared >= 1.0 && profileWeight == 1.0) discard;
    float core = exp(-48.0 * radiusSquared);
    // Distant single-pixel stars need only the core colour.
    float coverage = 0.78;
    if (profileWeight > 0.0) {
        vec2 axes = abs(sprite);
        float halo = exp(-5.2 * radiusSquared);
        float rays = exp(-min(axes.x, axes.y) * 38.0 - max(axes.x, axes.y) * 3.8);
        float profile = 0.94 * core + 0.34 * halo + 0.60 * rays;
        // The sample of a one-pixel quad can lie outside its inscribed circle.
        coverage = mix(0.78, profile * (1.0 - smoothstep(0.76, 1.0, sqrt(radiusSquared))), profileWeight);
    }
    float alpha = paint.a * min(1.0, coverage);
    if (alpha < 1.0 / 255.0) discard;
    pixel = vec4(mix(paint.rgb, vec3(1.0), core * 0.86) * alpha, alpha);
}
