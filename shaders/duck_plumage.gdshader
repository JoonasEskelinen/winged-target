shader_type spatial;
render_mode cull_back, fog_disabled;

uniform float saturation_boost : hint_range(0.5, 2.0) = 1.24;
uniform float albedo_boost : hint_range(0.5, 2.0) = 1.14;
uniform float rim_strength : hint_range(0.0, 2.0) = 0.62;
uniform float self_fill_strength : hint_range(0.0, 0.5) = 0.11;
uniform vec3 rim_color_sun : source_color = vec3(1.0, 0.92, 0.74);
uniform vec3 rim_color_sky : source_color = vec3(0.68, 0.85, 1.0);

// Packed per-instance parameters so all ducks share one ShaderMaterial pipeline:
// anim_state: x = flap_phase, y = flap_amp, z = wing_tuck, w = dead_amount
// tint_state: rgb = subtle plumage tint, a = rim_boost
instance uniform vec4 anim_state = vec4(0.0, 1.0, 0.0, 0.0);
instance uniform vec4 tint_state = vec4(1.0, 1.0, 1.0, 1.0);

void vertex() {
	float abs_z = abs(VERTEX.z);
	// In duck_color.glb torso/head/tail stay inside |Z| <= 0.27; wings extend along +-Z out to ~1.0.
	float wing_mask = smoothstep(0.255, 0.335, abs_z)
		* smoothstep(-0.24, -0.08, VERTEX.y)
		* smoothstep(0.45, 0.32, VERTEX.x);

	if (wing_mask > 0.0001) {
		float z_side = VERTEX.z >= 0.0 ? 1.0 : -1.0;
		float u = clamp((abs_z - 0.27) / 0.73, 0.0, 1.0);
		float phase = anim_state.x;
		float amp = anim_state.y;
		float tuck = anim_state.z;

		// Bring static upward-angled GLB wings down into a natural level flight neutral pose,
		// then drive an asymmetric wingbeat with flexible outer-tip lag.
		float neutral_drop = -0.52;
		float beat = (sin(phase) + sin(phase * 2.0 - 0.4) * 0.14) * 0.62 * amp;
		float tip_lag = sin(phase - 0.95) * 0.30 * amp * (u * u);
		float total_angle = (neutral_drop + beat + tip_lag - 0.18 * tuck) * wing_mask;

		// True 2D length-preserving rotation around shoulder hinge (hz = 0.26, hy = -0.02).
		float rel_z = abs_z - 0.26;
		float rel_y = VERTEX.y + 0.02;
		float ca = cos(total_angle);
		float sa = sin(total_angle);
		float rot_z = rel_z * ca - rel_y * sa;
		float rot_y = rel_z * sa + rel_y * ca;

		VERTEX.z = z_side * (0.26 + rot_z);
		VERTEX.y = -0.02 + rot_y;

		// Trailing-edge aero pitch twist and dive sweep-back toward +X (tail in GLB space).
		float chord = clamp((VERTEX.x + 0.10) * 2.5, -0.5, 1.0);
		VERTEX.y += cos(phase) * 0.055 * amp * chord * u * wing_mask;
		VERTEX.x += tuck * 0.28 * u * wing_mask;

		// Rotate vertex normals alongside the wing geometry so rim and sun lighting track flaps.
		float nz_signed = NORMAL.z * z_side;
		float n_rot_z = nz_signed * ca - NORMAL.y * sa;
		float n_rot_y = nz_signed * sa + NORMAL.y * ca;
		vec3 rot_n = vec3(NORMAL.x, n_rot_y, z_side * n_rot_z);
		if (dot(rot_n, rot_n) > 0.00001) {
			NORMAL = normalize(rot_n);
		}
	}
}

void fragment() {
	vec3 base_col = COLOR.rgb;
	float luma = dot(base_col, vec3(0.2126, 0.7152, 0.0722));
	vec3 vivid = mix(vec3(luma), base_col, saturation_boost) * albedo_boost * tint_state.rgb;
	float dead_amt = clamp(anim_state.w, 0.0, 1.0);

	ALBEDO = clamp(mix(vivid, base_col * 0.50, dead_amt), vec3(0.0), vec3(1.5));
	ROUGHNESS = mix(0.54, 0.82, dead_amt);
	SPECULAR = mix(0.55, 0.25, dead_amt);

	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.6);
	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float sky_bias = smoothstep(-0.35, 0.65, world_n.y);
	vec3 rim_col = mix(rim_color_sky, rim_color_sun, sky_bias);
	float rim_amt = fresnel * rim_strength * (0.45 + 0.55 * sky_bias) * tint_state.a * (1.0 - dead_amt * 0.85);

	EMISSION = rim_col * rim_amt + ALBEDO * self_fill_strength * (1.0 - dead_amt);
}
