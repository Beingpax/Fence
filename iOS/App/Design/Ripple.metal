#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

[[ stitchable ]] half4 fenceRipple(float2 position, SwiftUI::Layer layer, float2 origin, float time, float amplitude) {
    float2 away = position - origin;
    float distance = length(away);
    float since = max(0.0, time - distance / 1500.0);
    float wave = sin(13.0 * since) * exp(-7.0 * since);
    float2 direction = distance > 0.0 ? away / distance : float2(0.0);
    half4 color = layer.sample(position + amplitude * wave * direction);
    color.rgb += half(0.22 * wave) * color.a;
    return color;
}
