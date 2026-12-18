// Ciel des packs graphiques : dégradé, étoiles scintillantes, étoiles filantes, nébuleuse, lune et aurore.
// Tout est calculé ici (pas d'image) et s'anime avec TIME.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.12, 0.05, 0.28);
uniform vec3 horizon_color : source_color = vec3(0.55, 0.2, 0.55);
uniform vec3 ground_color : source_color = vec3(0.05, 0.02, 0.1);
uniform float stars = 0.8;          // quantité d'étoiles (0 à 1)
uniform float shooting = 1.0;       // étoiles filantes (0 = aucune, 1 = fréquentes, 2 = pluie d'étoiles)
uniform vec3 nebula_color : source_color = vec3(0.6, 0.2, 0.9);
uniform float nebula = 0.5;         // intensité de la nébuleuse
uniform float moon = 1.0;           // 0 = pas de lune
uniform vec3 moon_color : source_color = vec3(1.0, 0.92, 0.85);
uniform vec3 moon_dir = vec3(0.45, 0.5, -0.74);
uniform float aurora = 0.0;         // intensité de l'aurore boréale
uniform vec3 aurora_color : source_color = vec3(0.2, 1.0, 0.6);

float h11(float n) { return fract(sin(n * 127.1 + 31.7) * 43758.5453); }

float h31(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h31(i), h31(i + vec3(1, 0, 0)), f.x), mix(h31(i + vec3(0, 1, 0)), h31(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h31(i + vec3(0, 0, 1)), h31(i + vec3(1, 0, 1)), f.x), mix(h31(i + vec3(0, 1, 1)), h31(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p = p * 2.03 + vec3(7.1, 3.3, 1.9);
		a *= 0.5;
	}
	return v;
}

// Étoiles fixes qui scintillent : une étoile possible par case de la grille tracée sur le ciel
float star_field(vec3 d, float scale, float density) {
	vec3 p = d * scale;
	vec3 id = floor(p);
	vec3 f = fract(p) - 0.5;
	float h = h31(id);
	if (h < 1.0 - density) {
		return 0.0;
	}
	vec3 off = vec3(h31(id + 1.7), h31(id + 4.1), h31(id + 9.3)) - 0.5;
	float dist = length(f - off * 0.6);
	float size = 0.05 + 0.07 * h31(id + 2.2);
	float tw = 0.65 + 0.35 * sin(TIME * (1.5 + 3.0 * h) + h * 60.0);
	return (1.0 - smoothstep(0.0, size, dist)) * tw * (0.5 + h);
}

// Une étoile filante : trait lumineux qui traverse le ciel, une fois par période
float shooting_star(vec3 d, float lane) {
	float period = 7.0 + 6.0 * h11(lane * 3.1);
	float t = TIME + h11(lane) * 40.0;
	float n = floor(t / period);
	float tl = fract(t / period) * period;   // secondes depuis le début de la période
	float dur = 0.9;
	if (tl > dur || h11(lane * 17.0 + n * 5.3) > 0.35 * shooting) {
		return 0.0;
	}
	float az = h11(lane * 7.0 + n * 1.3) * 6.2831;
	float el = 0.25 + 0.55 * h11(lane * 11.0 + n * 2.9);
	vec3 p0 = vec3(cos(el) * cos(az), sin(el), cos(el) * sin(az));
	vec3 r = vec3(h11(n + lane) - 0.5, -0.5 - 0.5 * h11(n * 3.0 + lane), h11(n * 7.0 + lane) - 0.5);
	vec3 v = normalize(r - p0 * dot(r, p0));
	float k = tl / dur;
	float head_s = k * 0.9;
	float tail_s = max(head_s - 0.2, 0.0);
	vec3 a = normalize(p0 + v * tail_s);
	vec3 b = normalize(p0 + v * head_s);
	vec3 ab = b - a;
	float tt = clamp(dot(d - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
	float dist = length(d - a - ab * tt);
	float fade = sin(k * 3.14159);
	return exp(-dist * dist / 0.000012) * tt * tt * fade * 3.0;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float y = d.y;
	vec3 col;
	if (y >= 0.0) {
		col = mix(horizon_color, top_color, pow(y, 0.55));
	} else {
		col = mix(horizon_color, ground_color, smoothstep(0.0, 0.35, -y));
	}
	float up = smoothstep(-0.05, 0.25, y);   // pas d'étoiles sous l'horizon

	// Nébuleuse
	if (nebula > 0.0) {
		float n = fbm(d * 2.2 + vec3(0.0, TIME * 0.004, 0.0));
		float m = smoothstep(0.42, 0.85, n);
		col += nebula_color * m * nebula * up * 0.9;
		col += vec3(0.2, 0.35, 0.8) * smoothstep(0.55, 0.9, fbm(d * 3.7 + 11.0)) * nebula * up * 0.35;
	}

	// Étoiles : deux couches de tailles différentes
	if (stars > 0.0) {
		float s = star_field(d, 55.0, 0.12 * stars) + 0.8 * star_field(d, 110.0, 0.2 * stars);
		col += vec3(0.9, 0.93, 1.0) * s * 2.2 * up;
	}

	// Étoiles filantes
	if (shooting > 0.0) {
		float sh = 0.0;
		for (int i = 0; i < 6; i++) {
			sh += shooting_star(d, float(i));
		}
		col += vec3(1.0, 0.95, 0.85) * sh * up;
	}

	// Aurore boréale : rubans qui ondulent près de l'horizon
	if (aurora > 0.0) {
		float band = smoothstep(0.08, 0.3, y) * (1.0 - smoothstep(0.3, 0.75, y));
		float wave = sin(d.x * 6.0 + TIME * 0.25 + sin(d.z * 4.0 + TIME * 0.3) * 1.6);
		float ribbon = smoothstep(0.1, 0.9, 0.5 + 0.5 * wave) * (0.5 + 0.5 * fbm(vec3(d.x * 4.0, d.y * 9.0, TIME * 0.05)));
		col += mix(aurora_color, vec3(0.8, 0.3, 0.9), smoothstep(0.2, 0.6, y)) * ribbon * band * aurora * 0.9;
	}

	// Lune
	if (moon > 0.0) {
		vec3 md = normalize(moon_dir);
		float c = dot(d, md);
		float disc = smoothstep(0.99935, 0.99965, c);
		float glow = pow(max(c, 0.0), 120.0) * 0.5 + pow(max(c, 0.0), 12.0) * 0.12;
		col += moon_color * (disc * 2.6 + glow) * moon;
	}
	COLOR = col;
}
