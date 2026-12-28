/** Aperçu dans un navigateur : les boîtes de dialogue du navigateur. */
export function confirmer(titre: string, message: string, _action: string, faire: () => void) {
  if (window.confirm(`${titre}\n\n${message}`)) faire();
}

export function demanderTexte(titre: string, valeur: string, faire: (texte: string) => void) {
  const texte = window.prompt(titre, valeur)?.trim();
  if (texte) faire(texte);
}
