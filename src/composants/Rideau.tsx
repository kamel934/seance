import { GLView, type ExpoWebGLRenderingContext } from 'expo-gl';
import { LinearGradient } from 'expo-linear-gradient';
import { useEffect, useRef, type ReactNode } from 'react';
import { AppState, StyleSheet, View, type GestureResponderEvent } from 'react-native';
import { useReducedMotion } from 'react-native-reanimated';
import { SOMMETS, VELOURS } from './velours';

/** Durée de l’ouverture, en secondes. */
export const OUVERTURE = 1.25;

interface Props {
  ouvert: boolean;
  /** Un élan de lumière sur le tissu. */
  eclat: boolean;
  children: ReactNode;
}

/** Un rideau de velours qui ondule, suit le doigt et s’écarte en V. */
export function Rideau({ ouvert, eclat, children }: Props) {
  const calme = useReducedMotion();
  const voulu = useRef({ ouvert, eclat, calme, doigt: undefined as { x: number; y: number } | undefined });
  const taille = useRef({ l: 1, h: 1 });
  const arreter = useRef<() => void>(undefined);
  useEffect(() => {
    Object.assign(voulu.current, { ouvert, eclat, calme });
  }, [ouvert, eclat, calme]);
  useEffect(() => () => arreter.current?.(), []);

  const suivre = ({ nativeEvent: e }: GestureResponderEvent) => {
    voulu.current.doigt = { x: e.pageX / taille.current.l, y: 1 - e.pageY / taille.current.h };
  };
  const lacher = () => {
    voulu.current.doigt = undefined;
  };
  return (
    <View
      style={styles.plein}
      onLayout={({ nativeEvent: { layout } }) => (taille.current = { l: layout.width, h: layout.height })}
      onTouchStart={suivre}
      onTouchMove={suivre}
      onTouchEnd={lacher}
      onTouchCancel={lacher}>
      {/* Le temps que la puce graphique soit prête, ou si elle ne l’est jamais. */}
      <LinearGradient colors={['#5c0a25', '#2b0414', '#0c0207']} style={StyleSheet.absoluteFill} />
      <GLView
        style={StyleSheet.absoluteFill}
        pointerEvents="none"
        msaaSamples={0}
        onContextCreate={(gl) => {
          arreter.current?.();
          arreter.current = animer(gl, voulu.current);
        }}
      />
      {children}
    </View>
  );
}

function animer(gl: ExpoWebGLRenderingContext, voulu: { ouvert: boolean; eclat: boolean; calme: boolean; doigt?: { x: number; y: number } }): () => void {
  const programme = gl.createProgram();
  for (const [type, texte] of [[gl.VERTEX_SHADER, SOMMETS], [gl.FRAGMENT_SHADER, VELOURS]] as const) {
    const s = gl.createShader(type);
    if (!s) return () => undefined;
    gl.shaderSource(s, texte);
    gl.compileShader(s);
    gl.attachShader(programme, s);
  }
  gl.linkProgram(programme);
  if (!gl.getProgramParameter(programme, gl.LINK_STATUS)) return () => undefined;
  gl.useProgram(programme);
  // Un seul grand triangle couvre tout l’écran.
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
  const a = gl.getAttribLocation(programme, 'a');
  gl.enableVertexAttribArray(a);
  gl.vertexAttribPointer(a, 2, gl.FLOAT, false, 0, 0);
  const lieu = (nom: string) => gl.getUniformLocation(programme, nom);
  const u = { taille: lieu('taille'), temps: lieu('temps'), ouverture: lieu('ouverture'), doigt: lieu('doigt'), eclat: lieu('eclat') };

  let image = 0;
  let avant = 0;
  let temps = 0;
  let ouverture = 0;
  let eclat = 0;
  const doigt = { x: 0.5, y: 0.7, la: 0 };
  const dessiner = (t: number) => {
    image = requestAnimationFrame(dessiner);
    const dt = Math.min((t - (avant || t)) / 1000, 0.05);
    avant = t;
    const { ouvert, calme } = voulu;
    if (!calme) temps += dt;
    ouverture = Math.max(0, Math.min(1, calme ? 0 : ouverture + (ouvert ? dt : -dt) / OUVERTURE));
    const vers = (de: number, a: number, vitesse: number) => de + (a - de) * (1 - Math.exp(-dt * vitesse));
    eclat = vers(eclat, voulu.eclat ? 1 : 0, 4);
    const d = calme ? undefined : voulu.doigt;
    doigt.la = vers(doigt.la, d ? 1 : 0, d ? 7 : 2.5);
    if (d) {
      doigt.x = vers(doigt.x, d.x, 9);
      doigt.y = vers(doigt.y, d.y, 9);
    }
    gl.viewport(0, 0, gl.drawingBufferWidth, gl.drawingBufferHeight);
    gl.uniform2f(u.taille, gl.drawingBufferWidth, gl.drawingBufferHeight);
    gl.uniform1f(u.temps, temps + 2);
    gl.uniform1f(u.ouverture, ouverture * ouverture * (3 - 2 * ouverture));
    gl.uniform3f(u.doigt, doigt.x, doigt.y, doigt.la);
    gl.uniform1f(u.eclat, eclat);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    gl.endFrameEXP();
  };
  const pause = () => {
    cancelAnimationFrame(image);
    image = 0;
    avant = 0;
  };
  const reprendre = () => {
    if (!image) image = requestAnimationFrame(dessiner);
  };
  // iOS ferme une appli qui dessine encore une fois quittée.
  const ecoute = AppState.addEventListener('change', (etat) => (etat === 'active' ? reprendre() : pause()));
  reprendre();
  return () => {
    ecoute.remove();
    pause();
  };
}

const styles = StyleSheet.create({ plein: { flex: 1, backgroundColor: '#0c0207' } });
