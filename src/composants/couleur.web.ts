/** Couleur moyenne d’une image, mesurée dans le navigateur. */
export function couleurMoyenne(adresse: string): Promise<[number, number, number] | undefined> {
  return new Promise((ok) => {
    const image = new Image();
    image.crossOrigin = 'anonymous';
    image.onerror = () => ok(undefined);
    image.onload = () => {
      const c = document.createElement('canvas');
      c.width = c.height = 1;
      const g = c.getContext('2d');
      g?.drawImage(image, 0, 0, 1, 1);
      const p = g?.getImageData(0, 0, 1, 1).data;
      ok(p ? [p[0] ?? 0, p[1] ?? 0, p[2] ?? 0] : undefined);
    };
    image.src = adresse;
  });
}
