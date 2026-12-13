uniform sampler2D nebulaAtlas;
in vec3 ray;
flat in vec4 originSize;
flat in vec4 outerBand;
flat in vec4 innerBand;
flat in float sampleLimit;
out vec4 pixel;

// 4x4 fields of 8x8 slices. Sample at texel centres, interpolating Z here
// and XY in hardware, so WebGL and Flutter GPU use the same volume data.
vec2 slice(float index) {
    return vec2(mod(index, 8.0), floor(index / 8.0)) * 64.0;
}

vec3 field(vec2 tile, vec3 point) {
    vec3 p = clamp(point, 0.0, 1.0) * 63.0;
    float z = min(floor(p.z), 62.0);
    vec2 uv = tile + p.xy + .5;
    return mix(texture(nebulaAtlas, (uv + slice(z)) / 2048.0).rgb,
               texture(nebulaAtlas, (uv + slice(z + 1.0)) / 2048.0).rgb, p.z - z);
}

void main() {
    vec3 direction = normalize(ray);
    vec3 eye = originSize.xyz;
    float centre = -dot(eye, direction);
    vec3 closest = eye + centre * direction;
    float h = 1.0 - dot(closest, closest);
    if (h <= 0.0) discard;
    float halfChord = sqrt(h);
    float start = max(-halfChord, -centre);
    if (start >= halfChord) discard;

    float diameter = originSize.w;
    float detail = smoothstep(44.0, 180.0, diameter);
    float samples = ceil(min(sampleLimit, 7.0 + .18 * diameter) * (halfChord - start) * .5);
    float stride = (halfChord - start) / samples;
    // Stationary interleaved noise breaks up slice bands without temporal flicker.
    float jitter = fract(52.982 * fract(dot(gl_FragCoord.xy, vec2(.06711056, .00583715))));
    vec3 pos = closest + direction * (start + stride * jitter);
    float index = outerBand.w;
    vec2 tile = vec2(mod(index, 4.0), floor(index / 4.0)) * 512.0;
    vec3 light = vec3(0.0);
    float transmission = 1.0;
    for (int i = 0; i < 64; i++) {
        if (float(i) >= samples || transmission < .012) break;
        vec3 noise = vec3(0.0);
        if (detail > 0.0) {
            noise = (field(vec2(1536.0), fract(pos * vec3(3.75, 4.12, 1.1) + innerBand.w)) - .5) * detail;
        }
        vec3 gas = field(tile, .5 + .5 * pos + .034 * noise);
        gas *= gas;
        vec3 wisps = max(vec3(.0), 1.0 + 3.65 * noise);
        gas *= mix(vec3(1.), wisps * wisps, .76);
        float heat = max(0.0, gas.g + .22 * gas.r - .4);
        float depth = dot(gas, vec3(1.65, 1.8, 3.9)) * stride;
        vec3 emission = outerBand.rgb * gas.r * 3.35 + innerBand.rgb * gas.g * 5.55 + vec3(.76) * heat * heat;
        light += transmission * emission * stride * exp(-.5 * depth);
        transmission *= exp(-depth);
        pos += direction * stride;
    }
    vec3 exposed = 1.0 - exp(-light);
    pixel = vec4(exposed, 1.0 - transmission) * smoothstep(2.0, 6.0, diameter);
}
