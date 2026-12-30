/** Catalogue entièrement inventé, repris de la maquette : il ne sert qu’au faux serveur. */

export interface OeuvreDemo {
  id: string;
  titre: string;
  annee: number;
  genres: string[];
  note: number;
  badges: string[];
  resume: string;
  realisation: string;
  avec?: string;
  teinte: string;
  affiche?: string;
  fond?: string;
  /** Image verticale sans texte et titre dessiné, pour l’accueil. */
  portrait?: string;
  titrage?: string;
  titrageLargeur?: number;
}
export interface FilmDemo extends OeuvreDemo {
  duree: number;
}
export interface SerieDemo extends OeuvreDemo {
  saisons: number;
}
export interface ChaineDemo {
  id: string;
  nom: string;
  numero: number;
  logo: string;
  image?: string;
  teinte: string;
  groupes: string[];
  favorite: boolean;
  /** Titre et durée en minutes, à la suite. */
  programmes: [titre: string, duree: number][];
}
export interface EpisodeDemo {
  titre: string;
  duree: number;
  resume: string;
}

export const FILMS: FilmDemo[] = [
 { id: "desert", titre: "Le Dernier Méridien", annee: 2026, duree: 134, genres: [ "Aventure", "Drame" ], note: 8.1, badges: [ "4K", "VF", "5.1" ], resume: "Une géographe traverse le désert pour retrouver la borne que son père n’a jamais fini de poser.", realisation: "Solène Varga", avec: "Nour Belkacem, Idris Calmel, Hugo Santerre", teinte: "#45291b", portrait: "p-desert", titrage: "l-desert", titrageLargeur: 300, affiche: "a-desert", fond: "w-desert" },
 { id: "phare", titre: "La Veilleuse", annee: 2026, duree: 106, genres: [ "Thriller" ], note: 7.8, badges: [ "4K", "VF" ], resume: "Une gardienne de phare reçoit chaque nuit un message d’un bateau disparu.", realisation: "Maud Ferrand", avec: "Solène Varga, Paul Dastier", teinte: "#0b191d", portrait: "p-phare", titrage: "l-phare", titrageLargeur: 318, affiche: "a-phare", fond: "w-phare" },
 { id: "papier", titre: "Capitaine Pamplemousse", annee: 2026, duree: 78, genres: [ "Animation", "Famille" ], note: 7.9, badges: [ "4K", "VF" ], resume: "Une montgolfière découpée dans un fruit, un équipage de papier, et la première tempête.", realisation: "Théo Bastide", avec: "Inès Aubry et Paul Dastier (voix)", teinte: "#0b4544", portrait: "p-papier", titrage: "l-papier", titrageLargeur: 300, affiche: "a-papier", fond: "w-papier" },
 { id: "lacets", titre: "Grand Virage", annee: 2025, duree: 112, genres: [ "Action" ], note: 7.1, badges: [ "4K", "VF", "5.1" ], resume: "Dernière course de nuit sur un col qui ferme à l’aube.", realisation: "Bruno Sorel", avec: "Lise Tarrant, Karim Belloir", teinte: "#0f1a42", portrait: "p-lacets", titrage: "l-lacets", titrageLargeur: 176, affiche: "a-lacets", fond: "w-lacets" },
 { id: "perihelie", titre: "Périhélie", annee: 2025, duree: 118, genres: [ "Science-fiction" ], note: 8.3, badges: [ "4K", "VF", "5.1" ], resume: "Au plus près du Soleil, l’équipage découvre que la sonde tourne depuis bien avant eux.", realisation: "Idris Calmel", avec: "Nadia Ferrec, Joost Verhaan", teinte: "#481103", portrait: "p-perihelie", titrage: "l-perihelie", titrageLargeur: 316, affiche: "a-perihelie", fond: "w-perihelie" },
 { id: "plage", titre: "Parasols", annee: 2026, duree: 94, genres: [ "Comédie" ], note: 6.9, badges: [ "HD", "VF" ], resume: "Deux plagistes rivaux, une seule plage, et un mariage samedi.", realisation: "Rose Amiel", avec: "Achille Roque, Inès Aubry", teinte: "#5a3a1c", portrait: "p-plage", titrage: "l-plage", titrageLargeur: 286, affiche: "a-plage", fond: "w-plage" },
 { id: "sonar", titre: "Sonar", annee: 2026, duree: 117, genres: [ "Thriller", "Action" ], note: 7.6, badges: [ "4K", "VF", "5.1" ], resume: "Un sous-marin capte un signal qui répond avant même d’être appelé.", realisation: "Marc Delbos", avec: "Hugo Santerre, Anna Lindqvist", teinte: "#06363a", affiche: "a-sonar", fond: "w-sonar" },
 { id: "aurore", titre: "Soixante jours de nuit", annee: 2025, duree: 104, genres: [ "Drame", "Thriller" ], note: 7.7, badges: [ "4K", "VOST" ], resume: "Au nord du nord, une institutrice garde seule un village qui dort jusqu’au printemps.", realisation: "Ingrid Solberg", avec: "Anna Lindqvist, Joost Verhaan", teinte: "#0c3a3e", affiche: "a-aurore", fond: "w-aurore" },
 { id: "boulon", titre: "Boulon", annee: 2026, duree: 87, genres: [ "Animation", "Famille" ], note: 8, badges: [ "4K", "VF" ], resume: "Un petit robot apprend à tenir un ballon sans le percer.", realisation: "Léa Moncade", avec: "Rose Amiel et Naïm Lorca (voix)", teinte: "#4b2a5c", affiche: "a-boulon", fond: "w-boulon" },
 { id: "tanger", titre: "Une nuit à Tanger", annee: 2024, duree: 111, genres: [ "Drame", "Aventure" ], note: 7.4, badges: [ "HD", "VF" ], resume: "Ils ont jusqu’au premier bateau pour se dire ce qu’ils ont tu dix ans.", realisation: "Salma Idrissi", avec: "Nour Belkacem, Karim Belloir", teinte: "#123c45", affiche: "a-tanger", fond: "w-tanger" },
 { id: "cavale", titre: "Cavale", annee: 2024, duree: 103, genres: [ "Action" ], note: 7, badges: [ "HD", "VF" ], resume: "Two sisters cross the desert in a stolen car, chased by a helicopter that never lands.", realisation: "Lise Tarrant", avec: "Salma Idrissi, Claire Maublanc", teinte: "#5c120c", affiche: "a-cavale", fond: "w-cavale" },
 { id: "minuit", titre: "Minuit moins une", annee: 2025, duree: 109, genres: [ "Thriller" ], note: 7.5, badges: [ "4K", "VF" ], resume: "L’horloge de la gare s’est arrêtée. L’enquête, elle, n’a plus qu’une minute.", realisation: "Karim Belloir", avec: "Maud Ferrand, Bruno Sorel", teinte: "#3d2a17", affiche: "a-minuit", fond: "w-minuit" },
 { id: "plongeon", titre: "Le Grand Plongeon", annee: 2026, duree: 98, genres: [ "Comédie", "Famille" ], note: 7.2, badges: [ "HD", "VF" ], resume: "À soixante-huit ans, Marcel s’inscrit aux championnats de haut vol.", realisation: "Rose Amiel", avec: "Achille Roque, Claire Maublanc", teinte: "#0c4561", affiche: "a-plongeon", fond: "w-plongeon" },
 { id: "moustache", titre: "Monsieur Moustache", annee: 2025, duree: 96, genres: [ "Comédie", "Famille" ], note: 6.8, badges: [ "HD", "VF" ], resume: "Le barbier du quartier hérite d’un palace et de tous ses clients barbus.", realisation: "Achille Roque", avec: "Inès Aubry, Théo Bastide", teinte: "#5a3f0c", affiche: "a-moustache", fond: "w-moustache" },
 { id: "baleine", titre: "Le Chant des profondeurs", annee: 2025, duree: 82, genres: [ "Documentaire" ], note: 8.4, badges: [ "4K", "VF" ], resume: "Trois ans à suivre une seule baleine, de l’Islande aux Açores.", realisation: "Pia Holm", avec: "Solène Varga (voix)", teinte: "#062c40", portrait: "p-baleine", titrage: "l-baleine", titrageLargeur: 312, affiche: "a-baleine", fond: "w-baleine" },
 { id: "couloir", titre: "Étage 13", annee: 2025, duree: 99, genres: [ "Horreur" ], note: 6.7, badges: [ "HD", "VF" ], resume: "L’ascenseur s’arrête toujours au même étage. Le bouton n’existe pas.", realisation: "Sacha Moreau", avec: "Nadia Ferrec, Hugo Santerre", teinte: "#4c0f08", portrait: "p-couloir", titrage: "l-couloir", titrageLargeur: 104, affiche: "a-couloir", fond: "w-couloir" },
 { id: "foret", titre: "Les Cerfs", annee: 2024, duree: 125, genres: [ "Drame" ], note: 7.6, badges: [ "HD", "VF" ], resume: "Deux frères se partagent une forêt, et ce qu’ils y ont enterré.", realisation: "Agathe Rouvier", avec: "Paul Dastier, Bruno Sorel", teinte: "#2a2f16", portrait: "p-foret", titrage: "l-foret", titrageLargeur: 270, affiche: "a-foret", fond: "w-foret" },
 { id: "paul", titre: "Un été sans Paul", annee: 2019, duree: 101, genres: [ "Drame", "Comédie" ], note: 6.6, badges: [ "HD", "VF" ], resume: "Trois amis gardent la maison de vacances d’un quatrième qui ne vient pas.", realisation: "Claire Maublanc", avec: "Inès Aubry, Naïm Lorca", teinte: "#26404c", fond: "w-vignes" } ];

export const SERIES: SerieDemo[] = [
 { id: "maree", titre: "Les Marées", annee: 2026, saisons: 3, genres: [ "Drame" ], note: 8.2, badges: [ "4K", "VF" ], resume: "Sur une île que la mer coupe du monde deux fois par jour, quelqu’un déplace les bouées.", realisation: "Élise Kervadec", teinte: "#3a3038", portrait: "p-maree", titrage: "l-maree", titrageLargeur: 312, affiche: "a-maree", fond: "w-maree" },
 { id: "canaux", titre: "Brigade des canaux", annee: 2025, saisons: 6, genres: [ "Policier" ], note: 7.4, badges: [ "HD", "VF" ], resume: "À Amsterdam, la brigade fluviale repêche surtout des secrets.", realisation: "Joost Verhaan", teinte: "#1c2450", affiche: "a-canaux", fond: "w-canaux" },
 { id: "orbite", titre: "Orbite basse", annee: 2026, saisons: 2, genres: [ "Science-fiction" ], note: 8, badges: [ "4K", "VF" ], resume: "Six astronautes, une station, et une voix en trop dans la radio.", realisation: "Nadia Ferrec", teinte: "#0c1d44", affiche: "a-orbite", fond: "w-orbite" },
 { id: "metro", titre: "Terminus Nord", annee: 2025, saisons: 3, genres: [ "Policier", "Thriller" ], note: 7.9, badges: [ "4K", "VF" ], resume: "Chaque soir, un voyageur descend à une station qui n’est sur aucun plan.", realisation: "Hugo Santerre", teinte: "#1f2a25", portrait: "p-metro", titrage: "l-metro", titrageLargeur: 286, affiche: "a-metro", fond: "w-metro" },
 { id: "loup", titre: "Loup blanc", annee: 2024, saisons: 2, genres: [ "Aventure", "Thriller" ], note: 7.7, badges: [ "HD", "VOST" ], resume: "Une vétérinaire suit une piste que les chasseurs refusent de voir.", realisation: "Anna Lindqvist", teinte: "#17335a", affiche: "a-loup", fond: "w-loup" },
 { id: "zone", titre: "Zone 4", annee: 2026, saisons: 1, genres: [ "Science-fiction", "Thriller" ], note: 7.3, badges: [ "4K", "VF" ], resume: "On y entre avec un badge. Personne ne sait qui les fabrique.", realisation: "Paul Dastier", teinte: "#2b3236", affiche: "a-zone", fond: "w-zone" },
 { id: "vignes", titre: "Les Vignes hautes", annee: 2025, saisons: 5, genres: [ "Drame" ], note: 7.1, badges: [ "HD", "VF" ], resume: "Trois héritières, un domaine, et une vendange qui ne peut pas attendre.", realisation: "Claire Maublanc", teinte: "#45331d", affiche: "a-vignes", fond: "w-vignes" },
 { id: "pluie", titre: "Quart de nuit", annee: 2026, saisons: 4, genres: [ "Policier" ], note: 8.1, badges: [ "4K", "VF" ], resume: "Une chauffeuse de taxi note tout ce que ses clients croient dire à voix basse.", realisation: "Naïm Lorca", teinte: "#2a1418", portrait: "p-pluie", titrage: "l-pluie", titrageLargeur: 236, affiche: "a-pluie", fond: "w-pluie" },
 { id: "colocs", titre: "Colocs", annee: 2025, saisons: 4, genres: [ "Comédie" ], note: 7, badges: [ "HD", "VF" ], resume: "Neuf fenêtres, un seul réfrigérateur.", realisation: "Inès Aubry", teinte: "#6b2e1f", affiche: "a-colocs", fond: "w-colocs" } ];

export const CHAINES: ChaineDemo[] = [
 { id: "stade", nom: "Stade", numero: 12, logo: "c-stade", image: "w-stade", teinte: "#1d4a2c", groupes: [ "Sport" ], favorite: true, programmes: [  [ "Avant-match", 60 ],  [ "Marseille – Lyon", 125 ],  [ "Le débrief", 45 ],  [ "Basket, Dijon – Nantes", 55 ] ] },
 { id: "une", nom: "Une", numero: 1, logo: "c-une", image: "w-lacets", teinte: "#22306a", groupes: [ "Généralistes" ], favorite: true, programmes: [  [ "Grand Virage", 112 ],  [ "Minuit moins une", 109 ],  [ "Météo", 19 ] ] },
 { id: "nuit", nom: "Ciné Nuit", numero: 8, logo: "c-nuit", image: "w-phare", teinte: "#12282c", groupes: [ "Cinéma" ], favorite: true, programmes: [  [ "La Veilleuse", 106 ],  [ "Périhélie", 118 ],  [ "Fin", 16 ] ] },
 { id: "info", nom: "Cap Info", numero: 5, logo: "c-info", image: "w-tours", teinte: "#6b5650", groupes: [ "Infos" ], favorite: true, programmes: [  [ "Le journal", 30 ],  [ "La météo", 30 ],  [ "Grand angle", 60 ],  [ "Le journal", 30 ],  [ "Cap monde", 90 ] ] },
 { id: "hexa", nom: "Hexa", numero: 3, logo: "c-hexa", image: "w-metro", teinte: "#39483f", groupes: [ "Généralistes" ], favorite: true, programmes: [  [ "Terminus Nord", 50 ],  [ "Terminus Nord", 50 ],  [ "Cavale", 110 ],  [ "Clips", 45 ] ] },
 { id: "pouce", nom: "Pouce", numero: 9, logo: "c-pouce", image: "w-papier", teinte: "#1c6a68", groupes: [ "Enfants" ], favorite: true, programmes: [  [ "Capitaine Pamplemousse", 78 ],  [ "Petits robots", 32 ],  [ "Bonne nuit", 140 ] ] },
 { id: "terre", nom: "Terre", numero: 10, logo: "c-terre", image: "w-baleine", teinte: "#0c4666", groupes: [ "Découverte" ], favorite: true, programmes: [  [ "Le Chant des profondeurs", 82 ],  [ "Forêts du Nord", 53 ],  [ "Volcans", 105 ] ] },
 { id: "tempo", nom: "Tempo", numero: 11, logo: "c-tempo", image: "w-concert", teinte: "#4a2560", groupes: [ "Musique" ], favorite: true, programmes: [  [ "Nuit d’hiver, le concert", 120 ],  [ "Sessions", 60 ],  [ "Piano la nuit", 90 ] ] },
 { id: "cosmos", nom: "Cosmos", numero: 14, logo: "c-cosmos", image: "w-perihelie", teinte: "#6a240a", groupes: [ "Découverte" ], favorite: true, programmes: [  [ "Objectif Soleil", 118 ],  [ "La nuit des satellites", 62 ],  [ "Les sondes oubliées", 90 ] ] },
 { id: "deux", nom: "Deux", numero: 2, logo: "c-deux", image: "w-pluie", teinte: "#43202a", groupes: [ "Généralistes" ], favorite: false, programmes: [  [ "Quart de nuit", 55 ],  [ "Quart de nuit", 55 ],  [ "Le grand débat", 90 ],  [ "Clap de fin", 40 ] ] },
 { id: "sud", nom: "Région Sud", numero: 4, logo: "c-sud", image: "w-plage", teinte: "#7a5a30", groupes: [ "Infos" ], favorite: false, programmes: [  [ "Le mag du Sud", 40 ],  [ "Parasols", 94 ],  [ "Nuit du Sud", 106 ] ] },
 { id: "stade2", nom: "Stade 2", numero: 13, logo: "c-stade2", teinte: "#174a2c", groupes: [ "Sport" ], favorite: false, programmes: [  [ "Tennis, la finale à Lille", 120 ],  [ "Handball, le résumé", 60 ],  [ "Rallye des neiges", 60 ] ] },
 { id: "cuisine", nom: "Cuisine", numero: 15, logo: "c-cuisine", teinte: "#5a2418", groupes: [ "Découverte" ], favorite: false, programmes: [  [ "La table d’Inès", 60 ],  [ "Un seul plat", 30 ],  [ "Marchés du monde", 60 ],  [ "Recettes de nuit", 90 ] ] },
 { id: "large", nom: "Large", numero: 16, logo: "c-large", image: "w-maree", teinte: "#6a5560", groupes: [ "Découverte" ], favorite: false, programmes: [  [ "Cap au large", 100 ],  [ "Phares du bout du monde", 80 ],  [ "Vents et marées", 60 ] ] } ] as ChaineDemo[];

/** Les épisodes écrits des Marées ; les autres séries ont des épisodes numérotés. */
export const EPISODES: EpisodeDemo[][] = [
 [  { titre: "L’île aux deux heures", duree: 52, resume: "Élise revient ouvrir la maison de sa mère. La passerelle a disparu." },  { titre: "Coefficient 104", duree: 49, resume: "La plus grande marée de l’année découvre une voiture." },  { titre: "Les bouées", duree: 47, resume: "Trois bateaux talonnent la même nuit, au même endroit." },  { titre: "Le maître du port", duree: 51, resume: "Un registre raturé, une clé en trop." },  { titre: "Eau morte", duree: 46, resume: "Plus personne ne peut quitter l’île avant jeudi." },  { titre: "La digue", duree: 54, resume: "Le vent tourne et le village choisit son camp." },  { titre: "Basse mer", duree: 48, resume: "On marche enfin jusqu’à l’épave." },  { titre: "Reflux", duree: 61, resume: "Élise comprend qui déplaçait les bouées." } ],
 [  { titre: "Hors saison", duree: 50, resume: "Un an plus tard, l’île loue ses secrets aux touristes." },  { titre: "Le nouveau phare", duree: 47, resume: "La lumière s’allume une heure trop tôt." },  { titre: "Les gens d’en face", duree: 49, resume: "Le continent envoie une enquêtrice qui n’aime pas l’eau." },  { titre: "La passe du Loup", duree: 48, resume: "Pour semer la vedette, Élise coupe par la seule passe que les cartes déconseillent." },  { titre: "Brume", duree: 45, resume: "Quarante minutes sans voir ses mains, et une voix." },  { titre: "Vive-eau", duree: 52, resume: "La mer rend ce que la saison 1 avait caché." },  { titre: "Le banc", duree: 46, resume: "Deux silhouettes, un seul retour." },  { titre: "Étale", duree: 58, resume: "Le moment exact où la mer ne sait plus." } ],
 [  { titre: "Grand large", duree: 51, resume: "L’île est à vendre." },  { titre: "Les acheteurs", duree: 48, resume: "Trois visites, trois mensonges." },  { titre: "Sable vif", duree: 47, resume: "Un géomètre manque à l’appel." },  { titre: "Le testament", duree: 50, resume: "La mère d’Élise avait un autre héritier." },  { titre: "Contre-jour", duree: 46, resume: "Une photo prouve l’impossible." },  { titre: "Dernier bac", duree: 49, resume: "Il reste une place à bord." },  { titre: "Nuit blanche", duree: 55, resume: "Personne ne dort, tout le monde ment." },  { titre: "Pleine mer", duree: 72, resume: "La maison, enfin seule." } ] ];
