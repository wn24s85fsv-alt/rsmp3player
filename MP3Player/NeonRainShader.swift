/// Neon Rain theme: a city at night behind a wet window. The same picture as in the Windows app (windows/ui/scenes.js).
let neonRainShader = """
#include <metal_stdlib>
using namespace metal;
struct U { float2 size; float t, bass, mid, treble, flash; };
vertex float4 sky_vertex(uint i [[vertex_id]]) {
    float2 p[3] = { float2(-1, -1), float2(3, -1), float2(-1, 3) };
    return float4(p[i], 0, 1);
}
static float rnd(float2 p) { p = fract(p * float2(.1031, .1130)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 43.17); }
/// smoothstep that may also run downwards (a > b)
static float ramp(float a, float b, float x) { float k = clamp((x - a) / (b - a), 0., 1.); return k * k * (3. - 2. * k); }
static float3 neon(float k) { return k < .3 ? float3(1., .16, .55) : k < .58 ? float3(.1, .85, 1.) : k < .8 ? float3(.62, .28, 1.) : float3(1., .62, .25); }
static float3 city(float2 p, constant U &u) {
    float3 c = mix(float3(.30, .07, .30), float3(.02, .02, .08), ramp(.1, .85, p.y)) * (.8 + .5 * u.bass);
    c += float3(.45, .5, .8) * u.flash * (.35 + .65 * p.y);
    for (int i = 0; i < 3; i++) {
        float n = float(i), wide = .075 + n * .045, x = p.x / wide + n * 17.3, id = floor(x), fx = fract(x);
        float r = rnd(float2(id, n + 3.)), top = .74 - n * .17 - r * .26 + .04 * step(.7, r) * step(abs(fx - .5), .2);
        float3 glow = neon(rnd(float2(id, n + 9.)));
        if (p.y < top) {
            float3 wall = mix(float3(.10, .05, .15), float3(.015, .015, .035), n * .5) + float3(.1, .11, .17) * u.flash * (1. - n * .35);
            float2 g = float2(fx * (5. + n * 2.), p.y * (62. - n * 14.)), cell = floor(g), f = fract(g);
            float k = rnd(cell + float2(id * 13.7, n * 41.)), lit = step(.62, k) * step(.2, f.x) * step(f.x, .8) * step(.25, f.y) * step(f.y, .78);
            float beat = k > .9 ? 2.2 * u.bass : k > .8 ? 1.6 * u.mid : k > .74 ? 2. * u.treble : .25;   // each window has its own instrument
            float3 lamp = mix(float3(1., .72, .4), glow, step(.72, k));
            c = wall + lamp * lit * (.16 + beat) * (.5 + n * .22);
            float strip = step(.72, rnd(float2(id, n + 21.)));                    // neon tubes down some corners
            c += glow * strip * (.55 + 1.1 * u.bass) * (exp(-abs(fx - .07) * 40.) + .25 * exp(-abs(fx - .07) * 7.));
            c += glow * exp(-(top - p.y) * 130.) * (.12 + .6 * u.bass);
            c += float3(.32, .06, .30) * (1. - n * .33) * exp(-p.y * 3.2) * .5;   // mist in the streets
        } else {
            c += glow * exp(-(p.y - top) * 26.) * .07 * (1. + 3. * u.bass);
        }
    }
    return c;
}
/// Drops running down the glass: how far they bend the view, and how wet the spot is.
static float3 drops(float2 p, float n, float t) {
    float2 g = p * float2(n, n * .32); float id = floor(g.x), speed = .1 + .12 * rnd(float2(id, n));
    g.y += t * speed + rnd(float2(id, n + 5.)) * 9.;
    float2 cell = float2(id, floor(g.y)), f = fract(g) - .5; float r = rnd(cell + n);
    if (r < .45) return float3(0.);
    float s = t * .4 + r * 40.; f.x -= (r - .72) * .9 + .05 * sin(f.y * 9. + r * 30.);
    float y = f.y + .22 - .1 * sin(s + sin(s * 2.)); float2 d = float2(f.x, y * 3.1);
    float drop = ramp(.17, .08, length(d)), trail = ramp(.05, .015, abs(f.x)) * ramp(0., .06, y) * ramp(.62, .05, y);
    return float3(d * drop * -1.5 + float2(f.x * trail * -1.2, 0.), max(drop, trail * .5));
}
fragment float4 sky_fragment(float4 pos [[position]], constant U &u [[buffer(0)]]) {
    float2 p = float2(pos.x, u.size.y - pos.y) / u.size; p.x *= u.size.x / u.size.y;
    float3 a = drops(p, 9., u.t), b = drops(p + 3.7, 17., u.t); float wet = max(a.z, b.z);
    float3 c = city(p + a.xy * .55 + b.xy * .3, u);
    for (int i = 0; i < 2; i++) {                                                 // rain in the air
        float n = float(i); float2 q = float2((p.x + p.y * .07) * (70. + n * 60.), p.y * (1.7 + n) + u.t * (2.6 + n));
        q.y += rnd(float2(floor(q.x), n)) * 7.; float r = rnd(floor(q) + n * 9.);
        c += float3(.5, .55, .8) * step(.72, r) * ramp(.5, .1, abs(fract(q.x) - .5)) * ramp(0., .5, fract(q.y)) * step(fract(q.y), .55) * (.10 + .14 * u.treble + .3 * u.flash);
    }
    c += wet * float3(.035, .04, .06);
    return float4(1. - exp(-c * 1.25), 1.);
}
"""
