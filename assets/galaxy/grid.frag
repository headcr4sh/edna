in vec2 gridOffset;
in vec4 tint;
out vec4 pixel;

void main() {
    float alpha = tint.a * (1.0 - smoothstep(0.9, 1.0, length(gridOffset)));
    pixel = vec4(tint.rgb * alpha, alpha);
}
