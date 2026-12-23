#version 320 es
precision highp float;

// Lapisan kaca: pembiasan di tepi (rim terang), pantulan cahaya
// diagonal, dan fringe kromatik tipis. Ditarik di atas BackdropFilter
// blur sehingga terasa seperti lensa kaca. uTime statis (0) agar
// ringan; tidak ada animasi shader di sini.

uniform vec2 uSize;      // ukuran permukaan (px)
uniform float uRadius;   // radius sudut (px)
uniform vec4 uColor;     // tint dasar (alpha rendah)
uniform float uOpacity;   // kekuatan keseluruhan
uniform vec2 uLightDir;   // arah cahaya ternormalisasi
uniform float uTime;      // tidak dipakai (statis)

out vec4 fragColor;

float roundedBoxSdf(vec2 p, vec2 b, float r) {
  vec2 q = abs(p) - b + r;
  return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
  vec2 fragCoord = gl_FragCoord.xy;
  vec2 p = fragCoord - 0.5 * uSize;
  float d = roundedBoxSdf(p, 0.5 * uSize - vec2(1.0), uRadius);
  // Tanpa discard (tidak didukung semua jalur SkSL): alpha diatur
  // oleh `inside` di bawah, sehingga tepi luar tetap transparan.
  float inside = smoothstep(1.0, -1.0, d);

  // Pembiasan di tepi: cahaya membesar dekat batas kaca.
  float edge = exp(-abs(d) / 5.0);
  float rim = exp(-abs(d) / 1.5);

  // Pantulan cahaya diagonal lembut.
  vec2 dir = normalize(uLightDir);
  float along = dot((fragCoord / uSize - 0.5), dir);
  float band = smoothstep(0.55, 0.0, abs(along - 0.08)) * 0.5;

  vec3 col = uColor.rgb;
  float a = uColor.a * uOpacity;
  col += vec3(1.0) * (edge * 0.10 + rim * 0.18);
  col += vec3(1.0) * band * 0.06;
  // Fringe kromatik tipis di tepi (pembiasan cahaya).
  col.r += edge * 0.03;
  col.b -= edge * 0.02;

  fragColor = vec4(col, a * inside);
}
