/// The Metal shaders, as source compiled at launch (`makeLibrary(source:)`): no Metal toolchain from Xcode,
/// no resource bundle to sign (spec, § 10.2).
enum HoloShaders {
    static let source = """
        #include <metal_stdlib>
        using namespace metal;

        struct GPUPoint { float4 position; float4 normal; };
        struct Uniforms {
            float4x4 viewProjection;
            float4x4 model;
            float4 colour;
            float2 viewport;
            float time;
            float glow;
            float flicker;
            float pointScale;
            float glitch;
            float projector;
            float realism;
            float halo;
            float scanlines;
            float4 background;
            float backdrop;
            float4 screen;
        };

        // 1. The points: round, larger and brighter towards the rim (the Fresnel light, § 8.2).
        struct PointOut { float4 position [[position]]; float size [[point_size]]; float light; };

        vertex PointOut pointVertex(uint id [[vertex_id]], const device GPUPoint* points [[buffer(0)]],
                                    constant Uniforms& u [[buffer(1)]]) {
            GPUPoint p = points[id];
            float4 world = u.model * float4(p.position.xyz, 1.0);
            float3 n = normalize((u.model * float4(p.normal.xyz, 0.0)).xyz);
            float rim = 1.0 - saturate(n.z);
            // Points turned away (the back of the head, the far side of an eyeball) fade out, as on a
            // surface lit from the front: the cloud reads as a face, not as a tangle.
            float facing = smoothstep(-0.35, 0.15, n.z);
            PointOut out;
            out.position = u.viewProjection * world;
            out.size = max(p.position.w * u.pointScale * (0.75 + 1.1 * rim * rim) * (0.4 + 0.6 * facing), 0.0);
            out.light = p.normal.w * (0.55 + 0.65 * rim * facing) * (0.8 + 0.4 * u.glow) * facing
                * (1.0 - u.realism);
            return out;
        }

        fragment float4 pointFragment(PointOut in [[stage_in]], float2 coord [[point_coord]],
                                      constant Uniforms& u [[buffer(1)]]) {
            float d = length(coord - 0.5) * 2.0;
            if (d > 1.0) discard_fragment();
            float a = smoothstep(1.0, 0.4, d) * in.light;
            return float4(u.colour.rgb * a, a);
        }

        // 2. The hologram: halo, scanlines, the sweeping band, flicker, the rare glitch, the projector.
        struct FullOut { float4 position [[position]]; float2 uv; };

        vertex FullOut fullscreenVertex(uint id [[vertex_id]]) {
            float2 corner = float2((id << 1) & 2, id & 2);
            FullOut out;
            out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
            out.uv = float2(corner.x, 1.0 - corner.y);
            return out;
        }

        static float hash(float n) { return fract(sin(n) * 43758.5453); }
        static float hash2(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }

        // The nights behind the face (§ 9.4): their own, in the spirit of a city seen from high up at night,
        // never a picture of one. Dark enough for the hologram to stand out. Drawn in the screen's coordinates
        // (q, in screen heights, y up): two faces side by side share one night.
        struct Night {
            float3 top; float3 bottom;                // the sky, from the top of the screen to its foot
            float3 haze; float hazeY; float hazeWidth;  // the glow of the city, low down
            float3 haze2;                             // a second, cooler veil higher up
            float lights; float lightsGain;           // how many far lights, how bright
            float3 tintA; float3 tintB; float3 tintC;  // their colours, most to least frequent
            float rain; float towers;                 // the rain's strength; towers of lit windows
        };

        static Night nightStyle(int style) {
            Night n;
            n.lights = 0.0; n.lightsGain = 0.0; n.rain = 0.0; n.towers = 0.0; n.haze2 = float3(0.0);
            n.tintA = float3(1.0, 0.62, 0.28); n.tintB = float3(0.35, 0.85, 0.95); n.tintC = float3(0.95, 0.4, 0.62);
            if (style == 2) {  // Amber haze: a city drowned in a warm dust, a few lamps through it.
                n.top = float3(0.04, 0.018, 0.008); n.bottom = float3(0.17, 0.07, 0.02);
                n.haze = float3(0.9, 0.42, 0.1) * 0.34; n.hazeY = 0.18; n.hazeWidth = 0.34;
                n.lights = 0.3; n.lightsGain = 0.12; n.tintB = float3(1.0, 0.8, 0.5); n.tintC = float3(1.0, 0.5, 0.2);
            } else if (style == 3) {  // Blue rain: cold, wet, a heavier rain.
                n.top = float3(0.012, 0.02, 0.04); n.bottom = float3(0.03, 0.07, 0.11);
                n.haze = float3(0.2, 0.45, 0.62) * 0.14; n.hazeY = 0.14; n.hazeWidth = 0.3;
                n.lights = 0.6; n.lightsGain = 0.22; n.tintA = float3(0.45, 0.85, 1.0); n.tintB = float3(0.9, 0.95, 1.0);
                n.tintC = float3(1.0, 0.6, 0.3); n.rain = 0.16;
            } else if (style == 4) {  // Pink neon: magenta and cyan signs blurred by the night.
                n.top = float3(0.016, 0.006, 0.024); n.bottom = float3(0.06, 0.02, 0.08);
                n.haze = float3(0.75, 0.15, 0.52) * 0.24; n.hazeY = 0.12; n.hazeWidth = 0.26;
                n.haze2 = float3(0.1, 0.42, 0.52) * 0.09;
                n.lights = 0.75; n.lightsGain = 0.24; n.tintA = float3(1.0, 0.35, 0.7); n.tintB = float3(0.35, 0.9, 1.0);
                n.tintC = float3(0.75, 0.5, 1.0); n.rain = 0.04;
            } else if (style == 5) {  // Towers: the windows of far buildings, lit here and there.
                n.top = float3(0.008, 0.012, 0.024); n.bottom = float3(0.03, 0.05, 0.08);
                n.haze = float3(0.62, 0.3, 0.1) * 0.16; n.hazeY = 0.06; n.hazeWidth = 0.22;
                n.lights = 0.25; n.lightsGain = 0.12; n.towers = 1.0; n.rain = 0.03;
            } else if (style == 6) {  // Studio: a dark, warm grey, nothing but a soft light from below.
                n.top = float3(0.016, 0.015, 0.014); n.bottom = float3(0.07, 0.06, 0.052);
                n.haze = float3(0.5, 0.4, 0.3) * 0.08; n.hazeY = 0.0; n.hazeWidth = 0.45;
            } else {  // 1, Neon night: a deep petrol blue, an amber haze, far lights, a fine rain.
                n.top = float3(0.01, 0.014, 0.024); n.bottom = float3(0.05, 0.1, 0.13);
                n.haze = float3(0.62, 0.27, 0.07) * 0.26; n.hazeY = 0.1; n.hazeWidth = 0.24;
                n.haze2 = float3(0.06, 0.22, 0.27) * 0.1;
                n.lights = 0.5; n.lightsGain = 0.16; n.rain = 0.06;
            }
            return n;
        }

        static float3 night(float2 q, float aspectOfScreen, float time, int style) {
            Night n = nightStyle(style);
            float3 colour = mix(n.bottom, n.top, saturate(q.y));
            colour += n.haze * exp(-pow((q.y - n.hazeY) / n.hazeWidth, 2.0));
            colour += n.haze2 * exp(-pow((q.y - 0.55) / 0.3, 2.0));
            // Towers: columns of windows, lower and higher, a few lit, warm or cold.
            if (n.towers > 0.0) {
                float column = floor(q.x * 11.0);
                float height = 0.18 + 0.42 * hash(column * 4.1);
                if (q.y < height && hash(column * 2.3) > 0.25) {
                    float2 w = float2(q.x * 11.0 * 9.0, q.y * 70.0);
                    float2 cell = floor(w);
                    float lit = step(0.72, hash2(cell + column * 13.0));
                    float2 f = fract(w);
                    float pane = step(0.2, f.x) * step(f.x, 0.8) * step(0.25, f.y) * step(f.y, 0.75);
                    float3 tint = hash2(cell + 2.0) < 0.7 ? float3(1.0, 0.72, 0.4) : float3(0.6, 0.85, 1.0);
                    colour = colour * 0.55 + tint * lit * pane * 0.16 * (1.0 - q.y / height * 0.5);
                }
            }
            // Far lights: three depths of soft discs, denser low down.
            for (int layer = 0; layer < 3; layer++) {
                float cells = 9.0 + 7.0 * float(layer);
                float2 g = q * cells + float2(float(layer) * 17.3, 0.0);
                float2 cell = floor(g);
                float pick = hash2(cell + float(layer) * 31.7);
                float lowness = saturate(1.0 - q.y * 1.4);
                if (pick < n.lights * (0.32 + 0.68 * lowness)) {
                    float2 centre = cell + 0.25 + 0.5 * float2(hash2(cell + 3.1), hash2(cell + 7.7));
                    float d = length(g - centre);
                    float size = 0.08 + 0.2 * hash2(cell + 11.0) * (1.0 - 0.25 * float(layer));
                    float glow = exp(-pow(d / size, 2.0)) * (0.35 + 0.65 * hash2(cell + 5.0));
                    float hue = hash2(cell + 13.0);
                    float3 tint = hue < 0.55 ? n.tintA : (hue < 0.85 ? n.tintB : n.tintC);
                    float twinkle = 0.85 + 0.15 * sin(time * (0.6 + hue) + pick * 40.0);
                    colour += tint * glow * twinkle * n.lightsGain * (0.55 + 0.45 * lowness) / (1.0 + 0.6 * float(layer));
                }
            }
            // Rain: fine streaks falling slowly.
            if (n.rain > 0.0) {
                float column = floor(q.x * 260.0);
                float speed = 0.35 + 0.4 * hash(column);
                float drop = fract(q.y * 1.6 + time * speed + hash(column * 3.7));
                float streak = smoothstep(0.0, 0.02, drop) * smoothstep(0.12, 0.02, drop)
                    * step(0.92 - n.rain, hash(column * 9.1));
                colour += float3(0.4, 0.55, 0.62) * streak * n.rain;
            }
            // Darker towards the screen's corners.
            float2 c = (q - float2(aspectOfScreen * 0.5, 0.5)) / float2(aspectOfScreen, 1.0);
            colour *= 1.0 - 0.55 * dot(c, c);
            return colour;
        }

        // 3. A portrait (§ 8.1): the expression, warped by the pose's flow, cut out by its matte, into the light
        // buffer as the points are; the hologram's layers come after, in the composite. Towards the hologram, the
        // portrait is points of light, as the heads were; towards the real, the photograph. Same layout as
        // `PortraitUniforms` in HoloRenderer.
        struct PortraitUniforms {
            float4 fit;          // the screen's 0...1 to the portrait's: scale (xy), offset (zw)
            float4 patch;        // where the expressions lie, in the portrait's 0...1
            float4 eyes;         // the eyes' band: x0, y0, x1, y1
            float4 mouth;        // the four expressions' weights
            float4 poseWeights;  // the four poses' weights
            float4 poseLayers;   // and their layers in the flows
            float4 mouthLayers;  // the four expressions' layers in the expressions' flows
            float4 extras;       // the half-shut lids', the shut lids' and the smile's layers there; the smile's weight
            float4 flowBox;      // where the expressions' flows lie: x0, y0, x1, y1
            float4 colour;       // the hologram's colour
            float4 roll;         // cos, sin of the tilt; its pivot (zw)
            float4 mouthBox;     // where the mouth's inside lies: x0, y0, x1, y1
            float4 inside;       // the jaw, the inside's own jaw, the expressions' count
            float4 ringsBox;     // where the loops around the eyes and the mouth lie: x0, y0, x1, y1
            float lid;           // 0 open, 0.5 half shut, 1 shut
            float realism;       // 0 the hologram's points, 1 the photograph
            float opacity;       // a change of face fades it
            float glow;
            float aspect;        // the portrait's width over its height
            float density;       // the relief's points' grid, per height of the portrait
            float time;
            float lines;         // the features' lines' grid, likewise
        };

        static float softBand(float v, float a, float b, float f) { return saturate((v - a) / f) * saturate((b - v) / f); }

        /// One expression's flow at a point of the frontal portrait: where that point of the expression lies on the
        /// face at rest, as an offset. None outside the moving face.
        static float2 flowAt(texture2d_array<float> moves, constant PortraitUniforms& p, float2 at, float layer) {
            constexpr sampler z(filter::linear, address::clamp_to_zero);
            return moves.sample(z, (at - p.flowBox.xy) / (p.flowBox.zw - p.flowBox.xy), uint(layer + 0.5)).xy;
        }

        struct Look {
            float3 colour;
            float2 rest;         // the point of the face at rest it shows
            float inside;        // how much of it is the mouth's inside
        };

        /// How much of an expression's point (in the portrait's 0...1) is its mouth's inside: its layer of cavity.png.
        static float cavityAt(texture2d<float> cavity, constant PortraitUniforms& p, float2 at, float layer) {
            constexpr sampler z(filter::linear, address::clamp_to_zero);
            float2 b = (at - p.mouthBox.xy) / (p.mouthBox.zw - p.mouthBox.xy);
            if (any(b < 0.0) || any(b > 1.0)) { return 0.0; }
            return cavity.sample(z, float2(b.x, (layer + b.y) / p.inside.z)).r;
        }

        /// What a point of the frontal portrait shows (§ 8.1): the face at rest, moved by the expressions' flows mixed
        /// as their weights; each expression's colour is brought onto that one shape before they mix, so that a mouth
        /// between two of them is one mouth, never two laid over each other. Each brings its lips only: behind them,
        /// the mouth's inside is the face's one, its upper teeth still, its lower teeth and tongue gone down with the
        /// jaw, so that no tooth comes and goes from one expression to the next. Then the lids, likewise.
        static Look lookAt(float2 at, constant PortraitUniforms& p, sampler s, texture2d<float> base,
                           texture2d<float> m0, texture2d<float> m1, texture2d<float> m2, texture2d<float> m3,
                           texture2d<float> halfShut, texture2d<float> shut, texture2d<float> smiling,
                           texture2d_array<float> moves, texture2d<float> cavity, texture2d<float> upper,
                           texture2d<float> lower) {
            float2 f0 = flowAt(moves, p, at, p.mouthLayers.x), f1 = flowAt(moves, p, at, p.mouthLayers.y);
            float2 f2 = flowAt(moves, p, at, p.mouthLayers.z), f3 = flowAt(moves, p, at, p.mouthLayers.w);
            float2 flow = f0 * p.mouth.x + f1 * p.mouth.y + f2 * p.mouth.z + f3 * p.mouth.w;
            float2 fm = float2(0.0);
            if (p.extras.w > 0.0) {
                fm = flowAt(moves, p, at, p.extras.z);
                flow = mix(flow, fm, p.extras.w);
            }
            float band = 0.0;
            float2 fh = float2(0.0), fs = float2(0.0);
            if (p.lid > 0.0) {
                band = softBand(at.y, p.eyes.y, p.eyes.w, 0.03) * softBand(at.x, p.eyes.x, p.eyes.z, 0.04);
                fh = flowAt(moves, p, at, p.extras.x);
                fs = flowAt(moves, p, at, p.extras.y);
                float2 lids = p.lid < 0.5 ? mix(flow, fh, p.lid * 2.0) : mix(fh, fs, p.lid * 2.0 - 1.0);
                flow = mix(flow, lids, band);
            }
            Look look;
            look.rest = at + flow;
            look.inside = 0.0;
            if (!(all(at >= p.patch.xy) && all(at <= p.patch.xy + p.patch.zw))) {
                look.colour = base.sample(s, look.rest).rgb;
                return look;
            }
            float2 r = (look.rest - p.patch.xy) / p.patch.zw;
            float2 scale = 1.0 / p.patch.zw;
            float4 a = float4(cavityAt(cavity, p, look.rest - f0, p.mouthLayers.x),
                              cavityAt(cavity, p, look.rest - f1, p.mouthLayers.y),
                              cavityAt(cavity, p, look.rest - f2, p.mouthLayers.z),
                              cavityAt(cavity, p, look.rest - f3, p.mouthLayers.w));
            float4 lips = p.mouth * (1.0 - a);
            float3 face = m0.sample(s, r - f0 * scale).rgb * lips.x + m1.sample(s, r - f1 * scale).rgb * lips.y
                        + m2.sample(s, r - f2 * scale).rgb * lips.z + m3.sample(s, r - f3 * scale).rgb * lips.w;
            float cover = lips.x + lips.y + lips.z + lips.w;
            float inside = dot(p.mouth, a);
            if (p.extras.w > 0.0) {
                float am = cavityAt(cavity, p, look.rest - fm, p.extras.z);
                face = mix(face, smiling.sample(s, r - fm * scale).rgb * (1.0 - am), p.extras.w);
                cover = mix(cover, 1.0 - am, p.extras.w);
                inside = mix(inside, am, p.extras.w);
            }
            float2 box = p.mouthBox.zw - p.mouthBox.xy;
            float4 still = upper.sample(s, (at - p.mouthBox.xy) / box);
            float3 jaw = lower.sample(s, (at + float2(0.0, p.inside.y - p.inside.x) - p.mouthBox.xy) / box).rgb;
            look.colour = mix(face / max(cover, 1e-3), mix(jaw, still.rgb, still.a), inside);
            look.inside = inside;
            if (p.lid > 0.0) {
                float3 halfway = halfShut.sample(s, r - fh * scale).rgb;
                float3 lids = p.lid < 0.5 ? mix(look.colour, halfway, p.lid * 2.0)
                                          : mix(halfway, shut.sample(s, r - fs * scale).rgb, p.lid * 2.0 - 1.0);
                look.colour = mix(look.colour, lids, band);
            }
            return look;
        }

        fragment float4 portraitFragment(FullOut in [[stage_in]], constant PortraitUniforms& p [[buffer(0)]],
                                         texture2d<float> base [[texture(0)]],
                                         texture2d<float> m0 [[texture(1)]], texture2d<float> m1 [[texture(2)]],
                                         texture2d<float> m2 [[texture(3)]], texture2d<float> m3 [[texture(4)]],
                                         texture2d<float> halfShut [[texture(5)]], texture2d<float> shut [[texture(6)]],
                                         texture2d<float> matte [[texture(7)]],
                                         texture2d_array<float> flows [[texture(8)]],
                                         texture2d<float> features [[texture(9)]],
                                         texture2d_array<float> moves [[texture(10)]],
                                         texture2d<float> relief [[texture(11)]],
                                         texture2d<float> smiling [[texture(12)]],
                                         texture2d<float> cavity [[texture(13)]],
                                         texture2d<float> upper [[texture(14)]],
                                         texture2d<float> lower [[texture(15)]],
                                         texture2d_array<float> surface [[texture(16)]],
                                         texture2d<float> skin [[texture(17)]],
                                         texture2d_array<float> rings [[texture(18)]]) {
            constexpr sampler s(filter::linear, address::clamp_to_edge);
            const float3 luma = float3(0.299, 0.587, 0.114);
            float2 uv = in.uv * p.fit.xy + p.fit.zw;
            // The tilt, about the neck, in square units: the picture turns counter-clockwise on the screen.
            float2 d = (uv - p.roll.zw) * float2(p.aspect, 1.0);
            d = float2(p.roll.x * d.x - p.roll.y * d.y, p.roll.y * d.x + p.roll.x * d.y);
            uv = p.roll.zw + d / float2(p.aspect, 1.0);
            if (any(uv < 0.0) || any(uv > 1.0)) { return float4(0.0); }
            // The portrait's own edges fade out: the top of a still cut in the hair, the shoulders.
            float frame = smoothstep(0.0, 0.05, uv.y) * smoothstep(0.0, 0.12, 1.0 - uv.y)
                        * smoothstep(0.0, 0.04, uv.x) * smoothstep(0.0, 0.04, 1.0 - uv.x);
            float2 flow = float2(0.0);
            for (int k = 0; k < 4; k++) {
                if (p.poseWeights[k] > 0.0) { flow += p.poseWeights[k] * flows.sample(s, uv, uint(p.poseLayers[k] + 0.5)).xy; }
            }
            float2 at = uv + flow;

            // The points (§ 8.3): laid on the face at rest, so that they move with it, on the very shape the
            // photograph shows.
            float3 rgb = float3(0.0);
            float alpha = 0.0;
            Look look = lookAt(at, p, s, base, m0, m1, m2, m3, halfShut, shut, smiling, moves, cavity, upper, lower);
            float3 here = look.colour;
            float2 rest = look.rest;
            float lit = saturate(dot(here, luma));
            float person = matte.sample(s, at).r;
            float points = 1.0 - p.realism;
            if (points > 0.0) {
                // The points lie on the face as the 3D heads' lay on their mesh (§ 8.3): on a grid laid over the
                // relief (surface.bin), evenly spread along the surface, so that its rows draw closer where it turns
                // away (the contours, the nose's sides, the eyes' hollows, the lips). Lit as the heads' were: dim and
                // fewer where the face looks at the viewer, brighter and bigger as it turns away. The face's skin keeps
                // most of them, the hair and the clothes fewer, dimmer. The eyes, the brows and the lips, which a
                // relief hardly shows, are dotted along their lines (features.png). Inside an open mouth, none.
                // Around the eyes and the mouth, the heads' mesh ran in loops, as the muscles that close them do:
                // there, the points lie on loops (rings.bin) instead of the grid, a little closer, brighter near
                // the feature.
                float open = 1.0 - look.inside;
                float2 grid = float2(p.aspect, 1.0);
                float2 q = surface.sample(s, rest, 0).rg * p.density;
                float2 qx = dfdx(q), qy = dfdy(q);
                float det = qx.x * qy.y - qx.y * qy.x;
                // Pixels per cell where the face looks at the viewer: the points' size follows the window's.
                float cell = 1.0 / max(p.density * length(float2(dfdx(at.y), dfdy(at.y))), 1e-4);
                float rim = 1.0 - relief.sample(s, rest).b;
                float turned = saturate(rim * 2.0);
                float face = skin.sample(s, rest).r;
                float radius = max(cell * 0.13, 0.8) * (0.65 + 1.1 * turned * turned);

                // The loops: the way outward from the feature's edge (negative within), that edge's length (negative
                // for an eye, which has no loop within), where along the loop as a turn; a loop d outward is 2πd
                // longer than its edge. From the loop's units to the screen's pixels, as the grid's: the way outward
                // and the way along, their Jacobian inverted.
                constexpr sampler z(filter::linear, address::clamp_to_zero);
                float2 within = (rest - p.ringsBox.xy) / (p.ringsBox.zw - p.ringsBox.xy);
                float2 way = rings.sample(z, within, 0).rg;
                float2 circle = rings.sample(z, within, 1).rg;
                float outward = way.x;
                float edgeLength = abs(way.y);
                float turn = fract(atan2(circle.y, circle.x) * (0.5 / M_PI_F) + 1.0);
                float loopLength = edgeLength + 2.0 * M_PI_F * outward;
                float2 turnStep = float2(dfdx(turn), dfdy(turn));
                turnStep -= round(turnStep);
                float2 outStep = float2(dfdx(outward), dfdy(outward));
                float2 alongStep = turnStep * loopLength;
                float ringDet = alongStep.x * outStep.y - alongStep.y * outStep.x;
                float across = 0.85 / p.density, along = 0.45 / p.density;
                float reach = (way.y < 0.0 ? 0.05 : 0.065) - 0.5 * across;
                // Where the loops take the grid's place; none where the turn jumps, between the lips' two sides.
                float loops = way.y != 0.0 && !(way.y < 0.0 && outward < 0.0)
                            ? 1.0 - smoothstep(reach - across, reach, outward) : 0.0;
                float ringLight = 0.0;
                float k = floor(outward / across);
                float atLoop = (k + 0.5) * across;
                if (loops > 0.0 && atLoop < reach && abs(ringDet) > 1e-12 && max(abs(turnStep.x), abs(turnStep.y)) < 0.05) {
                    float n = max(6.0, round(max(edgeLength + 2.0 * M_PI_F * atLoop, 0.0) / along));
                    float j = floor(turn * n);
                    float2 v = float2((turn - (j + 0.5) / n) * loopLength, outward - atLoop);
                    float2 px = float2(outStep.y * v.x - alongStep.y * v.y, alongStep.x * v.y - outStep.x * v.x) / ringDet;
                    float seed = hash2(float2(j, k * 7.0 + floor(rest.x * 2.0) * 13.0 + (way.y < 0.0 ? 3.0 : 0.0)));
                    float near = 1.0 - 0.4 * saturate(atLoop / reach);
                    ringLight = step(seed, 0.93) * (1.0 - smoothstep(radius - 0.6, radius + 0.6, length(px)))
                              * (0.38 + 0.4 * smoothstep(0.05, 0.4, rim)) * near * (0.35 + 0.65 * face)
                              * (0.7 + 0.6 * fract(seed * 7.13) + 0.1 * sin(p.time * 2.3 + seed * 6.28)) * loops;
                }

                float light = 0.0;
                if (abs(det) > 1e-9) {
                    float2 cell0 = floor(q);
                    float best = 1e9;
                    float2 nearestCell = cell0;
                    for (int j = -1; j <= 1; j++) {
                        for (int i = -1; i <= 1; i++) {
                            float2 c = cell0 + float2(i, j);
                            float2 d = q - (c + 0.5 + 0.3 * (float2(hash2(c), hash2(c + 17.31)) - 0.5));
                            // From the grid's units to the screen's pixels: the grid's own Jacobian, inverted.
                            float2 px = float2(qy.y * d.x - qy.x * d.y, qx.x * d.y - qx.y * d.x) / det;
                            if (dot(px, px) < best) { best = dot(px, px); nearestCell = c; }
                        }
                    }
                    bool kept = hash2(nearestCell + 9.1) < 0.55 + 0.45 * smoothstep(0.0, 0.4, rim)
                             && hash2(nearestCell + 5.3) < 0.3 + 0.7 * face;
                    if (kept) {
                        float twinkle = hash2(nearestCell + 3.7);
                        light = (1.0 - smoothstep(radius - 0.6, radius + 0.6, sqrt(best)))
                              * (0.09 + 0.5 * smoothstep(0.05, 0.4, rim)) * (0.35 + 0.65 * face)
                              * (0.7 + 0.6 * twinkle + 0.1 * sin(p.time * 2.3 + twinkle * 6.28));
                    }
                }
                light = max(light * (1.0 - loops), ringLight);
                float2 l = rest * grid * p.lines;
                float fine = max(length(fwidth(l)), 1e-4);
                float2 lineCell = floor(l);
                float best = 1e9;
                float seed = 0.0;
                for (int j = -1; j <= 1; j++) {
                    for (int i = -1; i <= 1; i++) {
                        float2 c = lineCell + float2(i, j);
                        float3 f = features.sample(s, (c + 0.5) / (grid * p.lines)).rgb;
                        if (f.b < 0.85 || hash2(c + 9.1) > f.b - 0.1) { continue; }
                        float2 o = (f.rg * 2.0 - 1.0) * 0.02 * grid * p.lines;
                        if (dot(o, o) > 0.25) { continue; }
                        float2 v = l - (c + 0.5 + o);
                        if (dot(v, v) < best) { best = dot(v, v); seed = hash2(c + 3.7); }
                    }
                }
                // At least a pixel and a half wide, whatever the window.
                float dotRadius = max(0.2, 0.75 / max(cell * p.density / p.lines, 1e-4));
                light = max(light, (1.0 - smoothstep(dotRadius - fine, dotRadius + fine, sqrt(best))) * 0.75
                                   * (0.7 + 0.6 * seed + 0.1 * sin(p.time * 2.3 + seed * 6.28)));
                light *= (0.6 + 0.8 * lit) * open * smoothstep(0.1, 0.5, person) * (0.8 + 0.4 * p.glow) * points;
                rgb = p.colour.rgb * light;
                alpha = saturate(light);
            }

            // The photograph, rising with the realism: in the hologram's colour first, then in its own.
            if (p.realism > 0.0) {
                float3 tinted = p.colour.rgb * lit * 1.4;
                float3 photo = mix(tinted, here, smoothstep(0.15, 0.9, p.realism));
                float cover = person * p.realism;
                rgb = photo * cover + rgb * (1.0 - cover);
                alpha = cover + alpha * (1.0 - cover);
            }
            return float4(rgb, alpha) * (p.opacity * frame);
        }

        fragment float4 compositeFragment(FullOut in [[stage_in]], texture2d<float> scene [[texture(0)]],
                                          constant Uniforms& u [[buffer(1)]]) {
            constexpr sampler s(filter::linear, address::clamp_to_zero);
            float2 uv = in.uv;
            float slice = floor(uv.y * 28.0);
            float jump = step(0.75, hash(slice * 7.13 + floor(u.time * 24.0))) * (hash(slice + u.time) - 0.5);
            uv.x += u.glitch * jump * 0.06;
            float4 c = scene.sample(s, uv);
            if (u.glitch > 0.01) {
                c.r = scene.sample(s, uv + float2(0.007 * u.glitch, 0.0)).r;
                c.b = scene.sample(s, uv - float2(0.007 * u.glitch, 0.0)).b;
            }
            float4 halo = float4(0.0);
            float2 texel = 1.0 / u.viewport;
            for (int k = 0; k < 12; k++) {
                float angle = float(k) * 0.5236;
                float2 direction = float2(cos(angle), sin(angle));
                halo += scene.sample(s, uv + direction * texel * 5.0);
                halo += scene.sample(s, uv + direction * texel * 13.0) * 0.6;
            }
            halo /= 19.2;
            // The hologram's layers fade as the face becomes real (§ 8.3).
            float hologram = 1.0 - u.realism;
            float4 col = c + halo * (0.8 + 0.6 * u.glow) * hologram * u.halo;

            float line = mix(1.0, 0.76 + 0.24 * step(0.5, fract(in.position.y / 3.0)), hologram * u.scanlines);
            float bandAt = fract(u.time / 5.0) * 1.4 - 0.2;
            float band = exp(-pow((uv.y - bandAt) * 10.0, 2.0));
            col.rgb *= line * mix(1.0, u.flicker, hologram);
            col.rgb += u.colour.rgb * band * 0.2 * saturate(col.a) * hologram * u.scanlines;

            if (u.projector > 0.5 && hologram > 0.0) {
                float2 p = (in.uv - float2(0.5, 0.94)) * float2(1.0, 4.5);
                float plinth = exp(-pow(length(p) - 0.15, 2.0) * 1200.0) * 0.5 + exp(-dot(p, p) * 25.0) * 0.22;
                float width = mix(0.12, 0.4, saturate((0.94 - in.uv.y) / 0.8));
                float beam = saturate(1.0 - abs(in.uv.x - 0.5) / width) * saturate((in.uv.y - 0.15) / 0.79) * 0.09;
                col.rgb += u.colour.rgb * (plinth + beam) * hologram;
                col.a = max(col.a, (plinth + beam) * hologram);
            }
            float alpha = saturate(max(col.a, max(col.r, max(col.g, col.b))));
            if (u.backdrop > 0.5) {
                float2 local = float2(in.position.x, u.viewport.y - in.position.y);
                float2 q = (u.screen.xy + local) / u.screen.w;
                float3 behind = night(q, u.screen.z / u.screen.w, u.time, int(u.backdrop + 0.5));
                return float4(col.rgb + behind * (1.0 - alpha), 1.0);
            }
            float3 rgb = col.rgb + u.background.rgb * u.background.a * (1.0 - alpha);
            return float4(rgb, alpha + u.background.a * (1.0 - alpha));
        }
        """
}
