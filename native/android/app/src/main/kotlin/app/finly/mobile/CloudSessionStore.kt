package app.finly.mobile

import jade.core.CloudSession
import jade.core.SessionStore
import java.io.File
import kotlinx.serialization.json.Json

/** The session, sealed by its own Keystore key: a different key and file from the store's, so losing one never touches the other. In noBackupFilesDir, never backed up. */
class KeystoreSessionStore(dir: File) : SessionStore {
    private val s = KeystoreSecretStore(dir, "app.finly.native.cloud", "jade-session.bin")
    override fun load(): CloudSession? = s.read()?.let { Json.decodeFromString(CloudSession.serializer(), it) }
    override fun save(s: CloudSession) = this.s.write(Json.encodeToString(CloudSession.serializer(), s))
    override fun clear() = s.delete()
}
