/** Le velours, calculé point par point par la puce graphique. */
export const SOMMETS = 'attribute vec2 a; void main() { gl_Position = vec4(a, 0.0, 1.0); }';

/**
 * taille : de l’image, en points. temps : en secondes. ouverture : 0 fermé, 1 grand ouvert.
 * doigt : position (0 à 1, l’origine en bas à gauche) et présence. eclat : l’élan de lumière quand les codes sont reconnus.
 */
export const VELOURS = `
precision highp float;
uniform vec2 taille;
uniform float temps;
uniform float ouverture;
uniform vec3 doigt;
uniform float eclat;

float grain(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void main() {
  vec2 p = gl_FragCoord.xy / taille;
  float cote = p.x < 0.5 ? -1.0 : 1.0;
  float x = abs(p.x - 0.5) * 2.0;
  float haut = p.y;

  // Le rideau s’écarte par le haut : l’ouverture dessine un V.
  float bord = clamp(ouverture * 2.15 - (1.0 - haut) * 1.1, 0.0, 1.15);
  bord += step(0.001, bord) * 0.012 * sin(haut * 9.0 + temps * 1.6);
  vec3 scene = mix(vec3(1.25, 0.95, 0.70) * exp(-2.4 * length((p - vec2(0.5, 0.62)) * vec2(1.0, 0.8))), vec3(0.0), smoothstep(0.35, 1.0, ouverture));
  scene = max(scene * 0.9, vec3(0.078, 0.086, 0.106));
  if (x < bord) {
    scene *= mix(0.35, 1.0, smoothstep(0.0, 0.16, bord - x));
    gl_FragColor = vec4(scene, 1.0);
    return;
  }

  // Le tissu se resserre en s’écartant : ses plis se rapprochent.
  float u = (x - bord) / max(1.0 - bord * 0.55, 0.2);
  vec2 ecart = (p - doigt.xy) * vec2(taille.x / taille.y, 1.0);
  float onde = doigt.z * exp(-16.0 * dot(ecart, ecart));
  float houle = 0.16 * sin(haut * 3.1 + temps * 0.42 + cote) + 0.07 * sin(haut * 7.3 - temps * 0.63 + cote * 2.0);
  float q = u * 4.6 + houle * (0.35 + 0.65 * (1.0 - haut)) + onde * (0.05 * sin(temps * 2.6 + ecart.y * 16.0) - 2.4 * ecart.x * cote);
  float phase = 6.2831 * (q + 0.13 * sin(q * 2.7 + cote * 1.3 + haut * 0.8));
  float creux = 0.5 + 0.5 * cos(phase);
  float pente = -sin(phase) * (0.8 + 0.35 * sin(q * 1.9 + 0.7)) + 0.16 * sin(phase * 2.0 + haut * 5.0);
  vec3 n = normalize(vec3(pente * 1.5 * cote, 0.10 * sin(haut * 6.0 + temps * 0.4), 1.0));

  // Une poursuite de théâtre, qui respire et suit le doigt.
  vec2 source = mix(vec2(0.5 + 0.05 * sin(temps * 0.31), 0.74), doigt.xy, doigt.z * 0.75);
  vec2 v = (source - p) * vec2(1.0, 1.15);
  float d = length(v);
  float cone = exp(-d * d * 4.2) * (1.0 + 0.05 * sin(temps * 0.9) + eclat * 1.1);
  vec3 lumiere = normalize(vec3(v * 1.7, 0.55));
  float face = max(dot(n, lumiere), 0.0);

  // Le velours brille sur les arêtes, pas de face.
  float reflet = pow(1.0 - n.z, 1.5) * (0.35 + 0.65 * face);
  float ombre = mix(0.16, 1.0, pow(creux, 0.8));
  vec3 couleur = mix(vec3(0.085, 0.008, 0.045), vec3(0.62, 0.045, 0.17), ombre * (0.16 + face * cone * 1.25));
  couleur += vec3(1.0, 0.33, 0.42) * reflet * ombre * cone * 1.15;
  couleur += vec3(1.0, 0.62, 0.5) * pow(face, 14.0) * creux * cone * 0.20;

  couleur *= mix(0.30, 1.0, smoothstep(-0.05, 0.62, haut));
  couleur *= mix(0.45, 1.0, smoothstep(0.0, 0.10, x - bord));
  couleur += (grain(gl_FragCoord.xy) - 0.5) * 0.022;
  gl_FragColor = vec4(couleur, 1.0);
}`;
