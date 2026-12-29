import SwiftUI
import UIKit

/// Un morceau de la liste, sous son titre qui reste collé en haut.
struct Tranche<L: Identifiable & Equatable>: Identifiable, Equatable where L.ID == String {
    let id: String
    /// Ce que dit son titre, et combien il y a de choses dessous. Ils voyagent avec les lignes : iOS demande un titre quand il veut.
    var nom = "", nombre = 0
    var lignes: [L]
}

/// Où en est une grande liste, et de quoi la faire sauter ailleurs.
@Observable final class Defilement {
    /// Le repère de la ligne qui se trouve en haut.
    fileprivate(set) var repere: String?
    @ObservationIgnored fileprivate var sauter: ((But, _ anime: Bool) -> Void)?

    enum But {
        case haut, tranche(String), ligne(String)
        /// Cette ligne au milieu, sauf si on la voit déjà.
        case voir(String)
    }
    func aller(tranche: String, anime: Bool = false) { sauter?(.tranche(tranche), anime) }
    func aller(ligne: String, anime: Bool = true) { sauter?(.ligne(ligne), anime) }
    func voir(ligne: String) { sauter?(.voir(ligne), true) }
    func enHaut(anime: Bool = true) { sauter?(.haut, anime) }
}

extension EnvironmentValues {
    /// Le lecteur recouvre cette page.
    @Entry var recouvert = false
    /// Ce que la vidéo rangée en bas cache de cette page.
    @Entry var placeEnBas: CGFloat = 0
}

/// De quoi faire défiler la fin d’une page au-dessus de la vidéo rangée en bas. Les grandes listes s’en chargent elles-mêmes.
struct PlaceEnBas: ViewModifier {
    @Environment(\.placeEnBas) private var place
    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: place).allowsHitTesting(false).accessibilityHidden(true) }
    }
}

/// Une longue liste aux hauteurs connues d’avance : elle saute n’importe où d’un coup, sans calculer ce qu’elle ne montre pas.
struct GrandeListe<L: Identifiable & Equatable, Cellule: View, Titre: View>: UIViewRepresentable where L.ID == String {
    let tranches: [Tranche<L>]
    let defilement: Defilement
    /// Ce que l’on montre en premier.
    var depart: Defilement.But?
    /// Celle dont dépendent les hauteurs : si elle change, tout est à remesurer.
    var largeur: CGFloat = 0
    /// Ce qui se trouve au-dessus de tout et défile avec le reste.
    var tete: (vue: AnyView, hauteur: CGFloat)?
    var indicateur = true
    let hauteur: (L) -> CGFloat
    let hauteurTitre: (Tranche<L>) -> CGFloat
    /// Ce que VoiceOver dit d’un titre qui n’est que du texte.
    var titreLu: ((Tranche<L>) -> String)?
    /// Ce que `Defilement.repere` doit dire quand cette ligne est en haut.
    let repere: (L) -> String
    @ViewBuilder let cellule: (L) -> Cellule
    @ViewBuilder let titre: (Tranche<L>) -> Titre

    func makeCoordinator() -> Coordinateur { Coordinateur(self) }

    func makeUIView(context: Context) -> Cadre {
        let t = Table(frame: .zero, style: .plain)
        (t.backgroundColor, t.separatorStyle, t.sectionHeaderTopPadding, t.keyboardDismissMode) = (.clear, .none, 0, .onDrag)
        (t.estimatedRowHeight, t.estimatedSectionHeaderHeight, t.estimatedSectionFooterHeight, t.sectionFooterHeight) = (0, 0, 0, 0)
        (t.allowsSelection, t.contentInsetAdjustmentBehavior) = (false, .always)
        // Un bouton posé dans une ligne ne doit jamais retenir le défilement.
        t.delaysContentTouches = true
        context.coordinator.brancher(t)
        return Cadre(t)
    }

    func updateUIView(_ cadre: Cadre, context: Context) {
        let t = cadre.table
        // Recouverte, elle ne bouge plus ; elle prend sa nouvelle place en réapparaissant.
        if context.environment.recouvert { cadre.figee = true }
        cadre.place = context.environment.placeEnBas
        cadre.figee = context.environment.recouvert
        // Derrière le lecteur, ses milliers de lignes n’ont rien à dire à VoiceOver.
        t.accessibilityElementsHidden = context.environment.recouvert
        t.showsVerticalScrollIndicator = indicateur
        context.coordinator.mettre(self, t, anime: context.transaction.animation != nil)
    }

    /// Ce qui tient la table. Derrière le lecteur, l’écran se couche, mais elle garde la taille et la place qu’elle avait debout : iOS retirait sinon le titre collé, et ne le remettait pas toujours au retour.
    final class Cadre: UIView {
        let table: Table
        var place: CGFloat = 0 { didSet { if place != oldValue, !figee { poserPlace() } } }
        private func poserPlace() {
            table.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: place, right: 0)
            table.verticalScrollIndicatorInsets = table.contentInset
        }
        var figee = false {
            didSet {
                guard figee != oldValue else { return }
                let place = table.contentOffset
                if figee {
                    let marges = table.adjustedContentInset
                    table.contentInsetAdjustmentBehavior = .never
                    table.contentInset = marges
                } else {
                    poserPlace()
                    table.contentInsetAdjustmentBehavior = .always
                    setNeedsLayout()
                }
                table.contentOffset = place
            }
        }

        init(_ t: Table) {
            table = t
            super.init(frame: .zero)
            addSubview(t)
        }
        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            if !figee, table.frame != bounds { table.frame = bounds }
        }
    }

    /// Une table qui prévient quand elle a trouvé sa taille.
    final class Table: UITableView {
        var posee: (() -> Void)?
        override func layoutSubviews() {
            super.layoutSubviews()
            if window != nil, bounds.height > 0 { posee?() }
        }
    }

    final class Coordinateur: NSObject, UITableViewDelegate {
        private var vue: GrandeListe
        private var source: UITableViewDiffableDataSource<String, String>?
        private var lignes: [String: L] = [:]
        private weak var table: UITableView?
        private var enTete: (UIView & UIContentView)?
        /// Le saut du départ, refait tant que l’écran n’a pas fini de se poser.
        private var depart: (but: Defilement.But, jusque: Date)?

        init(_ v: GrandeListe) { vue = v }

        func brancher(_ t: Table) {
            table = t
            t.register(UITableViewCell.self, forCellReuseIdentifier: "ligne")
            t.register(UITableViewHeaderFooterView.self, forHeaderFooterViewReuseIdentifier: "titre")
            source = UITableViewDiffableDataSource(tableView: t) { [weak self] t, ip, id in
                let c = t.dequeueReusableCell(withIdentifier: "ligne", for: ip)
                c.backgroundConfiguration = .clear()
                if let self, let l = lignes[id] { c.contentConfiguration = UIHostingConfiguration { vue.cellule(l) }.margins(.all, 0).minSize(width: 0, height: 0) }
                return c
            }
            source?.defaultRowAnimation = .fade
            t.delegate = self
            suivreLesOrdres()
            t.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (t: Table, _) in t.reloadData() }
            depart = vue.depart.map { ($0, .distantFuture) }
            t.posee = { [weak self] in self?.poser() }
            remplir(anime: false)
        }

        private func suivreLesOrdres() {
            vue.defilement.sauter = { [weak self] but, anime in
                self?.depart = nil
                self?.sauter(but, anime)
            }
        }

        private func poser() {
            guard let d = depart else {
                if vue.defilement.repere == nil { DispatchQueue.main.async { [weak self] in if let t = self?.table { self?.suivre(t) } } }
                return
            }
            if d.jusque == .distantFuture { depart = (d.but, Date().addingTimeInterval(0.8)) } else if Date() > d.jusque { return depart = nil }
            sauter(d.but, false)
        }

        func mettre(_ v: GrandeListe, _ t: UITableView, anime: Bool) {
            let avant = vue
            vue = v
            if avant.defilement !== v.defilement { suivreLesOrdres() }
            poserTete(t)
            if avant.tranches != v.tranches { remplir(anime: anime) }
            if avant.largeur != v.largeur { t.reloadData() }
            // Un titre collé garde sinon ce qu’il montrait à son arrivée, même quand sa tranche n’en a plus.
            for s in vue.tranches.indices {
                guard let h = t.headerView(forSection: s) else { continue }
                h.isHidden = hauteurCollee(s) < 1
                if !h.isHidden { habiller(h, s) }
            }
        }

        private func poserTete(_ t: UITableView) {
            guard let tete = vue.tete else { return t.tableHeaderView = nil }
            let c = UIHostingConfiguration { tete.vue.ignoresSafeArea() }.margins(.all, 0).minSize(width: 0, height: 0)
            if let enTete { enTete.configuration = c } else { enTete = c.makeContentView() }
            guard let enTete, t.tableHeaderView !== enTete || enTete.frame.height != tete.hauteur else { return }
            enTete.frame = CGRect(x: 0, y: 0, width: t.bounds.width, height: tete.hauteur)
            t.tableHeaderView = enTete
        }

        private func remplir(anime: Bool) {
            guard let source, let table else { return }
            if table.tableHeaderView == nil { poserTete(table) }
            let avant = lignes
            let connues = Set(source.snapshot().sectionIdentifiers)
            lignes = Dictionary(vue.tranches.flatMap(\.lignes).map { ($0.id, $0) }) { a, _ in a }
            var s = NSDiffableDataSourceSnapshot<String, String>()
            s.appendSections(vue.tranches.map(\.id))
            for t in vue.tranches { s.appendItems(t.lignes.map(\.id), toSection: t.id) }
            let changees = lignes.compactMap { id, l in avant[id].map { $0 != l } == true ? id : nil }
            if !changees.isEmpty { s.reconfigureItems(changees) }
            // Rien en commun avec ce que l’on montrait : inutile de chercher ce qui a bougé.
            if connues.isDisjoint(with: vue.tranches.map(\.id)) { source.applySnapshotUsingReloadData(s) } else { source.apply(s, animatingDifferences: anime) }
            suivre(table)
        }

        // MARK: Sauter et suivre

        private func hauteurCollee(_ section: Int) -> CGFloat { vue.tranches.indices.contains(section) ? vue.hauteurTitre(vue.tranches[section]) : 0 }

        private func sauter(_ but: Defilement.But, _ anime: Bool) {
            guard let table, let source else { return }
            let marges = table.adjustedContentInset
            var y = -marges.top
            switch but {
            case .haut: break
            case let .tranche(id):
                guard let s = vue.tranches.firstIndex(where: { $0.id == id }) else { return }
                y += table.rect(forSection: s).minY
            case let .ligne(id):
                guard let ip = source.indexPath(for: id) else { return }
                y += table.rectForRow(at: ip).minY - hauteurCollee(ip.section)
            case let .voir(id):
                guard let ip = source.indexPath(for: id) else { return }
                let r = table.rectForRow(at: ip), haut = marges.top + hauteurCollee(ip.section), bas = table.bounds.height - marges.bottom
                if r.minY >= table.contentOffset.y + haut, r.maxY <= table.contentOffset.y + bas { return suivre(table) }
                y = r.midY - (haut + bas) / 2
            }
            let fond = table.contentSize.height + marges.bottom - table.bounds.height
            y = max(-marges.top, min(y, fond))
            if abs(y - table.contentOffset.y) > 0.5 { table.setContentOffset(CGPoint(x: 0, y: y), animated: anime) }
            suivre(table)
        }

        private func suivre(_ t: UITableView) {
            guard !vue.tranches.isEmpty else { return }
            let haut = t.contentOffset.y + t.adjustedContentInset.top
            // Sous le titre collé : c’est la première ligne que l’on voit vraiment.
            let section = t.indexPathForRow(at: CGPoint(x: 10, y: haut + 1))?.section ?? 0
            // Tout en haut, on ne voit encore que l’en-tête de la page : c’est la première ligne qui compte.
            let ip = t.indexPathForRow(at: CGPoint(x: 10, y: haut + hauteurCollee(section) + 6)) ?? t.indexPathForRow(at: CGPoint(x: 10, y: haut + hauteurCollee(section) + 60)) ?? (haut <= t.rect(forSection: 0).minY ? IndexPath(row: 0, section: 0) : nil)
            guard let ip, vue.tranches.indices.contains(ip.section), vue.tranches[ip.section].lignes.indices.contains(ip.row) else { return }
            let r = vue.repere(vue.tranches[ip.section].lignes[ip.row])
            if vue.defilement.repere != r { vue.defilement.repere = r }
        }

        func scrollViewDidScroll(_ s: UIScrollView) { if let t = s as? UITableView { suivre(t) } }
        func scrollViewWillBeginDragging(_: UIScrollView) { depart = nil }

        // MARK: Table

        func tableView(_: UITableView, heightForRowAt ip: IndexPath) -> CGFloat {
            guard vue.tranches.indices.contains(ip.section), vue.tranches[ip.section].lignes.indices.contains(ip.row) else { return 0 }
            return vue.hauteur(vue.tranches[ip.section].lignes[ip.row])
        }
        func tableView(_: UITableView, heightForHeaderInSection s: Int) -> CGFloat { max(hauteurCollee(s), .leastNormalMagnitude) }
        func tableView(_ t: UITableView, viewForHeaderInSection s: Int) -> UIView? {
            guard vue.tranches.indices.contains(s), hauteurCollee(s) > 1 else { return nil }
            let h = t.dequeueReusableHeaderFooterView(withIdentifier: "titre")
            h?.backgroundConfiguration = .clear()
            if let h {
                (h.isHidden, h.clipsToBounds) = (false, true)
                habiller(h, s)
            }
            return h
        }
        private func habiller(_ h: UITableViewHeaderFooterView, _ s: Int) {
            let t = vue.tranches[s]
            // Quand la page revient à l’écran, un titre se croit un instant sous la barre du haut et s’en écarterait, jusqu’à sortir de son propre cadre.
            h.contentConfiguration = UIHostingConfiguration { vue.titre(t).ignoresSafeArea() }.margins(.all, 0).minSize(width: 0, height: 0)
            // iOS ne lit pas de lui-même le texte d’un titre collé.
            if let lu = vue.titreLu { (h.isAccessibilityElement, h.accessibilityLabel, h.accessibilityTraits) = (true, lu(t), .header) }
        }
    }
}

/// Donne sa largeur à la page. Couchée derrière le lecteur, elle garde celle qu’elle avait debout.
struct Mesuree<Contenu: View>: View {
    @ViewBuilder let contenu: (CGFloat) -> Contenu
    @Environment(\.recouvert) private var recouvert
    @State private var gardee: CGFloat?

    var body: some View {
        GeometryReader { g in
            contenu(max(280, recouvert ? gardee ?? g.size.width : g.size.width))
                .onChange(of: recouvert ? nil : g.size.width, initial: true) { _, l in if let l { gardee = l } }
        }
    }
}

/// Combien le texte grandit avec les réglages de l’iPhone : les lignes grandissent d’autant.
func agrandi(_ h: CGFloat) -> CGFloat { max(h, min(h * 1.6, UIFontMetrics.default.scaledValue(for: h))).rounded() }
