@vs vs
layout(binding=0) uniform vs_params {
	vec4 framesize;
	vec2 texsize;
};

in vec4 pos;
in vec4 src;
in vec4 rc;
in vec4 p0;
in vec4 p1;
in vec4 p2;
in vec4 p3;
in vec4 p4;
in vec4 p5;
in vec4 p6;
in vec4 p7;
in uint mode;

out vec2 uv;
out float sideDepth;
flat out vec4 qs;
flat out vec4 qr;
flat out vec2 qz;
flat out vec4 f0;
flat out vec4 f1;
flat out vec4 f2;
flat out vec4 f3;
flat out vec4 f4;
flat out vec4 f5;
flat out vec4 f6;
flat out vec4 f7;
flat out uint kind;

const float RISE = 43.47767245;
vec2 iso(vec2 q, float z) {
	return vec2(35.5*(q.x-q.y), 17.75*(q.x+q.y)-RISE*z);
}
vec2 turn(vec2 q) {
	return vec2(p7.x*q.x - p7.y*q.y, p7.y*q.x + p7.x*q.y);
}

void main() {
	sideDepth = 0.;
	qs = src;
	qr = rc;
	qz = pos.zw;
	f0 = p0; f1 = p1; f2 = p2; f3 = p3;
	f4 = p4; f5 = p5; f6 = p6; f7 = p7;
	kind = mode;
	uint flags = mode >> 8;
	vec2 xy;
	if ((flags & 16384u) != 0u) {
		// Look up a stack from this frame. Each tile in the cache is 256 x 288.
		int index = int(pos.z) / 256;
		float layers = mod(pos.z, 256.);
		vec2 wh = floor(.5 + vec2(rc.x / 16.0, rc.y / ceil(layers / 8.0)));
		float r = ceil(length(max(rc.zw, wh-rc.zw)+1.) * 50.205 / pos.w) + 3.;
		vec2 origin = vec2(128 + 256 * (index % 8), 204 + 288 * (index / 8));
		vec2 c = vec2(gl_VertexIndex & 1, gl_VertexIndex >> 1);
		vec2 d = mix(vec2(-r, -ceil(r*.5 + RISE*layers/pos.w)), vec2(r, ceil(r*.5)), c);
		uv = d + origin;
		xy = floor(pos.xy + vec2(.5, .5 - RISE*src.z/pos.w)) + d;
		qs.w = 1.0 / pos.w;
		qz = wh;
	} else if ((flags & 256u) != 0u) {
		// One instance per building. Six vertices / slice, eight slices per atlas row.
		int layer = gl_VertexIndex / 6;
		int vi = gl_VertexIndex % 6;
		int idx = vi < 3 ? vi : 6 - vi;
		vec2 c = vec2(idx & 1, idx >> 1);
		float z = float(layer) + src.z + 0.5;
		vec2 wh = floor(.5 + vec2(rc.x / 16.0, rc.y / ceil(pos.z / 8.0)));
		qs.xy += vec2(layer % 8, layer / 8) * wh * vec2(2,1);
		qs.z = z / pos.w;
		qs.w = 1.0 / pos.w;
		qr.z = float(layer);
		qz = wh;
		uv = c * (wh + 2.0) - 1.0;
		if ((mode & 255u) == 7u) {
			// One conservative rectangle per row of eight layers, with a
			// one-texel guard for the subpixel samples in sampleLayer.
			int row = layer / 8;
			vec4 bounds = row < 4 ? p0 : row < 8 ? p1 : row < 12 ? p2 : row < 16 ? p3 : p4;
			int box = int(bounds[row & 3]);
			vec2 lo = 2.*vec2(box & 63, (box >> 6) & 63);
			vec2 hi = 2.*vec2((box >> 12) & 63, (box >> 18) & 63);
			uv = box == 0 ? vec2(0.) : mix(lo-1.,min(hi,wh)+1.,c);
		}
		vec2 q = (uv - rc.zw) * vec2(1,-1) / pos.w;
		// Wind is a displacement in the world, driven by the same clock in all passes.
		if ((flags & 8192u) != 0u) {
			float sway = sin(p6.x*2.1 + src.z*0.77) + .4*sin(4.3*p6.x + z*.09);
			q.x += sway * smoothstep(0., 0.35, float(layer)/pos.w) * .022;
		}
		xy = pos.xy + iso(turn(q), qs.z) * p7.z;
		xy.y -= floor(float(layer)/18.0) * p7.w;
		if (float(layer) >= min(pos.z, p6.w)) xy = vec2(-10.0);
	} else {
		vec2 c = vec2(gl_VertexIndex & 1, gl_VertexIndex >> 1);
		if ((flags & 3584u) != 0u) {
			vec2 q = c - 0.5;
			float z = (flags & 1024u) != 0u ? -0.46 : 0.0;
			if ((flags & 2048u) != 0u) {
				int side = int(flags >> 12);
				q = side < 2 ? vec2(side==0 ? .5 : -.5, q.x) : vec2(q.x, side==2 ? .5 : -.5);
				sideDepth = c.y;
				z = -0.49*c.y;
			}
			xy = pos.xy + iso(turn(q), z);
			uv = q;
			qr.zw = pos.zw;
			// The tile sheet has 142-pixel columns. Rows have varying heights.
			int tile = int(src.z);
			qs.xy += vec2(float(tile & 15) * p5.w, (tile >> 4) & 2047);
			qs.z = 0.;
			qz = vec2(p5.w * .5, tile >> 15);
		} else {
			uv = c * ((mode & 255u) == 0u ? vec2(0.0) : pos.zw);
			xy = pos.xy + uv;
		}
	}
	gl_Position = vec4(xy * framesize.xy + framesize.zw, 0.0, 1.0);
}
@end

@block common
layout(binding=0) uniform texture2D t0;
layout(binding=0) uniform sampler smp;

in vec2 uv;
in float sideDepth;
flat in vec4 qs;
flat in vec4 qr;
flat in vec2 qz;
flat in vec4 f0;
flat in vec4 f1;
flat in vec4 f2;
flat in vec4 f3;
flat in vec4 f4;
flat in vec4 f5;
flat in vec4 f6;
flat in vec4 f7;
flat in uint kind;

const uint DROP = 6u;
const uint CACHE = 7u;
const uint LAMP = 8u;
const uint LIT = 9u;
const uint BRIGHT = 10u;
const uint BLUR_H = 11u;
const uint BLUR_V = 12u;
const uint GRADE = 13u;

// Per-draw flags in (kind >> 8) — TILE=8 matches lit.c
const uint F_GATE = 1u;
const uint F_TREE = 2u;
const uint F_CHAR = 4u;
const uint F_TILE = 8u;
const uint F_LOW_PLANT = 16u;
const uint F_FLOOR = 32u;
const uint F_STAIR_GVEG = 64u;
const uint F_CUSTOM = 128u;

// Packed alb.a bits: low 4 bits = mat_id (1..11), high 4 bits = flags
const uint A_GATE = 16u;
const uint A_TREE = 32u;
const uint A_LOW_PLANT = 64u;
const uint A_FLOOR = 128u;

// Packed emi.a bits
const uint E_CHAR = 1u;
const uint E_CUSTOM = 2u;
const uint E_STAIR_GVEG = 4u;

// Material IDs
const uint MAT_WOOD = 1u;
const uint MAT_STONE = 2u;
const uint MAT_ROOF = 3u;
const uint MAT_PLASTER = 4u;
const uint MAT_LEAF = 5u;
const uint MAT_WATER = 6u;
const uint MAT_CLOTH = 7u;
const uint MAT_METAL = 8u;
const uint MAT_EARTH = 9u;
const uint MAT_PETAL = 10u;
const uint MAT_SKIN = 11u;

const vec2 RES = vec2(800.0, 450.0);
const vec2 HRES = vec2(400.0, 225.0);
const float RISE = 43.47767245;
const vec3 BG = vec3(17.0, 26.0, 39.0) / 255.0;
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
const vec3 COOL = vec3(0.80, 0.90, 1.28);
const vec3 WARM = vec3(1.25, 1.10, 0.62);

const int BAYER[16] = int[16](
	0, 8, 2, 10,
	12, 4, 14, 6,
	3, 11, 1, 9,
	15, 7, 13, 5
);

vec4 fetch(texture2D t, ivec2 p) {
	return texelFetch(sampler2D(t, smp), p, 0);
}

int byte(float v) {
	return int(v * 255.0 + 0.5);
}

int depth(float z) {
	return max(1, int(clamp((z + 2.0) / 6.5, 0.0, 1.0) * 65535.0));
}

float zof(int d) {
	return float(d) / 65535.0 * 6.5 - 2.0;
}

vec3 rgb2hsv(vec3 c) {
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float d = mx - mn;
	float h = 0.0;
	if (d > 1e-5) {
		if (mx == c.r) h = mod((c.g - c.b) / d, 6.0);
		else if (mx == c.g) h = (c.b - c.r) / d + 2.0;
		else h = (c.r - c.g) / d + 4.0;
		h *= 60.0;
		if (h < 0.0) h += 360.0;
	}
	float s = mx > 1e-6 ? d / mx : 0.0;
	return vec3(h, s, mx);
}

@end

@block slices
// Project each stack once per visible model. Store the winning voxel for all its placements.
vec3 sampleLayer() {
	ivec2 coord = ivec2(0);
	vec2 ray = 1.224744871 * vec2(f7.x + f7.y, f7.y - f7.x);
	int hit = 5;
	for (int i=0; i<5; ++i) {
		float offset = (2.0-float(i))*.247;
		coord = ivec2(floor(uv + ray * offset));
		if (any(lessThan(coord,ivec2(0))) || any(greaterThanEqual(coord,ivec2(qz)))) continue;
		ivec2 p = ivec2(qs.xy + .5) + coord * ivec2(2,1);
		vec4 normal = fetch(t0,p+ivec2(1,0));
		if (normal.a > .01) { hit=i; break; }
	}
	return vec3(vec2(coord),float(hit));
}
@end

@fs stack_fs
@include_block common
@include_block slices
out vec4 frag_color;
void main() {
	vec3 hit = sampleLayer();
	if (hit.z == 5.) discard;
	frag_color = vec4(hit.xy, qr.z, hit.z+1.) / 255.;
}
@end

@fs surface_fs
@include_block common
layout(binding=3) uniform texture2D t3;
layout(binding=4) uniform texture2D t4;
@include_block slices
layout(location=0) out vec4 height_flags;
layout(location=1) out vec4 albedo;
layout(location=2) out vec4 normal;
layout(location=3) out vec4 emission;
void main() {
	uint flags = kind >> 8;
	ivec2 frag = ivec2(gl_FragCoord.xy);
	vec4 alb, nr;
	vec3 em;
	float z;
	uint mat_id;
	if ((flags & (256u | 16384u)) != 0u) {
		ivec2 p;
		if ((flags & 16384u) != 0u) {
			vec4 hit = (flags & 8192u)!=0u ? fetch(t4, ivec2(uv)) : fetch(t3, ivec2(uv));
			ivec4 cell = ivec4(hit*255. + .5);
			if (cell.w == 0) discard;
			ivec2 q = ivec2(cell.z % 8, cell.z / 8) * ivec2(qz + .5) + cell.xy;
			p = ivec2(qs.xy + .5) + q * ivec2(2,1);
			z = (qs.z + float(cell.z) + .5 + (3.-float(cell.w))*.247) * qs.w;
			// Cut away only obstructions in front of the hero. Dither
			// the transition so a narrow gate never hides the player.
			vec2 delta = vec2(frag) - f6.yz;
			vec2 e = (delta + vec2(0.,24.)) / vec2(23.,35.);
			if ((flags & F_STAIR_GVEG)==0u && z > f5.x + max(0.,-delta.y/RISE) + .04 &&
				dot(e,e) < .65+.035*float(BAYER[(frag.x&3)+4*(frag.y&3)])) discard;

			nr = fetch(t0,p+ivec2(1,0));
		} else {
			vec3 hit = sampleLayer();
			if (hit.z == 5.) discard;
			ivec2 q = ivec2(hit.xy);
			p = ivec2(qs.xy + .5) + q * ivec2(2,1);
			z = qs.z + (2.-hit.z)*.247*qs.w;
			nr = fetch(t0, p+ivec2(1,0));
		}
		alb = fetch(t0,p);
		mat_id = uint(byte(alb.a)) & 15u;
		int kindE = byte(alb.a) >> 4;
		em = vec3(0);
		if (mat_id == MAT_WATER) {
			float phase = fract(z*5.21 + dot(vec2(p)-qs.xy,vec2(.0355,.034)));
			int seed = int(phase*65535. + .5);
			alb.rgb = vec3(float(seed >> 8),float(seed & 255),0.)/255.;
			em = vec3(0,18,22)/255.;
		} else if (kindE==1) {
			em = vec3(97,80,52)/255.0;
		} else if (kindE==2) {
			em = vec3(147,44,12)/255.0;
		} else if (kindE==3) {
			em = vec3(34,22,8)/255.0;
		}
	} else if ((flags & F_CHAR) != 0u) {
		ivec2 p = ivec2(qs.xy+f5.yz) + ivec2(floor(uv));
		alb = fetch(t0,p);
		if (alb.a < .5) discard;
		z = qs.z + max(0.0, 62.0-uv.y)/RISE + .085;
		vec3 hsv = rgb2hsv(alb.rgb);
		if (hsv.y < 0.25 && hsv.z < 0.45) mat_id = MAT_METAL;
		else if (hsv.x < 40.0 && hsv.y > 0.15 && hsv.y < 0.55 && hsv.z > 0.70) mat_id = MAT_SKIN;
		else mat_id = MAT_CLOTH;
		nr = vec4(fetch(t0,p+ivec2(512,0)).rgb,168.0/255.0);
		em = vec3(0);
	} else {
		vec2 tex = uv;
		bool ground = (flags & 3584u) != 0u;
		bool side = (flags & 2048u) != 0u;
		float gz = (flags & 1024u) != 0u ? -.46 : 0.0;
		int edge = int(flags >> 12);
		if (ground) {
			vec2 q = uv;
			if (side) {

				// Use the second, independent coordinate for the depth down a cliff.
				gz = -0.49 * sideDepth;
				if (edge < 2) q.x=.491; else q.y=.491;
			}
			tex = qr.zw + vec2((q.x-q.y)*35.5,(q.x+q.y)*17.75-RISE*gz);
		}
		ivec2 p = ivec2(qs.xy) + clamp(ivec2(floor(tex)),ivec2(0),ivec2(qz)-1);
		alb = fetch(t0,p);
		if (ground && alb.a < .5) {
			tex = qr.zw + vec2((uv.x-uv.y)*35.5*.93,(uv.x+uv.y)*17.75*.93-RISE*gz);
			p = ivec2(qs.xy) + clamp(ivec2(floor(tex)),ivec2(0),ivec2(qz)-1);
			alb = fetch(t0,p);
		}
		if (alb.a < .5) discard;
		vec4 h = fetch(t0,p+ivec2(0,int(qz.y)));
		z = float(byte(h.r)*256 + byte(h.g) - 32768)/8192.0;
		if (ground) z = side ? gz : max(gz,z);
		z += qs.z;
		mat_id = uint(byte(h.b)) & 15u;
		nr = fetch(t0,p+ivec2(int(qz.x),0));
		if (edge==1) nr.r = 1.0 - nr.r;
		if (edge==3) nr.g = 1.0 - nr.g;
		if (side && mat_id != MAT_WATER) {
			float lip = sideDepth * 21.3;
			vec3 daub = vec3(104,114,136);
			if (lip < 2.0) daub = vec3(167,138,111);
			else if (lip < 3.3) daub = vec3(120,97,90);
			else if (lip < 4.) daub = vec3(114,113,131);
			else if (lip > 19.5) daub = vec3(98,105,125);
			alb.rgb = daub / 255.;
			nr = vec4(edge<2 ? vec3(edge==0 ? 1.:0.,.5,.5) : vec3(.5,edge==2 ? 1.:0.,.5), .42);
			mat_id = MAT_STONE;
		}
		em = fetch(t0,p+ivec2(qz)).rgb;
	}

	// The same quantized height drives the depth test and all later lookups.
	// Equal heights keep the last placement, including alpha-tested cutaways.
	int d = depth(z);
	gl_FragDepth = float(d) / 65535.;
	uint hi = ((flags & 3u) << 4) | ((flags & 48u) << 2);
	if ((flags & 2048u) != 0u) hi |= A_GATE;
	if ((flags & 20224u) != 0u) {
		vec2 a = nr.xy - .5;
		nr.xy = .5 + vec2(f7.x*a.x-f7.y*a.y, f7.y*a.x+f7.x*a.y);
	}
	uint ef = ((flags & 4u)>>2) | ((flags & 128u)>>6) | ((flags & 64u)>>4);
	if (dot(floor(em*255.+.5),vec3(1.)) > 30.) ef |= 8u;
	albedo = vec4(alb.rgb,float(mat_id | hi)/255.);
	normal = nr;
	emission = vec4(em,float(ef)/255.);
	height_flags = vec4(float(d >> 8), float(d & 255), float(mat_id | hi), float(ef))/255.;
}
@end

@fs fs
@include_block common
layout(binding=1) uniform texture2D t1;
layout(binding=2) uniform texture2D t2;
layout(binding=3) uniform texture2D t3;
layout(binding=4) uniform texture2D t4;
layout(binding=5) uniform texture2D t5;
layout(binding=6) uniform texture2D t6;
layout(binding=7) uniform texture2D t7;
out vec4 frag_color;

// The first attachment packs both bytes of height and the two sets of material flags.
int unpackDepth(vec4 v) {
	return int(dot(v.rg,vec2(65280.,255.))+.5);
}
int stored(ivec2 p) {
	return unpackDepth(fetch(t1,p));
}

vec3 enc_hdr(vec3 c) {
	vec3 x = max(c, vec3(0.0));
	return sqrt(x / (1.0 + x));
}

vec3 dec_hdr(vec3 c) {
	vec3 x = clamp(c, vec3(0.0), vec3(0.996));
	vec3 s = x * x;
	return s / max(vec3(1e-4), 1.0 - s);
}

vec3 hsv2rgb(float h, float s, float v) {
	float hh = mod(h, 360.0) / 60.0;
	if (hh < 0.0) hh += 6.0;
	int i = int(floor(hh)) % 6;
	float f = hh - floor(hh);
	float p = v * (1.0 - s);
	float q = v * (1.0 - s * f);
	float t = v * (1.0 - s * (1.0 - f));
	if (i == 0) return vec3(v, t, p);
	if (i == 1) return vec3(q, v, p);
	if (i == 2) return vec3(p, v, t);
	if (i == 3) return vec3(p, q, v);
	if (i == 4) return vec3(t, p, v);
	return vec3(v, p, q);
}

float toward_hue(float h, float goalHue, float amt) {
	float d = mod(goalHue - h + 540.0, 360.0) - 180.0;
	return h + clamp(amt, -abs(d), abs(d)) * sign(d);
}

// Returns vec4(dh, sat_mult, sat_add, val_mult) for exact v6 4-step material palette ramps
vec4 mat_ramp(uint mat, int step) {
	if (mat == MAT_WOOD) {
		if (step == 0) return vec4(6.0, 1.06, 0.010, 0.87);
		if (step == 1) return vec4(3.0, 1.03, 0.005, 0.96);
		if (step == 2) return vec4(0.0, 1.00, 0.000, 1.07);
		return vec4(-6.0, 0.96, 0.000, 1.13);
	}
	if (mat == MAT_STONE) {
		if (step == 0) return vec4(12.0, 1.14, 0.032, 0.72);
		if (step == 1) return vec4(6.0, 1.06, 0.016, 0.88);
		if (step == 2) return vec4(0.0, 1.00, 0.000, 1.03);
		return vec4(-4.0, 0.84, 0.000, 1.19);
	}
	if (mat == MAT_ROOF) {
		if (step == 0) return vec4(8.0, 1.12, 0.020, 0.85);
		if (step == 1) return vec4(4.0, 1.06, 0.010, 0.95);
		if (step == 2) return vec4(0.0, 1.00, 0.000, 1.08);
		return vec4(-10.0, 0.68, 0.000, 1.44);
	}
	if (mat == MAT_PLASTER) {
		if (step == 0) return vec4(4.0, 1.00, 0.045, 0.88);
		if (step == 1) return vec4(2.0, 1.00, 0.020, 0.96);
		return vec4(0.0, 1.00, 0.000, 1.05);
	}
	if (mat == MAT_LEAF) {
		if (step == 0) return vec4(14.0, 1.14, 0.020, 0.78);
		if (step == 1) return vec4(5.0, 1.08, 0.015, 0.93);
		if (step == 2) return vec4(-3.0, 1.03, 0.005, 1.10);
		return vec4(-14.0, 0.95, 0.018, 1.25);
	}
	if (mat == MAT_PETAL) {
		if (step == 0) return vec4(16.0, 1.16, 0.030, 0.76);
		if (step == 1) return vec4(6.0, 1.08, 0.015, 0.92);
		if (step == 2) return vec4(0.0, 1.02, 0.000, 1.09);
		return vec4(-10.0, 0.92, 0.010, 1.24);
	}
	if (mat == MAT_WATER) {
		if (step == 0) return vec4(6.0, 1.05, 0.015, 0.88);
		if (step == 1) return vec4(3.0, 1.02, 0.005, 0.97);
		if (step == 2) return vec4(0.0, 1.00, 0.000, 1.08);
		return vec4(0.0, 0.30, 0.000, 1.50);
	}
	if (mat == MAT_CLOTH) {
		if (step == 0) return vec4(6.0, 1.08, 0.015, 0.85);
		if (step == 1) return vec4(3.0, 1.04, 0.010, 0.95);
		return vec4(0.0, 1.00, 0.000, 1.08);
	}
	if (mat == MAT_SKIN) {
		if (step == 0) return vec4(5.0, 1.04, 0.010, 0.88);
		if (step == 1) return vec4(2.0, 1.02, 0.005, 0.97);
		return vec4(0.0, 1.00, 0.000, 1.08);
	}
	if (mat == MAT_METAL) {
		if (step == 0) return vec4(8.0, 1.06, 0.010, 0.82);
		if (step == 1) return vec4(4.0, 1.02, 0.005, 0.94);
		if (step == 2) return vec4(0.0, 1.00, 0.000, 1.08);
		return vec4(-10.0, 0.55, 0.000, 1.55);
	}
	// MAT_EARTH and default
	if (step == 0) return vec4(6.0, 1.06, 0.015, 0.87);
	if (step == 1) return vec4(3.0, 1.03, 0.008, 0.96);
	return vec4(0.0, 1.00, 0.000, 1.07);
}

// Material-aware 2D pixel shadow tint (warm chestnut on wood, warm ochre on earth, deep pine on grass, cool slate on stone!)
vec3 mat_shadow_tint(uint mat, vec3 tod_tint) {
	vec3 msh;
	if (mat == MAT_WOOD) msh = vec3(0.58, 0.45, 0.41);
	else if (mat == MAT_EARTH) msh = vec3(0.60, 0.51, 0.46);
	else if (mat == MAT_LEAF || mat == MAT_PETAL) msh = vec3(0.51, 0.64, 0.68);
	else if (mat == MAT_WATER) msh = vec3(0.68, 0.76, 0.90);
	else msh = vec3(0.58, 0.64, 0.80);
	return mix(msh, tod_tint, 0.50);
}

// Compute height-proportional 3D cast shadow (R) + grounded Contact AO (G) in Pass 6 (DROP, 800x450).
// Test four consecutive ray samples together. Empty intervals need no material lookup.
vec4 shadowTap(ivec2 p) {
	ivec2 q = clamp(p,ivec2(0),ivec2(RES)-1);
	return all(equal(p,q)) ? fetch(t1,q) : vec4(0.);
}
float blocker(vec4 cell, float zq, float z, float dz, bool is_floor, bool is_rec) {
	float ray = z + dz;
	float shade = 0.;
	if (zq >= ray - .020 && zq <= ray + .56 && zq > z + .022) {
		uint a = uint(byte(cell.z));
		uint e = uint(byte(cell.w));
		if ((a & A_TREE) != 0u) {
			if (zq <= ray + .34 && zq > z + .14) shade = .88;
		} else if ((a & A_LOW_PLANT) != 0u) {
			if (is_floor && dz <= .65 && zq >= ray - .012 && zq <= ray + .09) shade = .78;
		} else if ((e & E_CHAR) != 0u) {
			if (is_rec && zq <= ray + .09) shade = .96;
		} else {
			bool roof = (a & 15u) == MAT_ROOF;
			bool allow = is_rec || ((roof || dz >= .22) && zq > z + .18);
			if (allow && zq > z + .030 && zq >= ray - .012 &&
				((roof && ray >= .32) || zq <= ray + .16)) shade = 1.;
		}
	}
	return shade;
}

vec2 trace_2d_shadow_and_ao(ivec2 frag, float z, uint alb_a, uint emi_a, vec2 ray_uv, float max_h) {
	uint mat = alb_a & 15u;
	bool is_floor = (alb_a & A_FLOOR) != 0u;
	bool is_tree = (alb_a & A_TREE) != 0u;
	bool is_char = (emi_a & E_CHAR) != 0u;
	bool is_rec = is_floor || ((emi_a & E_STAIR_GVEG) != 0u);

	float cast_sh = 0.0;
	float ao = 0.0;

	if (!is_tree && !is_char && max_h > 0.1) {
		float dz = .036;
		for (int i = 0; i < 96; i += 4) {
			float stepZ = i < 60 ? .016 : .030;
			vec4 t;
			t.x = dz;
			t.y = t.x + stepZ;
			t.z = t.y + stepZ;
			t.w = t.z + stepZ;
			dz = t.w + stepZ;
			ivec2 p = frag + ivec2(floor(ray_uv*t.x+.5));
			if (any(lessThan(p,ivec2(0))) || any(greaterThanEqual(p,ivec2(RES)))) break;
			vec4 a = fetch(t1,p);
			vec4 b = shadowTap(frag + ivec2(floor(ray_uv*t.y+.5)));
			vec4 c = shadowTap(frag + ivec2(floor(ray_uv*t.z+.5)));
			vec4 d = shadowTap(frag + ivec2(floor(ray_uv*t.w+.5)));
			vec4 h = vec4(zof(unpackDepth(a)),zof(unpackDepth(b)),zof(unpackDepth(c)),zof(unpackDepth(d)));
			if (all(lessThan(h, z+t-.020)) || all(greaterThan(h, z+t+.56))) continue;
			float u = max(blocker(a,h.x,z,t.x,is_floor,is_rec),blocker(b,h.y,z,t.y,is_floor,is_rec));
			float v = max(blocker(c,h.z,z,t.z,is_floor,is_rec),blocker(d,h.w,z,t.w,is_floor,is_rec));
			cast_sh = max(cast_sh,max(u,v));
			if (cast_sh >= 1.) break;
		}
	}

	// 2. Grounded Contact AO (nestles every wall, stair, boulder, crate, railing & plant seam cleanly into the ground!)
	if (is_rec) {
		const ivec2 offs[8] = ivec2[8](
			ivec2(0, -1), ivec2(-1, 0), ivec2(1, 0), ivec2(0, 1),
			ivec2(-1, -1), ivec2(1, -1), ivec2(0, -2), ivec2(-2, 0)
		);
		const float wts[8] = float[8](0.56, 0.46, 0.30, 0.22, 0.42, 0.28, 0.28, 0.22);
		for (int k = 0; k < 8; k++) {
			ivec2 q = frag + offs[k];
			if (q.x < 0 || q.y < 0 || q.x >= int(RES.x) || q.y >= int(RES.y)) continue;
			vec4 cell = fetch(t1,q);
			int dq = unpackDepth(cell);
			if (dq == 0) continue;
			uint qa = uint(byte(cell.z));
			uint qe = uint(byte(cell.w));
			if ((qa & A_TREE) != 0u || (qe & E_CHAR) != 0u) continue;
			float dz = zof(dq) - z;
			bool q_low = (qa & A_LOW_PLANT) != 0u;
			if (q_low) {
				if (is_floor && dz > 0.015) ao = max(ao, wts[k] * 0.72);
			} else if (dz > 0.09) {
				ao = max(ao, wts[k]);
			}
		}
	}

	// 3. Crisp under-eave contact shadow on vertical walls directly beneath overhanging roof tiles (1..5 px)
	bool is_wall_face = !is_floor && !is_tree && !is_char && (mat == MAT_PLASTER || mat == MAT_WOOD || mat == MAT_STONE);
	if (is_wall_face) {
		for (int dy = 1; dy <= 5; dy++) {
			ivec2 q = frag - ivec2(0, dy);
			if (q.y < 0) continue;
			vec4 cell = fetch(t1,q);
			uint qmat = uint(byte(cell.z)) & 15u;
			if (qmat == MAT_ROOF) {
				int dq = unpackDepth(cell);
				if (dq != 0 && zof(dq) > z + 0.05) {
					ao = max(ao, dy <= 2 ? 0.78 : (dy <= 4 ? 0.50 : 0.28));
				}
			}
		}
	}

	if (mat == MAT_WATER) {
		cast_sh *= 0.28;
		ao *= 0.35;
	}
	return vec2(cast_sh, ao);
}

float gauss(float x, float s) {
	return exp(-x * x / (2.0 * s * s)) / s;
}

void main() {
	uint m = kind & 255u;
	ivec2 frag = ivec2(gl_FragCoord.xy);

	// --- Pass 6: DROP (800x450 full-scene height-proportional cast shadow + Contact AO, plus character foot shadow) ---
	if (m == DROP) {
		vec4 surface = fetch(t1,frag);
		int d = unpackDepth(surface);
		if (d == 0)
			discard;
		uint alb_a = uint(byte(surface.z));
		uint emi_a = uint(byte(surface.w));
		float z = zof(d);
		// Full-screen height-proportional shadow raymarch + Contact AO (PUT)
		// A world-space shadow mask keeps the projection on the lower
		// plane even where the occluder is outside the screen. One
		// channel per time of day, at 32 samples per terrain cell.
		bool flatTile = (alb_a & (A_FLOOR | A_GATE)) == A_FLOOR;
		vec2 delta = vec2(frag) - f7.zw;
		bool nearHero = abs(delta.x)<65. && abs(delta.y)<90.;
		float rangeZ = flatTile && !nearHero ? 0. : f5.z;
		vec2 sh_ao = trace_2d_shadow_and_ao(frag, z, alb_a, emi_a, f5.xy, rangeZ);
		if (flatTile) {
			vec2 dxy = gl_FragCoord.xy - vec2(400.,240.);
			dxy.y = 2.*(dxy.y + z*RISE);
			vec2 q = vec2(f7.x*dxy.x - f7.y*dxy.y, f7.y*dxy.x + f7.x*dxy.y);
			vec2 world = f6.xy + q/dot(f7.xy, f7.xy);
			ivec2 texel = ivec2(floor((world+4.5)*32.));
			if (all(greaterThanEqual(texel,ivec2(0))) && all(lessThan(texel,ivec2(qr.xy)))) {
				vec4 mask = fetch(t0,ivec2(qs.xy)+texel);
				int slot = int(f6.z) & 3;
				float baked = mix(mask[slot], mask[(slot+1)&3], fract(f6.z));
				sh_ao.x = max(sh_ao.x, baked);
			}
		}
		bool receiver = (alb_a & A_FLOOR) != 0u || (emi_a & E_STAIR_GVEG) != 0u;
		if (receiver && (emi_a & E_CHAR) == 0u && z <= f4.z + .15 && f4.w > 0.) {
			vec2 p = (gl_FragCoord.xy - f4.xy) / vec2(8.,3.2);
			float r2 = dot(p,p);
			if (r2 < 1.) sh_ao.y = max(sh_ao.y, r2 < .55 ? .62 : .62*.52);
		}
		frag_color = vec4(sh_ao,0.,1.);
		return;
	}

	// --- Pass 8: LAMP (multi-light 2D/3D pools with TRUE per-light 3D shadow raymarching, ADD blend) ---
	// Each light (paper lamp, candle, stone lamp, glowing window, cyan fountain) marches its own 3D ray
	// from frag toward its exact 3D emitter (f7.yz, f7.w), producing overlapping multi-light "flower petal"
	// shadows where one light's shadow is softly illuminated and tinted by neighboring lights!
	if (m == LAMP) {
		vec4 surface = fetch(t1,frag);
		int d = unpackDepth(surface);
		if (d == 0)
			discard;
		vec2 p_xy = vec2(frag) + 0.5;
		vec2 p = (p_xy - f5.xy) / max(f5.zw, vec2(1.0));
		float r2 = dot(p, p);
		if (r2 >= 1.0)
			discard;
		float f = 1.0 - r2;
		f = f * f * (3.0 - 2.0 * f);
		float z = zof(d);
		float zf = clamp(1.0 - abs(z - f7.x) * 0.52, 0.16, 1.0);
		f *= zf;

		vec2 emit_xy = f7.yz;
		float ez = f7.w;
		vec4 em_self = fetch(t5, frag);
		uint emi_a = uint(byte(em_self.a));
		bool self_char = (emi_a & E_CHAR) != 0u;
		bool self_emi = (em_self.r + em_self.g + em_self.b) > 0.10;

		// Normal wrap toward true 3D emitter
		vec3 n = normalize(fetch(t4, frag).rgb * 2.0 - 1.0);
		vec2 scr_d = emit_xy - p_xy;
		vec3 ldir = normalize(vec3(scr_d.x * 0.018 + scr_d.y * 0.018, -scr_d.x * 0.018 + scr_d.y * 0.018, max(0.32, ez - z + 0.45)));
		float nl = self_char ? 1.0 : (0.62 + 0.38 * max(0.0, dot(n, ldir)));
		f *= nl;
		// Even full visibility cannot round this contribution up to one 8-bit step.
		if (max(max(f6.r,f6.g),f6.b)*f6.w*f < 2./255.) discard;

		// Per-light 3D visibility raymarch (skipped on the emitter itself & on the hero's own body pixels; ZERO self-shadowing!)
		float vis = 1.0;
		float dist = length(scr_d);
		uint self_alb_a = uint(byte(surface.z));
		bool self_rec = ((self_alb_a & A_FLOOR) != 0u) || ((emi_a & E_STAIR_GVEG) != 0u);
		if (!self_char && !self_emi && dist > 6.0) {
			int steps = clamp(int(dist * 0.55), 10, 40);
			float startT = max(0.05, 3.0 / dist);
			float endT = max(startT, 1.0 - 10.0 / dist);
			float occ = 0.0;
			for (int i = 0; i < 40; i++) {
				if (i >= steps) break;
				float t = mix(startT, endT, (float(i) + 0.5) / float(steps));
				ivec2 q = ivec2(floor(mix(p_xy, emit_xy, t)));
				if (q.x < 0 || q.y < 0 || q.x >= int(RES.x) || q.y >= int(RES.y)) break;
				vec4 cell = fetch(t1,q);
				int dq = unpackDepth(cell);
				float zq = zof(dq);
				float ray_z = mix(z, ez, t);
				if (zq <= z + .022 || ray_z < z + .018 || zq < ray_z - .030 || zq > ray_z + .50) continue;
				uint qe = uint(byte(cell.w));
				if ((qe & 8u) != 0u) continue;
				uint qa = uint(byte(cell.z));
				uint qmat = qa & 15u;
				bool q_char = (qe & E_CHAR) != 0u;
				bool q_tree = (qa & A_TREE) != 0u;
				bool q_low = (qa & A_LOW_PLANT) != 0u;
				if (q_low) continue;

				if (q_char) {
					// Hero casts a clear, soft, translucent shadow petal away from THIS light!
					if (self_rec && zq >= ray_z - 0.030 && zq <= ray_z + 0.12) {
						float soft = clamp(1.0 - t * 0.20, 0.72, 1.0);
						occ = max(occ, 0.90 * soft);
					}
				} else if (q_tree) {
					if (zq >= ray_z - 0.020 && zq <= ray_z + 0.30 && zq > z + 0.14) {
						occ = max(occ, 0.68);
					}
				} else if (t < 0.78 && dist * (1.0 - t) > 16.0 && zq > z + 0.035) {
					// Ignore a hanging lamp's own wooden tassel/bottom cap directly underneath its bulb
					if (abs(float(q.x) - emit_xy.x) < 10.0 && float(q.y) >= emit_xy.y && float(q.y) < emit_xy.y + 26.0) continue;
					// Solid walls/boulders/crates block light cleanly without boulder self-shadowing or window-sill stripes
					bool is_roof_solid = (qmat == MAT_ROOF) && (ray_z >= 0.32);
					float thick = is_roof_solid ? 0.50 : 0.16;
					bool allow = self_rec || (t > 0.18 && zq > z + 0.16);
					if (allow && zq >= ray_z - 0.015 && zq <= ray_z + thick) {
						occ = max(occ, 0.82);
					}
				}
			}
			// Keep subtle warm ambient scatter (translucent flower-petal shadows, never pitch-black holes!)
			vis = 1.0 - occ * 0.90;
		}
		f *= vis;
		frag_color = vec4(f6.rgb * (f * f6.w * 0.25), 1.0);
		return;
	}

	// --- Pass 9: LIT (v6 2D shadows + 4-step hue-shifted material ramps + soft warm pools ) ---
	if (m == LIT) {
		int d = stored(frag);
		int view = int(f4.w + 0.5);
		uint alb_a = 0u;
		vec3 col = BG * f2.w;

		if (d != 0) {
			float z = zof(d);
			vec4 a = fetch(t3, frag);
			vec4 nr = fetch(t4, frag);
			vec4 em = fetch(t6, frag);
			alb_a = uint(byte(a.a));
			uint emi_a = uint(byte(em.a));
			uint mat = alb_a & 15u;
			if (mat == MAT_WATER && (alb_a & A_FLOOR) == 0u) {
				float phase = float(unpackDepth(a))/65535. + f0.x*3.;
				float crest = smoothstep(.68,.84,fract(phase));
				a.rgb = floor(mix(vec3(43,183,205),vec3(172,243,235),crest)+.5)/255.;
				em.rgb = floor(mix(vec3(0,18,22),vec3(60,75,61),crest)+.5)/255.;
			}
			bool is_cust = (emi_a & E_CUSTOM) != 0u;
			bool is_cust_lf = is_cust && (mat == MAT_LEAF || mat == MAT_PETAL);
			bool is_cust_rk = is_cust && (mat == MAT_STONE);

			vec3 n = normalize(nr.rgb * 2.0 - 1.0);
			vec3 sun = normalize(f1.xyz);
			// Crisp 2-step pixel-art penumbra (5-tap cross on Pass-6 cast shadow buffer) + grounded Contact AO
			vec2 s0 = fetch(t5, frag).rg;
			float sL = fetch(t5, clamp(frag + ivec2(-1, 0), ivec2(0), ivec2(RES) - 1)).r;
			float sR = fetch(t5, clamp(frag + ivec2(1, 0), ivec2(0), ivec2(RES) - 1)).r;
			float sU = fetch(t5, clamp(frag + ivec2(0, -1), ivec2(0), ivec2(RES) - 1)).r;
			float sD = fetch(t5, clamp(frag + ivec2(0, 1), ivec2(0), ivec2(RES) - 1)).r;
			float s_avg = (s0.r * 2.0 + sL + sR + sU + sD) / 6.0;
			// Clean 2-band pixel-art shadow feather: soft translucent outer edge + grounded inner core
			float cast_sh = .48*smoothstep(.07, .23, s_avg) + .44*smoothstep(.40, .70, s_avg);
			float ao_sh = s0.g;
			if (em.r + em.g + em.b > 0.08) { cast_sh = 0.0; ao_sh = 0.0; }
			float sh2d = clamp(max(cast_sh * f0.z, ao_sh * f0.w) + min(cast_sh * f0.z, ao_sh * f0.w) * 0.25, 0.0, 1.0);

			// Soft-compressed lamp/window/fountain irradiance (real sakura-style diffuse pools that truly light up dark night surfaces!)
			vec3 raw_glow = fetch(t7, frag).rgb * 4.0;
			float max_c = 1.65;
			vec3 warm_glow = max_c * (1.0 - exp(-raw_glow / max_c));

			if (view == 1) {
				col = a.rgb;
			} else if (view == 2) {
				col = n * 0.5 + 0.5;
			} else if (view == 3) {
				col = a.rgb * mix(1.0, 0.35, sh2d);
			} else if (view == 4) {
				col = a.rgb * 0.25 + warm_glow * 1.4;
			} else {
				float ndl = is_cust_lf ? (0.78 * dot(n, sun) + 0.22 * n.z) : dot(n, sun);
				int step = ndl < -0.05 ? 0 : (ndl < 0.36 ? 1 : 2);
				if (!is_cust && (mat == MAT_LEAF || mat == MAT_PETAL) && step == 0 && ndl > -0.45) {
					step = 1;
				}
				if (is_cust_lf) {
					step = ndl < 0.14 ? 0 : (ndl < 0.50 ? 1 : (ndl < 0.80 ? 2 : 3));
				} else if (is_cust_rk) {
					step = ndl < 0.08 ? 0 : (ndl < 0.48 ? 1 : (ndl < 0.86 ? 2 : 3));
				}

				// Crisp 1px top-left edge bevel highlight on roof, metal & raised stone
				if (step == 2 && (mat == MAT_ROOF || mat == MAT_METAL || (mat == MAT_STONE && (z >= 0.05 || is_cust_rk)))) {
					ivec2 nb = clamp(frag + ivec2(-1, -1), ivec2(0), ivec2(RES) - 1);
					vec3 n_nb = normalize(fetch(t4, nb).rgb * 2.0 - 1.0);
					uint m_nb = uint(byte(fetch(t3, nb).a)) & 15u;
					int d_nb = stored(nb);
					float z_nb = d_nb != 0 ? zof(d_nb) : -10.0;
					if (m_nb != mat || dot(n, n_nb) < 0.92 || z_nb < z - 0.08) {
						step = 3;
					}
				}
				// Water glint pixels
				if (mat == MAT_WATER) {
					float hsh = fract(sin(dot(vec2(frag) + f0.xy, vec2(12.9898, 78.233))) * 43758.5453);
					if (hsh > 0.90) step = 3;
				}

				// Exact v6 4-step hue-shifted palette ramp
				vec3 hsv = rgb2hsv(a.rgb);
				float ref_v = max(nr.a, 0.05);
				float vv = hsv.z;
				float det = is_cust
					? (vv < ref_v * 0.62 ? (vv - ref_v) * 0.98 : clamp((vv - ref_v) * 0.90, -0.28, 0.32))
					: clamp((vv - ref_v) * 0.85, -0.35, 0.25);

				vec4 rp = mat_ramp(mat, step);
				float cool = rp.x;
				float ns = clamp(hsv.y * rp.y + rp.z, 0.0, 1.0);
				float nh = hsv.x;
				if (mat == MAT_LEAF || mat == MAT_PETAL) {
					nh = toward_hue(nh, cool >= 0.0 ? 235.0 : 40.0, abs(cool) * 0.95);
				}
				bool ink_px = vv < 0.30;
				float nv = ink_px ? (vv * min(rp.w, 1.02)) : clamp((ref_v + det) * rp.w, 0.0, 1.38);
				vec3 c = hsv2rgb(nh, ns, min(nv, 1.0)) * max(nv, 1.0);
				float lum = dot(c, LUMA);
				float f = min(abs(cool) / 85.0, 0.30);
				c = mix(c, (cool >= 0.0 ? COOL : WARM) * lum, f);

				vec3 tint = step >= 2 ? f2.rgb : (step == 1 ? mix(f3.rgb, f2.rgb, 0.45) : f3.rgb);

				// Material-aware hue-shifted 2D shadow + grounded Contact AO (lifted cleanly inside warm light pools)
				float glow_l = dot(warm_glow, LUMA);
				float eff_sh = sh2d * clamp(1.0 - glow_l * 0.80, 0.20, 1.0);
				vec3 sh_col = mat_shadow_tint(mat, f4.rgb);
				if ((alb_a & A_FLOOR)!=0u) {
					sh_col *= vec3(.69,.74,.80);
					if (z<-.4) sh_col *= vec3(.89,.92,.96);
				}
				vec3 env_light = tint * (1.0 - eff_sh * (1.0 - sh_col));

				// Sakura-style physical-ish 2D diffuse pool lighting: lamps/windows/candles genuinely restore warm albedo
				// out of deep night darkness, with subtle atmospheric halo + emissive glow!
				// Ink belongs to the visible contour, so trace it only after rotation.
				if ((emi_a & E_CHAR) == 0u && mat != MAT_WATER) {
					ivec2 hi = ivec2(RES)-1;
					ivec2 dx = ivec2(1,0);
					ivec2 dy = ivec2(0,1);
					float dl = fetch(t1, max(frag-dx,ivec2(0))).r;
					float dr = fetch(t1, min(frag+dx,hi)).r;
					float du = fetch(t1, max(frag-dy,ivec2(0))).r;
					float dd = fetch(t1, min(frag+dy,hi)).r;
					float dz = float(d >> 8) - 255.0*min(min(dl,dr),min(du,dd));
					float farZ = 255.0*max(max(dl,dr),max(du,dd)) - float(d >> 8);
					if (dz > (is_cust_lf ? 7.5 : 4.5) && (alb_a & A_FLOOR)==0u) {
						c *= is_cust_lf ? vec3(.40,.43,.51) : vec3(.30,.31,.38);
					} else if (farZ>2.5 && farZ<10. && (alb_a & A_FLOOR)==0u && !is_cust_lf) {
						c*=vec3(.55,.55,.65);
					} else if (z>.035 && !is_cust_lf) {
						vec3 up = fetch(t4, max(frag-dy,ivec2(0))).rgb * 2.0 - 1.0;
						if (n.z < .55 && up.z>.90) c *= .55;
						if (mat==MAT_ROOF && up.z<.58 && n.z>.72) c*=1.15;
					}
				}
				c = c * (env_light + warm_glow) + warm_glow * 0.032 + em.rgb * f1.w;
				col = c;
			}
		}

		if (view != 0) {
			frag_color = vec4(clamp(col, 0.0, 1.0), 1.0);
		} else {
			vec3 lin = pow(max(col, vec3(0.0)), vec3(2.2));
			frag_color = vec4(enc_hdr(lin), 1.0);
		}
		return;
	}

	// --- Pass 10: BRIGHT (400x225 emissive + water glint bloom extract, never blowing out planks) ---
	if (m == BRIGHT) {
		ivec2 p = frag * 2;
		vec3 sum = vec3(0.0);
		for (int dy = 0; dy < 2; dy++) {
			for (int dx = 0; dx < 2; dx++) {
				ivec2 q = clamp(p + ivec2(dx, dy), ivec2(0), ivec2(RES) - 1);
				vec3 lin = dec_hdr(fetch(t1, q).rgb);
				vec3 em = fetch(t2, q).rgb;
				uint mat = uint(byte(fetch(t3,q).a)) & 15u;
				float lum = dot(lin, LUMA);
				bool emi_or_water = (em.r + em.g + em.b > 0.06) || (mat == MAT_WATER);
				float w = emi_or_water ? clamp((lum - 0.25) / 0.55, 0.0, 1.0) : clamp((lum - 0.92) / 0.55, 0.0, 1.0);
				sum += lin * w;
			}
		}
		frag_color = vec4(enc_hdr(sum * 0.25), 1.0);
		return;
	}

	// --- Pass 11 & 12: Separable Gaussian bloom at half-res (400x225) ---
	if (m == BLUR_H || m == BLUR_V) {
		ivec2 dir = m == BLUR_H ? ivec2(1, 0) : ivec2(0, 1);
		ivec2 hi = ivec2(HRES) - 1;
		vec3 acc = vec3(0.0);
		float wsum = 0.0;
		for (int i = -10; i <= 10; i++) {
			float x = float(i);
			float k = gauss(x, 1.4) * 0.55 + gauss(x, 3.6) * 0.95;
			acc += dec_hdr(fetch(t1, clamp(frag + dir * i, ivec2(0), hi)).rgb) * k;
			wsum += k;
		}
		frag_color = vec4(enc_hdr(acc / wsum), 1.0);
		return;
	}

	// --- Pass 13: GRADE (800x450 bloom composite + tone curve + lift/gain + sat + vignette + Bayer dither) ---
	int view = int(f4.w + 0.5);
	if (view != 0) {
		frag_color = vec4(fetch(t1, frag).rgb, 1.0);
		return;
	}
	vec3 lin = dec_hdr(fetch(t1, frag).rgb);
	// Bilinear sample from 400x225 bloom buffer
	vec2 b = (vec2(frag) + 0.5) * 0.5 - 0.5;
	ivec2 bi = ivec2(floor(b));
	vec2 bf = b - floor(b);
	ivec2 hi = ivec2(HRES) - 1;
	vec3 b00 = dec_hdr(fetch(t2, clamp(bi, ivec2(0), hi)).rgb);
	vec3 b10 = dec_hdr(fetch(t2, clamp(bi + ivec2(1, 0), ivec2(0), hi)).rgb);
	vec3 b01 = dec_hdr(fetch(t2, clamp(bi + ivec2(0, 1), ivec2(0), hi)).rgb);
	vec3 b11 = dec_hdr(fetch(t2, clamp(bi + ivec2(1, 1), ivec2(0), hi)).rgb);
	vec3 bl = mix(mix(b00, b10, bf.x), mix(b01, b11, bf.x), bf.y);

	float bloom_gain = f0.x;
	float expo = f0.y;
	float sat = f0.z;
	float vig = f0.w;
	vec3 gain = f1.rgb;
	vec3 lift = f2.rgb;

	vec3 c = (lin + bl * bloom_gain * 1.8) * expo;
	vec3 x = max(c - 0.76, vec3(0.0));
	c = pow(min(c, vec3(0.76)) + x / (1.0 + x / 0.24), vec3(1.0 / 2.2));
	c = lift + c * (gain - lift);
	float l = dot(c, LUMA);
	c = mix(vec3(l), c, sat);
	vec2 q = (vec2(frag) + 0.5) / RES - 0.5;
	c *= 1.0 - vig * dot(q, q) * 1.6;
	float dith = (float(BAYER[(frag.y & 3) * 4 + (frag.x & 3)]) / 16.0 - 0.5) / 255.0;
	frag_color = vec4(floor(clamp(c + dith, 0.0, 1.0) * 255.0 + 0.5) / 255.0, 1.0);
}
@end

@program voxel vs fs
@program geometry vs surface_fs
@program stacks vs stack_fs
