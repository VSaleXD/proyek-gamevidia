shader_type canvas_item;

// Mewarnai bodi UFO (piksel abu-abu / kurang jenuh) dan membiarkan kubah biru
// (piksel jenuh) tetap utuh, jadi warna acak terbaca jelas tanpa membuat UFO gelap.

uniform vec4 tint : source_color = vec4(1.0);
// Pengali kecerahan: bodi abu-abu asli (~0.79) dinaikkan agar warna pastel tetap cerah.
uniform float brightness : hint_range(0.8, 1.6) = 1.25;
// Piksel dengan saturasi di bawah batas bawah diwarnai penuh, di atas batas atas tidak diwarnai.
uniform float sat_low : hint_range(0.0, 1.0) = 0.25;
uniform float sat_high : hint_range(0.0, 1.0) = 0.5;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float mx = max(c.r, max(c.g, c.b));
	float mn = min(c.r, min(c.g, c.b));
	float sat = (mx - mn) / max(mx, 0.001);
	float body = 1.0 - smoothstep(sat_low, sat_high, sat);
	vec3 tinted = min(c.rgb * tint.rgb * brightness, vec3(1.0));
	COLOR = vec4(mix(c.rgb, tinted, body), c.a);
}
