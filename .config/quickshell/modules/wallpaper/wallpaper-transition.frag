#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float aspect;
    float feather;
    float angle;
    vec2 origin;
    int mode; // 0 = grow, 1 = outer, 2 = wipe, 3 = wave, 4 = fade
};

layout(binding = 1) uniform sampler2D oldTex;
layout(binding = 2) uniform sampler2D newTex;

void main() {
    vec4 oldCol = texture(oldTex, qt_TexCoord0);
    vec4 newCol = texture(newTex, qt_TexCoord0);

    float t = clamp(progress, 0.0, 1.0);
    float f = max(0.001, feather);
    float mask = t;

    if (mode == 0 || mode == 1) {
        // Aspect-corrected radial circle (swww Grow / Outer with soft feather)
        vec2 d = vec2((qt_TexCoord0.x - origin.x) * aspect, qt_TexCoord0.y - origin.y);
        float dist = length(d);
        float maxX = max(origin.x, 1.0 - origin.x) * aspect;
        float maxY = max(origin.y, 1.0 - origin.y);
        float maxDist = length(vec2(maxX, maxY));

        if (mode == 0) {
            float r = t * (maxDist + f);
            mask = 1.0 - smoothstep(r - f, r, dist);
        } else {
            float r = (1.0 - t) * (maxDist + f);
            mask = smoothstep(r - f, r, dist);
        }
    } else if (mode == 2 || mode == 3) {
        // Diagonal linear wipe / sinusoidal wave (swww Wipe / Wave with soft feather)
        vec2 dir = vec2(cos(angle), sin(angle));
        vec2 c = vec2((qt_TexCoord0.x - 0.5) * aspect, qt_TexCoord0.y - 0.5);
        float halfSpan = abs(dir.x) * 0.5 * aspect + abs(dir.y) * 0.5;
        float span = halfSpan * 2.0;
        float proj = dot(c, dir) + halfSpan;
        float wavePad = 0.0;

        if (mode == 3) {
            float amp = 0.065;
            float perp = dot(c, vec2(-dir.y, dir.x));
            proj += sin(perp * 11.0) * amp;
            wavePad = amp;
        }

        float pos = t * (span + f + wavePad * 2.0) - wavePad;
        mask = 1.0 - smoothstep(pos - f, pos, proj);
    }

    fragColor = mix(oldCol, newCol, mask) * qt_Opacity;
}
