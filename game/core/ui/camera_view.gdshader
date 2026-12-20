shader_type canvas_item;
// Colours the Kinect preview (see KinectBridge): 0 = no depth, 1..199 = depth (brighter = nearer),
// 200 + 8*i = body i.

const vec3 BODY[6] = vec3[6](vec3(1.0, 0.54, 0.24), vec3(0.24, 0.86, 0.52), vec3(0.25, 0.66, 0.96),
	vec3(1.0, 0.36, 0.56), vec3(0.61, 0.36, 0.9), vec3(1.0, 0.79, 0.24));

void fragment() {
	float v = texture(TEXTURE, UV).r * 255.0;
	vec3 c;
	if (v > 199.5) {
		int i = clamp(int((v - 200.0) / 8.0 + 0.5), 0, 5);
		c = BODY[i];
	} else if (v < 0.5) {
		c = vec3(0.07, 0.07, 0.16);
	} else {
		float g = v / 199.0;
		c = mix(vec3(0.12, 0.14, 0.28), vec3(0.72, 0.8, 0.95), g);
	}
	COLOR = vec4(c, 1.0);
}
