import ExpoModulesCore
import Foundation

/// Un film pèse plusieurs gigaoctets : son dossier ne doit pas partir dans la sauvegarde iCloud.
public class HorsSauvegardeModule: Module {
  public func definition() -> ModuleDefinition {
    Name("HorsSauvegarde")

    Function("exclure") { (dossier: URL) in
      var adresse = dossier
      var valeurs = URLResourceValues()
      valeurs.isExcludedFromBackup = true
      try adresse.setResourceValues(valeurs)
    }
  }
}
