shader_type spatial;

uniform sampler2D snow_texture : source_color, repeat_enable;
uniform sampler2D mud_texture : source_color, repeat_enable;

void fragment() {
	vec4 snow = texture(snow_texture, UV);
	vec4 mud = texture(mud_texture, UV);

	float blend = COLOR.r;

	ALBEDO = mix(snow.rgb, mud.rgb, blend);
}