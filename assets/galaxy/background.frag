in vec2 screen;
in float opacity;
out vec4 pixel;

void main() {
    vec2 spread = (screen - vec2(-0.06, 0.19)) * vec2(0.82, 0.71);
    float glow = exp(-dot(spread, spread));
    vec3 nearColor = vec3(0.077, 0.086, 0.106) + glow * vec3(0.065, 0.077, 0.091);
    pixel = vec4(mix(vec3(0.025, 0.031, 0.044), nearColor, opacity), 1.0);
}
