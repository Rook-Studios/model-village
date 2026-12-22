shader_type spatial;

uniform sampler2D albedo_texture : source_color;
uniform sampler2D colour_mask;

instance uniform vec4 car_colour : source_color = vec4(1.0);

uniform float roughness : hint_range(0.0, 1.0) = 0.7;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 base = texture(albedo_texture, UV);
	float mask = texture(colour_mask, UV).r;

	vec3 tinted = base.rgb * car_colour.rgb;

	ALBEDO = mix(
		base.rgb,
		tinted,
		mask
	);

	ROUGHNESS = roughness;
	METALLIC = metallic;
}