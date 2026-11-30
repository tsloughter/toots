// Creek water. The top is a pale skin with bright ripples sliding along it; the
// cut face at the front goes from clear at the surface to deep blue below.
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

instance uniform float surface = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 shallow = vec3(0.07, 0.30, 0.55);
	vec3 deep = vec3(0.015, 0.07, 0.20);
	if (world_normal.y > 0.5) {
		// ripples: wavy streaks lying across the view, broken up along their length
		float a = sin(world_pos.z * 5.0 + sin(world_pos.x * 0.9 + TIME * 0.8) * 2.0);
		float b = sin(world_pos.x * 1.7 - TIME * 1.5 + world_pos.z * 0.6);
		float glint = smoothstep(0.75, 0.95, a) * smoothstep(-0.2, 0.6, b);
		ALBEDO = mix(shallow, vec3(0.75, 0.90, 1.0), glint * 0.7);
		ROUGHNESS = 0.15;
	} else {
		float depth = clamp((surface - world_pos.y) / 3.5, 0.0, 1.0);
		float skin = smoothstep(0.14, 0.0, surface - world_pos.y);
		ALBEDO = mix(mix(shallow, deep, sqrt(depth)), vec3(0.85, 0.95, 1.0), skin * 0.7);
		ROUGHNESS = 0.4;
	}
	SPECULAR = 0.6;
}
