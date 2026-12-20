/// The product's name, in one place: every user-facing mention reads it, so a rename is
/// this one line. Identifiers (keychain services, the bank URL scheme, bundle ids, the
/// `ask-finly` function, kept as a shim) deliberately do NOT — renaming those breaks stored data or live
/// redirects, so they change only as a planned step (see HANDOFF).
public enum Brand {
    public static let name = "Jade"
}
